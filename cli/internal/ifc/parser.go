package ifc

import (
	"bufio"
	"fmt"
	"io"
	"sort"
	"strconv"
	"strings"
)

type stepEntity struct {
	ID   string
	Type string
	Args []string
}

// ParseSTEP parses an ISO 16739-1 (.ifc) STEP Physical File (ISO-10303-21) and extracts
// structural, MEP, and electrical elements together with property sets and aggregation links.
func ParseSTEP(r io.Reader, salt string) ([]ExtractedNode, error) {
	entities, err := readSTEPEntities(r)
	if err != nil {
		return nil, err
	}
	if len(entities) == 0 {
		return nil, fmt.Errorf("no STEP entities found in IFC stream")
	}

	// 1. Collect IFCPROPERTYSINGLEVALUE values: entityID -> (propName, rawValue)
	singleProps := make(map[string][2]string)
	for id, ent := range entities {
		if ent.Type == "IFCPROPERTYSINGLEVALUE" && len(ent.Args) >= 3 {
			name := unquoteSTEP(ent.Args[0])
			val := ent.Args[2]
			singleProps[id] = [2]string{name, val}
		}
	}

	// 2. Collect IFCPROPERTYSET: psetID -> map[propName]rawValue
	propSets := make(map[string]map[string]string)
	for id, ent := range entities {
		if ent.Type == "IFCPROPERTYSET" && len(ent.Args) >= 5 {
			m := make(map[string]string)
			for _, ref := range parseSTEPList(ent.Args[4]) {
				if kv, ok := singleProps[ref]; ok {
					m[kv[0]] = kv[1]
				}
			}
			propSets[id] = m
		}
	}

	// 3. Attach property sets to target elements via IFCRELDEFINESBYPROPERTIES
	elemProps := make(map[string]map[string]string)
	for _, ent := range entities {
		if ent.Type == "IFCRELDEFINESBYPROPERTIES" && len(ent.Args) >= 6 {
			relTargets := parseSTEPList(ent.Args[4])
			psetRef := strings.TrimSpace(ent.Args[5])
			pset, ok := propSets[psetRef]
			if !ok {
				continue
			}
			for _, tgtID := range relTargets {
				if elemProps[tgtID] == nil {
					elemProps[tgtID] = make(map[string]string)
				}
				for k, v := range pset {
					elemProps[tgtID][k] = v
				}
			}
		}
	}

	// 4. Collect parent -> child dependency links from IFCRELAGGREGATES / IFCRELCONNECTSELEMENTS
	childParents := make(map[string][]string)
	for _, ent := range entities {
		if ent.Type == "IFCRELAGGREGATES" && len(ent.Args) >= 6 {
			parentRef := strings.TrimSpace(ent.Args[4])
			for _, childRef := range parseSTEPList(ent.Args[5]) {
				childParents[childRef] = append(childParents[childRef], parentRef)
			}
		}
		if ent.Type == "IFCRELCONNECTSELEMENTS" && len(ent.Args) >= 7 {
			relating := strings.TrimSpace(ent.Args[5])
			related := strings.TrimSpace(ent.Args[6])
			if relating != "" && related != "" {
				childParents[related] = append(childParents[related], relating)
			}
		}
	}

	// 5. Build deterministic sorted node list for supported construction entities.
	entityIDs := make([]string, 0, len(entities))
	for id := range entities {
		entityIDs = append(entityIDs, id)
	}
	sort.Slice(entityIDs, func(i, j int) bool {
		ni, errI := strconv.Atoi(strings.TrimPrefix(entityIDs[i], "#"))
		nj, errJ := strconv.Atoi(strings.TrimPrefix(entityIDs[j], "#"))
		if errI == nil && errJ == nil {
			return ni < nj
		}
		return entityIDs[i] < entityIDs[j]
	})

	stepToNodeID := make(map[string]string)
	prelim := make([]struct {
		stepID string
		ent    stepEntity
		node   ExtractedNode
	}, 0)

	for _, sid := range entityIDs {
		ent := entities[sid]
		disc, ok := classifyIFCEntity(ent.Type)
		if !ok {
			continue
		}
		guid := unquoteSTEP(argAt(ent.Args, 0))
		name := unquoteSTEP(argAt(ent.Args, 2))
		if name == "" {
			name = ent.Type + "_" + strings.TrimPrefix(sid, "#")
		}
		props := elemProps[sid]
		if props == nil {
			props = make(map[string]string)
		}
		nodeID := SanitizeNodeID(propOrDefault(props, "TaintNodeID", name))
		stepToNodeID[sid] = nodeID

		supply := extractSupplyVector(disc, props)
		digest := ComputeParamDigest(disc, guid, supply, salt)
		prelim = append(prelim, struct {
			stepID string
			ent    stepEntity
			node   ExtractedNode
		}{
			stepID: sid,
			ent:    ent,
			node: ExtractedNode{
				ID:           nodeID,
				Title:        name,
				Discipline:   disc,
				IfcGUID:      guid,
				IfcType:      ent.Type,
				SupplyParams: supply,
				SupplyCSV:    FormatCSV(supply),
				ParamDigest:  digest,
				Salt:         salt,
			},
		})
	}

	byID := make(map[string]ExtractedNode, len(prelim))
	for _, p := range prelim {
		byID[p.stepID] = p.node
	}

	nodes := make([]ExtractedNode, 0, len(prelim))
	for _, item := range prelim {
		props := elemProps[item.stepID]
		if props == nil {
			props = make(map[string]string)
		}
		for _, parentStepID := range childParents[item.stepID] {
			pNode, ok := byID[parentStepID]
			if !ok {
				continue
			}
			demand := extractDemandVector(pNode.Discipline, props)
			item.node.Edges = append(item.node.Edges, ExtractedEdge{
				ParentID:       pNode.ID,
				EdgeDiscipline: pNode.Discipline,
				DemandParams:   demand,
				DemandCSV:      FormatCSV(demand),
			})
		}
		nodes = append(nodes, item.node)
	}

	if len(nodes) == 0 {
		return nil, fmt.Errorf("no supported structural, MEP, or electrical IFC elements extracted")
	}
	return nodes, nil
}

