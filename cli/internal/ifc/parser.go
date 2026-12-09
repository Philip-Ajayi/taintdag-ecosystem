package ifc

import (
	"fmt"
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

func ParseSTEP(content string, salt string) ([]ExtractedElement, error) {
	collapsed := collapseSTEPLines(content)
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

	stepToNodeID := make(map[string]string)
	prelim := make([]struct {
		stepID string
		el     ExtractedElement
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
		nodeID := sanitizeNodeID(name)
		stepToNodeID[id] = nodeID
		props := elemProps[id]
		params := extractDisciplineParams(ent.Type, disc, props)
		digest := ComputeParamDigest(disc, guid, params, salt)

		prelim = append(prelim, struct {
			stepID string
			el     ExtractedElement
		}{
			stepID: id,
			el: ExtractedElement{
				NodeID:      nodeID,
				Title:       name,
				IfcGUID:     guid,
				IfcType:     ent.Type,
				Discipline:  disc,
				Params:      params,
				ParamsCSV:   FormatInt64CSV(params),
				ParamDigest: digest,
			},
		})
	}

	var out []ExtractedElement
	for _, item := range prelim {
		seenParent := make(map[string]bool)
		for _, pStep := range childToParentStep[item.stepID] {
			pNodeID, ok := stepToNodeID[pStep]
			if ok && !seenParent[pNodeID] {
				seenParent[pNodeID] = true
				item.el.ParentIDs = append(item.el.ParentIDs, pNodeID)
			}
		}
		out = append(out, item.el)
	}

	sort.Slice(out, func(i, j int) bool {
		return out[i].NodeID < out[j].NodeID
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

func sanitizeNodeID(name string) string {
	var b strings.Builder
	for i := 0; i < len(name) && b.Len() < 64; i++ {
		c := name[i]
		switch {
		case (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9'):
			b.WriteByte(c)
		case c == '-' || c == '_' || c == '.':
			b.WriteByte(c)
		case c == ' ':
			b.WriteByte('_')
		}
	}
	if b.Len() == 0 {
		return "NODE_UNKNOWN"
	}
	return strings.ToUpper(b.String())
}
