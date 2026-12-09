package ifc

import (
	"os"
	"path/filepath"
	"testing"
)

func TestParseSTEPAndDigestDeterminism(t *testing.T) {
	raw, err := os.ReadFile(filepath.Join("..", "..", "testdata", "sample_tower.ifc"))
	if err != nil {
		t.Fatalf("read sample_tower.ifc: %v", err)
	}
	elems, err := ParseSTEP(string(raw), "")
	if err != nil {
		t.Fatalf("ParseSTEP: %v", err)
	}
	if len(elems) != 2 {
		t.Fatalf("expected 2 elements, got %d", len(elems))
	}

	var slab, chiller ExtractedElement
	for _, el := range elems {
		if el.NodeID == "ROOT_SLAB" {
			slab = el
		}
		if el.NodeID == "ROOF_CHILLER" {
			chiller = el
		}
	}
	if slab.ParamsCSV != "350,1200,200,40" {
		t.Fatalf("unexpected slab params: %s", slab.ParamsCSV)
	}
	if chiller.ParamsCSV != "600,32000,320" {
		t.Fatalf("unexpected chiller params: %s", chiller.ParamsCSV)
	}
	if len(chiller.ParentIDs) != 1 || chiller.ParentIDs[0] != "ROOT_SLAB" {
		t.Fatalf("expected IFCRELAGGREGATES parent ROOT_SLAB, got %v", chiller.ParentIDs)
	}
	if len(slab.ParamDigest) != 64 {
		t.Fatalf("invalid digest len: %d", len(slab.ParamDigest))
	}
}

func TestParseScheduleCSV(t *testing.T) {
	f, err := os.Open(filepath.Join("..", "..", "testdata", "structural_schedule.csv"))
	if err != nil {
		t.Fatalf("open csv: %v", err)
	}
	defer f.Close()

	elems, err := ParseScheduleCSV(f, "")
	if err != nil {
		t.Fatalf("ParseScheduleCSV: %v", err)
	}
	if len(elems) != 2 {
		t.Fatalf("expected 2 rows, got %d", len(elems))
	}
	if elems[1].ParentIDs[0] != "ROOT_SLAB" || elems[1].ParentIDs[1] != "MAIN_SWG" {
		t.Fatalf("unexpected parent ids: %v", elems[1].ParentIDs)
	}
}