func readSTEPEntities(r io.Reader) (map[string]stepEntity, error) {
	scanner := bufio.NewScanner(r)
	scanner.Buffer(make([]byte, 64*1024), 4*1024*1024)

	var stmtBuf strings.Builder
	entities := make(map[string]stepEntity)
	inData := false

	for scanner.Scan() {
		line := strings.TrimSpace(scanner.Text())
		if line == "" || strings.HasPrefix(line, "/*") {
			continue
		}
		upper := strings.ToUpper(line)
		if upper == "DATA;" {
			inData = true
			continue
		}
		if upper == "ENDSEC;" {
			inData = false
			continue
		}
		if !inData {
			continue
		}
		stmtBuf.WriteString(line)
		stmtBuf.WriteByte(' ')
		if !strings.HasSuffix(line, ";") {
			continue
		}

		stmt := strings.TrimSpace(stmtBuf.String())
		stmtBuf.Reset()
		stmt = strings.TrimSuffix(stmt, ";")

		ent, ok := parseSingleStatement(stmt)
		if ok {
			entities[ent.ID] = ent
		}
	}
	if err := scanner.Err(); err != nil {
		return nil, err
	}
	return entities, nil
}

func parseSingleStatement(stmt string) (stepEntity, bool) {
	if !strings.HasPrefix(stmt, "#") {
		return stepEntity{}, false
	}
	eqIdx := strings.IndexByte(stmt, '=')
	if eqIdx <= 1 {
		return stepEntity{}, false
	}
	id := strings.TrimSpace(stmt[:eqIdx])
	rhs := strings.TrimSpace(stmt[eqIdx+1:])
	openIdx := strings.IndexByte(rhs, '(')
	closeIdx := strings.LastIndexByte(rhs, ')')
	if openIdx <= 0 || closeIdx <= openIdx {
		return stepEntity{}, false
	}
	entType := strings.ToUpper(strings.TrimSpace(rhs[:openIdx]))
	argStr := rhs[openIdx+1 : closeIdx]
	return stepEntity{
		ID:   id,
		Type: entType,
		Args: splitTopLevelCSV(argStr),
	}, true
}

func splitTopLevelCSV(s string) []string {
	var parts []string
	var cur strings.Builder
	depth := 0
	inQuote := false

	for i := 0; i < len(s); i++ {
		c := s[i]
		if c == '\'' {
			inQuote = !inQuote
			cur.WriteByte(c)
			continue
		}
		if !inQuote {
			if c == '(' {
				depth++
			} else if c == ')' && depth > 0 {
				depth--
			} else if c == ',' && depth == 0 {
				parts = append(parts, strings.TrimSpace(cur.String()))
				cur.Reset()
				continue
			}
		}
		cur.WriteByte(c)
	}
	if cur.Len() > 0 {
		parts = append(parts, strings.TrimSpace(cur.String()))
	}
	return parts
}

