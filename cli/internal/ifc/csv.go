package ifc

import (
	"encoding/csv"
	"fmt"
	"io"
	"strings"
)

// ParseScheduleCSV parses normalized construction schedule spreadsheets into ExtractedNodes.
// Required columns: node_id,title,discipline,ifc_guid,supply_params,parent_id,edge_discipline,demand_params
func ParseScheduleCSV(r io.Reader, salt string) ([]ExtractedNode, error) {
	cr := csv.NewReader(r)
	cr.TrimLeadingSpace = true

	rows, err := cr.ReadAll()
	if err != nil {
		return nil, err
	}
	if len(rows) < 2 {
		return nil, fmt.Errorf("schedule CSV must include header plus at least 1 data row")
	}

	header := make(map[string]int)
	for idx, col := range rows[0] {
		header[strings.ToLower(strings.TrimSpace(col))] = idx
	}
	required := []string{"node_id", "title", "discipline", "ifc_guid", "supply_params"}
	for _, req := range required {
		if _, ok := header[req]; !ok {
			return nil, fmt.Errorf("missing CSV column %q", req)
		}
	}

	order := make([]string, 0)
	byID := make(map[string]*ExtractedNode)

	for rowIdx, row := range rows[1:] {
		if len(row) == 0 {
			continue
		}
		id := SanitizeNodeID(colVal(row, header, "node_id"))
		title := strings.TrimSpace(colVal(row, header, "title"))
		disc := strings.ToUpper(strings.TrimSpace(colVal(row, header, "discipline")))
		guid := strings.TrimSpace(colVal(row, header, "ifc_guid"))
		supplyRaw := strings.TrimSpace(colVal(row, header, "supply_params"))

		supplyVec, err := parseIntList(supplyRaw)
		if err != nil {
			return nil, fmt.Errorf("row %d supply_params: %w", rowIdx+2, err)
		}

		node, exists := byID[id]
		if !exists {
			node = &ExtractedNode{
				ID:           id,
				Title:        title,
				Discipline:   disc,
				IfcGUID:      guid,
				IfcType:      "CSV_SCHEDULE",
				SupplyParams: supplyVec,
				SupplyCSV:    FormatCSV(supplyVec),
				ParamDigest:  ComputeParamDigest(disc, guid, supplyVec, salt),
				Salt:         salt,
			}
			byID[id] = node
			order = append(order, id)
		}

		parentID := strings.TrimSpace(colVal(row, header, "parent_id"))
		if parentID != "" {
			edgeDisc := strings.ToUpper(strings.TrimSpace(colVal(row, header, "edge_discipline")))
			if edgeDisc == "" {
				edgeDisc = disc
			}
			demandRaw := strings.TrimSpace(colVal(row, header, "demand_params"))
			demandVec, err := parseIntList(demandRaw)
			if err != nil {
				return nil, fmt.Errorf("row %d demand_params: %w", rowIdx+2, err)
			}
			node.Edges = append(node.Edges, ExtractedEdge{
				ParentID:       SanitizeNodeID(parentID),
				EdgeDiscipline: edgeDisc,
				DemandParams:   demandVec,
				DemandCSV:      FormatCSV(demandVec),
			})
		}
	}

	out := make([]ExtractedNode, 0, len(order))
	for _, id := range order {
		out = append(out, *byID[id])
	}
	return out, nil
}

func colVal(row []string, header map[string]int, name string) string {
	idx, ok := header[name]
	if !ok || idx >= len(row) {
		return ""
	}
	return row[idx]
}

func parseIntList(raw string) ([]int64, error) {
	if strings.TrimSpace(raw) == "" {
		return nil, nil
	}
	sep := ";"
	if !strings.Contains(raw, ";") {
		sep = "|"
	}
	if !strings.Contains(raw, ";") && !strings.Contains(raw, "|") {
		sep = ","
	}
	parts := strings.Split(raw, sep)
	out := make([]int64, 0, len(parts))
	for _, p := range parts {
		v, err := ParseFixedUnit(p, 1)
		if err != nil {
			return nil, err
		}
		out = append(out, v)
	}
	return out, nil
}
