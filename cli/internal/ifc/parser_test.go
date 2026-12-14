package ifc

import (
	"os"
	"path/filepath"
	"testing"
)

func TestParseSTEPAndDigestDeterminism(t *testing.T) {
	f, err := os.Open(filepath.Join("..", "..", "testdata", "sample_tower.ifc"))
	if err != nil {
		t.Fatalf("open sample_tower.ifc: %v", err)
	}
	defer f.Close()

	nodes, err := ParseSTEP(f, "")
	if err != nil {
		t.Fatalf("ParseSTEP: %v", err)
	}
	if len(nodes) != 2 {
		t.Fatalf("expected 2 elements, got %d", len(nodes))
	}

	var slab, chiller ExtractedNode
	for _, n := range nodes {
		if n.ID == "ROOT_SLAB" {
			slab = n
		}
		if n.ID == "ROOF_CHILLER" {
			chiller = n
		}
	}
	if slab.SupplyCSV != "350,1200,200,40" {
		t.Fatalf("unexpected slab params: %s", slab.SupplyCSV)
	}
	if chiller.SupplyCSV != "600,32000,320" {
		t.Fatalf("unexpected chiller params: %s", chiller.SupplyCSV)
	}
	if len(chiller.Edges) != 1 || chiller.Edges[0].ParentID != "ROOT_SLAB" || chiller.Edges[0].EdgeDiscipline != DisciplineStructural {
		t.Fatalf("expected IFCRELAGGREGATES parent ROOT_SLAB (STRUCTURAL), got %+v", chiller.Edges)
	}
	if len(slab.ParamDigest) != 64 {
		t.Fatalf("invalid digest len: %d", len(slab.ParamDigest))
	}
	expectedDigest := ComputeParamDigest(DisciplineStructural, "2O2Fr$t4X79901", []int64{350, 1200, 200, 40}, "")
	if slab.ParamDigest != expectedDigest {
		t.Fatalf("digest mismatch: got %s want %s", slab.ParamDigest, expectedDigest)
	}
}

func TestParseScheduleCSV(t *testing.T) {
	f, err := os.Open(filepath.Join("..", "..", "testdata", "structural_schedule.csv"))
	if err != nil {
		t.Fatalf("open csv: %v", err)
	}
	defer f.Close()

	nodes, err := ParseScheduleCSV(f, "")
	if err != nil {
		t.Fatalf("ParseScheduleCSV: %v", err)
	}
	if len(nodes) != 3 {
		t.Fatalf("expected 3 nodes, got %d", len(nodes))
	}
	chiller := nodes[2]
	if chiller.ID != "CHILLER_P1" {
		t.Fatalf("expected CHILLER_P1, got %s", chiller.ID)
	}
	if len(chiller.Edges) != 2 {
		t.Fatalf("expected 2 edges on CHILLER_P1, got %d", len(chiller.Edges))
	}
	if chiller.Edges[0].ParentID != "ROOT_SLAB" || chiller.Edges[0].DemandCSV != "180,300,35,15000" {
		t.Fatalf("unexpected first edge: %+v", chiller.Edges[0])
	}
	if chiller.Edges[1].ParentID != "MAIN_SWG" || chiller.Edges[1].DemandCSV != "300,40,480,200" {
		t.Fatalf("unexpected second edge: %+v", chiller.Edges[1])
	}
}