func parseSTEPList(raw string) []string {
	t := strings.TrimSpace(raw)
	if !strings.HasPrefix(t, "(") || !strings.HasSuffix(t, ")") {
		return nil
	}
	inner := strings.TrimSpace(t[1 : len(t)-1])
	if inner == "" {
		return nil
	}
	items := splitTopLevelCSV(inner)
	out := make([]string, 0, len(items))
	for _, it := range items {
		out = append(out, strings.TrimSpace(it))
	}
	return out
}

func unquoteSTEP(raw string) string {
	t := strings.TrimSpace(raw)
	if t == "$" || t == "*" {
		return ""
	}
	if len(t) >= 2 && t[0] == '\'' && t[len(t)-1] == '\'' {
		return strings.ReplaceAll(t[1:len(t)-1], "''", "'")
	}
	return t
}

func argAt(args []string, idx int) string {
	if idx < 0 || idx >= len(args) {
		return ""
	}
	return args[idx]
}

func propOrDefault(props map[string]string, key, fallback string) string {
	if v, ok := props[key]; ok {
		u := unquoteSTEP(v)
		if u != "" {
			return u
		}
	}
	return fallback
}

func classifyIFCEntity(ifcType string) (string, bool) {
	switch ifcType {
	case "IFCSLAB", "IFCCOLUMN", "IFCBEAM", "IFCFOOTING", "IFCWALL", "IFCMEMBER":
		return DisciplineStructural, true
	case "IFCCHILLER", "IFCAIRTERMINAL", "IFCPUMP", "IFCPIPEFITTING", "IFCPIPESEGMENT", "IFCENERGYCONVERSIONDEVICE":
		return DisciplineMEP, true
	case "IFCELECTRICDISTRIBUTIONBOARD", "IFCTRANSFORMER", "IFCSWITCHINGDEVICE", "IFCCABLECARRIERSEGMENT":
		return DisciplineElectrical, true
	default:
		return "", false
	}
}

func extractSupplyVector(disc string, props map[string]string) []int64 {
	switch disc {
	case DisciplineStructural:
		return []int64{
			propInt(props, "SlabThicknessMM", 1, 350),
			propInt(props, "MaxShearKN", 1, 1200),
			propInt(props, "DeadLoadKN", 1, 200),
			propInt(props, "ConcreteMPa", 1, 40),
		}
	case DisciplineMEP:
		return []int64{
			propInt(props, "SupplyFlowLPM", 1, 900),
			propInt(props, "MaxHeadLossPa", 1, 45000),
			propInt(props, "AvailableThermalKW", 1, 500),
		}
	case DisciplineElectrical:
		return []int64{
			propInt(props, "BusRatingAmps", 1, 800),
			propInt(props, "FaultCapacityKA", 1, 65),
			propInt(props, "NominalVoltageV", 1, 480),
			propInt(props, "MaxVoltageDropBps", 1, 300),
		}
	default:
		return nil
	}
}

func extractDemandVector(edgeDisc string, props map[string]string) []int64 {
	switch edgeDisc {
	case DisciplineStructural:
		return []int64{
			propInt(props, "ReactionKN", 1, 220),
			propInt(props, "MinSlabMM", 1, 300),
			propInt(props, "MinConcreteMPa", 1, 35),
			propInt(props, "SafetyFactorBps", 1, 15000),
		}
	case DisciplineMEP:
		return []int64{
			propInt(props, "DemandFlowLPM", 1, 300),
			propInt(props, "BranchHeadLossPa", 1, 25000),
			propInt(props, "RequiredThermalKW", 1, 180),
		}
	case DisciplineElectrical:
		return []int64{
			propInt(props, "DemandAmps", 1, 250),
			propInt(props, "BranchFaultKA", 1, 42),
			propInt(props, "LineVoltageV", 1, 480),
			propInt(props, "EstimatedDropBps", 1, 200),
		}
	default:
		return nil
	}
}

func propInt(props map[string]string, key string, scale float64, fallback int64) int64 {
	raw, ok := props[key]
	if !ok {
		return fallback
	}
	v, err := ParseFixedUnit(raw, scale)
	if err != nil {
		return fallback
	}
	return v
}
