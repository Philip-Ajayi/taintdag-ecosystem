package ifc

import (
	"os"
	"path/filepath"
	"testing"
)

func TestParseSTEPAndDigestParity(t *testing.T) {
	f, err := os.Open(filepath.Join("..", "..", "testdata", "sample_tower.ifc"))
	if err != nil {
		t.Fatalf("open sample_tower.ifc: %v", err)
	}
	defer f.Close()

	nodes, err := ParseSTEP(f, "tower-salt")
	if err != nil {
		t.Fatalf("ParseSTEP: %v", err)
	}
	if len(nodes) != 2 {
		t.Fatalf("expected 2 nodes, got %d", len(nodes))
	}
	if nodes[0].ID != "ROOT_SLAB" || nodes[0].SupplyCSV != "350,1200,200,40" {
		t.Fatalf("unexpected slab node: %+v", nodes[0])
	}
	if nodes[1].ID != "CHILLER_P1" || len(nodes[1].Edges) != 1 || nodes[1].Edges[0].ParentID != "ROOT_SLAB" {
		t.Fatalf("unexpected chiller node: %+v", nodes[1])
	}
	if nodes[1].Edges[0].DemandCSV != "180,300,35,15000" {
		t.Fatalf("unexpected demand csv: %s", nodes[1].Edges[0].DemandCSV)
	}
	if len(nodes[0].ParamDigest) != 64 {
		t.Fatalf("expected 64-hex digest, got %q", nodes[0].ParamDigest)
	}
}

func TestParseScheduleCSVMultiParentMerge(t *testing.T) {
	f, err := os.Open(filepath.Join("..", "..", "testdata", "structural_schedule.csv"))
	if err != nil {
		t.Fatalf("open csv: %v", err)
	}
	defer f.Close()

	nodes, err := ParseScheduleCSV(f, "csv-salt")
	if err != nil {
		t.Fatalf("ParseScheduleCSV: %v", err)
	}
	if len(nodes) != 3 {
		t.Fatalf("expected 3 merged nodes, got %d", len(nodes))
	}
	chiller := nodes[2]
	if chiller.ID != "CHILLER_P1" || len(chiller.Edges) != 2 {
		t.Fatalf("expected CHILLER_P1 with 2 edges, got %+v", chiller)
	}
}
