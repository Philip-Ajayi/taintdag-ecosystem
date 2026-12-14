package ifc

import (
	"fmt"
	"io"
	"math"
	"regexp"
	"sort"
	"strconv"
	"strings"
)

var (
	stepEntityRe = regexp.MustCompile(`^#(\d+)\s*=\s*([A-Z0-9_]+)\s*\((.*)\)\s*;$`)
	refIDRe      = regexp.MustCompile(`#(\d+)`)
	numValRe     = regexp.MustCompile(`[-+]?\d+(?:\.\d+)?`)
)

type stepEntity struct {
	ID   string
	Type string
	Args string
}

// ParseSTEP parses an ISO 16739-1 STEP (.ifc) stream into normalized ExtractedNodes.
func ParseSTEP(r io.Reader, salt string) ([]ExtractedNode, error) {
	raw, err := io.ReadAll(r)
	if err != nil {
		return nil, fmt.Errorf("read STEP input: %w", err)
	}

	collapsed := collapseSTEPLines(string(raw))
	entities := make(map[string]stepEntity)
	var entityOrder []string

	for _, line := range collapsed {
		m := stepEntityRe.FindStringSubmatch(line)
		if len(m) != 4 {
			continue
		}
		id := "#" + m[1]
		entities[id] = stepEntity{
			ID:   id,
			Type: strings.ToUpper(m[2]),
			Args: m[3],
		}
		entityOrder = append(entityOrder, id)
	}

	if len(entities) == 0 {
		return nil, fmt.Errorf("no valid STEP entities found in IFC input")
	}

	propVals := make(map[string]struct {
		Name string
		Val  float64
	})
	for _, id := range entityOrder {
		ent := entities[id]
		if ent.Type != "IFCPROPERTYSINGLEVALUE" {
			continue
		}
		fields := splitSTEPArgs(ent.Args)
		if len(fields) < 3 {
			continue
		}
		propName := strings.ToLower(unquoteSTEP(fields[0]))
		numStr := numValRe.FindString(fields[2])
		if numStr == "" {
			continue
		}
		num, err := strconv.ParseFloat(numStr, 64)
		if err != nil {
			continue
		}
		propVals[id] = struct {
			Name string
			Val  float64
		}{Name: propName, Val: num}
	}

	psetProps := make(map[string]map[string]float64)
	for _, id := range entityOrder {
		ent := entities[id]
		if ent.Type != "IFCPROPERTYSET" {
			continue
		}
		fields := splitSTEPArgs(ent.Args)
		if len(fields) < 5 {
			continue
		}
		props := make(map[string]float64)
		for _, ref := range refIDRe.FindAllString(fields[4], -1) {
			if pv, ok := propVals[ref]; ok {
				props[pv.Name] = pv.Val
			}
		}
		psetProps[id] = props
	}

	elemProps := make(map[string]map[string]float64)
	for _, id := range entityOrder {
		ent := entities[id]
		if ent.Type != "IFCRELDEFINESBYPROPERTIES" {
			continue
		}
		fields := splitSTEPArgs(ent.Args)
		if len(fields) < 6 {
			continue
		}
		pSetRef := strings.TrimSpace(fields[5])
		props, ok := psetProps[pSetRef]
		if !ok {
			continue
		}
		for _, targetRef := range refIDRe.FindAllString(fields[4], -1) {
			if elemProps[targetRef] == nil {
				elemProps[targetRef] = make(map[string]float64)
			}
			for k, v := range props {
				elemProps[targetRef][k] = v
			}
		}
	}

	// Map child STEP ID -> parent STEP IDs via IFCRELAGGREGATES and IFCRELCONNECTSELEMENTS.
	childToParentStep := make(map[string][]string)
	for _, id := range entityOrder {
		ent := entities[id]
		if ent.Type == "IFCRELAGGREGATES" {
			fields := splitSTEPArgs(ent.Args)
			if len(fields) >= 6 {
				parentRef := strings.TrimSpace(fields[4])
				for _, childRef := range refIDRe.FindAllString(fields[5], -1) {
					childToParentStep[childRef] = append(childToParentStep[childRef], parentRef)
				}
			}
		}
		if ent.Type == "IFCRELCONNECTSELEMENTS" {
			fields := splitSTEPArgs(ent.Args)
			if len(fields) >= 7 {
				parentRef := strings.TrimSpace(fields[5])
				childRef := strings.TrimSpace(fields[6])
				if parentRef != "" && childRef != "" {
					childToParentStep[childRef] = append(childToParentStep[childRef], parentRef)
				}
			}
		}
	}

	stepToNode := make(map[string]ExtractedNode)
	prelim := make([]struct {
		stepID string
		node   ExtractedNode
	}, 0)

	for _, id := range entityOrder {
		ent := entities[id]
		disc, supported := mapIFCTypeToDiscipline(ent.Type)
		if !supported {
			continue
		}
		fields := splitSTEPArgs(ent.Args)
		if len(fields) < 3 {
			continue
		}
		guid := unquoteSTEP(fields[0])
		name := unquoteSTEP(fields[2])
		if name == "" {
			name = ent.Type + "_" + strings.TrimPrefix(id, "#")
		}
		nodeID := SanitizeNodeID(name)
		props := elemProps[id]
		params := extractDisciplineParams(ent.Type, disc, props)
		digest := ComputeParamDigest(disc, guid, params, salt)

		node := ExtractedNode{
			ID:           nodeID,
			Title:        name,
			Discipline:   disc,
			IfcGUID:      guid,
			IfcType:      ent.Type,
			SupplyParams: params,
			SupplyCSV:    FormatCSV(params),
			ParamDigest:  digest,
			Salt:         salt,
		}
		stepToNode[id] = node
		prelim = append(prelim, struct {
			stepID string
			node   ExtractedNode
		}{
			stepID: id,
			node:   node,
		})
	}

	out := make([]ExtractedNode, 0, len(prelim))
	for _, item := range prelim {
		seenParent := make(map[string]bool)
		for _, pStep := range childToParentStep[item.stepID] {
			parentNode, ok := stepToNode[pStep]
			if !ok || seenParent[parentNode.ID] {
				continue
			}
			seenParent[parentNode.ID] = true
			edgeDisc := parentNode.Discipline
			if edgeDisc == "" {
				edgeDisc = item.node.Discipline
			}
			var demand []int64
			if edgeDisc == DisciplineStructural && item.node.IfcType == "IFCBEAM" {
				demand = append([]int64(nil), item.node.SupplyParams...)
			}
			item.node.Edges = append(item.node.Edges, ExtractedEdge{
				ParentID:       parentNode.ID,
				EdgeDiscipline: edgeDisc,
				DemandParams:   demand,
				DemandCSV:      FormatCSV(demand),
			})
		}
		out = append(out, item.node)
	}

	sort.Slice(out, func(i, j int) bool {
		return out[i].ID < out[j].ID
	})
	if len(out) == 0 {
		return nil, fmt.Errorf("no supported IFCSLAB/IFCBEAM/IFCCHILLER/IFCELECTRICDISTRIBUTIONBOARD elements found")
	}
	return out, nil
}

func mapIFCTypeToDiscipline(ifcType string) (string, bool) {
	switch ifcType {
	case "IFCSLAB", "IFCBEAM", "IFCCOLUMN", "IFCFOOTING":
		return DisciplineStructural, true
	case "IFCCHILLER", "IFCAIRTERMINALBOX", "IFCPIPEFITTING", "IFCPUMP":
		return DisciplineMEP, true
	case "IFCELECTRICDISTRIBUTIONBOARD", "IFCTRANSFORMER", "IFCJUNCTIONBOX":
		return DisciplineElectrical, true
	default:
		return "", false
	}
}

func extractDisciplineParams(ifcType, disc string, props map[string]float64) []int64 {
	get := func(keys ...string) int64 {
		for _, k := range keys {
			if v, ok := props[strings.ToLower(k)]; ok {
				return int64(math.Round(v))
			}
		}
		return 0
	}

	switch disc {
	case DisciplineStructural:
		if ifcType == "IFCBEAM" {
			sf := get("safetyfactorbps", "safety_factor_bps")
			if sf == 0 {
				sf = 15000
			}
			minSlab := get("minslabmm", "min_slab_mm")
			if minSlab == 0 {
				minSlab = 300
			}
			minConc := get("minconcretempa", "min_concrete_mpa")
			if minConc == 0 {
				minConc = 35
			}
			return []int64{get("reactionkn", "reaction_kn", "loadkn"), minSlab, minConc, sf}
		}
		return []int64{
			get("slabthicknessmm", "slab_thickness_mm", "thicknessmm"),
			get("maxshearkn", "max_shear_kn", "shearkn"),
			get("deadloadkn", "dead_load_kn"),
			get("concretempa", "concrete_mpa"),
		}
	case DisciplineMEP:
		return []int64{
			get("supplyflowlpm", "demandflowlpm", "flowlpm"),
			get("maxheadlosspa", "branchheadlosspa", "headlosspa"),
			get("availablethermalkw", "requiredthermalkw", "thermalkw"),
		}
	case DisciplineElectrical:
		return []int64{
			get("busratingamps", "demandamps", "amps"),
			get("faultcapacityka", "branchfaultka", "faultka"),
			get("nominalvoltagev", "linevoltagev", "voltagev"),
			get("maxvoltagedropbps", "estimateddropbps", "voltagedropbps"),
		}
	default:
		return []int64{}
	}
}

func collapseSTEPLines(raw string) []string {
	var statements []string
	var buf strings.Builder
	for _, line := range strings.Split(raw, "\n") {
		trimmed := strings.TrimSpace(line)
		if trimmed == "" || strings.HasPrefix(trimmed, "/*") || strings.HasPrefix(trimmed, "ISO-10303") ||
			trimmed == "HEADER;" || trimmed == "DATA;" || trimmed == "ENDSEC;" || strings.HasPrefix(trimmed, "END-ISO") {
			continue
		}
		buf.WriteString(trimmed)
		if strings.HasSuffix(trimmed, ";") {
			statements = append(statements, buf.String())
			buf.Reset()
		} else {
			buf.WriteByte(' ')
		}
	}
	return statements
}

func splitSTEPArgs(raw string) []string {
	var out []string
	var cur strings.Builder
	depth := 0
	inString := false

	for i := 0; i < len(raw); i++ {
		c := raw[i]
		if c == '\'' {
			inString = !inString
		}
		if !inString {
			if c == '(' {
				depth++
			} else if c == ')' && depth > 0 {
				depth--
			} else if c == ',' && depth == 0 {
				out = append(out, strings.TrimSpace(cur.String()))
				cur.Reset()
				continue
			}
		}
		cur.WriteByte(c)
	}
	if cur.Len() > 0 {
		out = append(out, strings.TrimSpace(cur.String()))
	}
	return out
}

func unquoteSTEP(s string) string {
	s = strings.TrimSpace(s)
	if len(s) >= 2 && s[0] == '\'' && s[len(s)-1] == '\'' {
		return strings.TrimSpace(s[1 : len(s)-1])
	}
	if s == "$" {
		return ""
	}
	return s
}
