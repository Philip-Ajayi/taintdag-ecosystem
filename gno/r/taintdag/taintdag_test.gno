package taintdag

import (
	"strings"
	"testing"

	"gno.land/p/g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5/taintdag/taintcodec/v0"
	"gno.land/p/g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5/taintdag/taintmath/v0"
	"gno.land/p/nt/avl/v0"
	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
)

var (
	coordAddr   = testutils.TestAddress("coordinator")
	structPE    = testutils.TestAddress("struct-pe")
	mepPE       = testutils.TestAddress("mep-pe")
	steelSub    = testutils.TestAddress("steel-sub")
	hvacSub     = testutils.TestAddress("hvac-sub")
	sampleDig   = strings.Repeat("a", 64)
	sampleDigB  = strings.Repeat("b", 64)
	sampleDigC  = strings.Repeat("c", 64)
)

func resetRealmState(coord address) {
	coordinator = coord
	pendingCoordinator = ""
	authorizedAdapters = avl.Tree{}
	nodes = avl.Tree{}
	childrenIndex = avl.Tree{}
	attestations = avl.Tree{}
	dossiers = avl.Tree{}
	historyLog = avl.Tree{}
	resolvedQueue = avl.Tree{}
	nextDossierID = 0
	nextHistorySeq = 0
}

func TestEndToEndMultiTradeLazyInvalidationAndVerification(cur realm, t *testing.T) {
	resetRealmState(coordAddr)
	testing.SetRealm(testing.NewUserRealm(coordAddr))

	slabSupply := []int64{350, 1200, 200, 40} // 350mm, 1200kN shear, 200kN dead, 40MPa
	swgSupply := []int64{800, 65, 480, 300}   // 800A, 65kAIC, 480V, 3% max drop
	chillerSupply := []int64{1000, 45000, 500}

	RegisterNode(cross(cur), "ROOT_SLAB", "Roof Transfer Slab", taintmath.DisciplineStructural, "IFC-SLAB-01", structPE, steelSub, sampleDig, "", slabSupply)
	RegisterNode(cross(cur), "MAIN_SWG", "Main 480V Switchgear", taintmath.DisciplineElectrical, "IFC-SWG-01", mepPE, hvacSub, sampleDig, "", swgSupply)
	RegisterNode(cross(cur), "ROOF_CHILLER", "Penthouse Chiller #1", taintmath.DisciplineMEP, "IFC-CH-01", mepPE, hvacSub, sampleDigB, "ipfs://sealed-chiller", chillerSupply)

	// Chiller bears structurally on ROOT_SLAB and draws electrical feed from MAIN_SWG.
	AddDependency(cross(cur), "ROOF_CHILLER", "ROOT_SLAB", taintmath.DisciplineStructural, "", []int64{240, 300, 35, 15000})
	AddDependency(cross(cur), "ROOF_CHILLER", "MAIN_SWG", taintmath.DisciplineElectrical, "", []int64{300, 40, 480, 200})

	// Approve both root nodes as their LeadPEs.
	testing.SetRealm(testing.NewUserRealm(structPE))
	uassert.Equal(t, StatusApproved, ApproveRootNode(cross(cur), "ROOT_SLAB"))
	testing.SetRealm(testing.NewUserRealm(mepPE))
	uassert.Equal(t, StatusApproved, ApproveRootNode(cross(cur), "MAIN_SWG"))

	// Verify Chiller as HVAC subcontractor.
	testing.SetRealm(testing.NewUserRealm(hvacSub))
	uassert.Equal(t, StatusApproved, VerifyAndAdvance(cross(cur), "ROOF_CHILLER", false, true))

	// Check cumulative consumption persisted on both parents.
	slabNode := nodes.Get("ROOT_SLAB").(*WorkNode)
	swgNode := nodes.Get("MAIN_SWG").(*WorkNode)
	uassert.Equal(t, int64(360), slabNode.CumulativePrimary) // 240 * 1.5 = 360kN
	uassert.Equal(t, int64(375), swgNode.CumulativePrimary)  // 300 * 1.25 = 375A

	// Re-verifying the same node must be 100% idempotent (no double-counting).
	uassert.Equal(t, StatusApproved, VerifyAndAdvance(cross(cur), "ROOF_CHILLER", false, true))
	uassert.Equal(t, int64(360), nodes.Get("ROOT_SLAB").(*WorkNode).CumulativePrimary)

	// Upstream O(1) addendum reduces slab thickness from 350mm to 280mm (violates MinSlabMM = 300).
	testing.SetRealm(testing.NewUserRealm(structPE))
	newEpoch := PublishUpstreamAddendum(cross(cur), "ROOT_SLAB", sampleDigC, "", []int64{280, 1200, 200, 40})
	uassert.Equal(t, uint64(2), newEpoch)
	uassert.Equal(t, StatusApproved, ApproveRootNode(cross(cur), "ROOT_SLAB"))

	// Downstream VerifyAndAdvance catches stale epoch and opens Change Order Hold dossier.
	testing.SetRealm(testing.NewUserRealm(hvacSub))
	status := VerifyAndAdvance(cross(cur), "ROOF_CHILLER", false, true)
	uassert.Equal(t, StatusChangeOrderHold, status)
	chiller := nodes.Get("ROOF_CHILLER").(*WorkNode)
	uassert.True(t, strings.Contains(chiller.HoldReason, "STALE_ANCESTOR:ROOT_SLAB@epoch=2"))
	uassert.Equal(t, uint64(1), chiller.ActiveDossierID)

	// PE acknowledges epoch 2; physical violation against 280mm slab triggers quantified dossier #2.
	testing.SetRealm(testing.NewUserRealm(mepPE))
	status2 := VerifyAndAdvance(cross(cur), "ROOF_CHILLER", true, true)
	uassert.Equal(t, StatusChangeOrderHold, status2)
	d2 := dossiers.Get(taintcodec.PadUint64(2)).(*HoldDossier)
	uassert.Equal(t, "PHYSICAL_VIOLATION:ROOF_CHILLER->ROOT_SLAB:SLAB_THICKNESS_UNDER_MINIMUM", d2.ReasonCode)
	uassert.Equal(t, int64(-20), d2.Margin)
}

func TestScavengeIndexedGraceAndRenderPagination(cur realm, t *testing.T) {
	resetRealmState(coordAddr)
	testing.SetRealm(testing.NewUserRealm(coordAddr))

	RegisterNode(cross(cur), "N1", "Foundation", taintmath.DisciplineStructural, "G1", structPE, steelSub, sampleDig, "", []int64{400, 1500, 200, 40})
	testing.SetRealm(testing.NewUserRealm(structPE))
	PublishUpstreamAddendum(cross(cur), "N1", sampleDigB, "", []int64{420, 1500, 200, 40})

	// Mark seq 1 resolved while leaving seq 2 unresolved; indexed scavenge skips unresolved seq 2 cleanly.
	MarkHistoryResolved(cross(cur), 1)
	uassert.Equal(t, 1, resolvedQueue.Size())

	// Before grace period elapses, 0 records are scavenged.
	uassert.Equal(t, 0, ScavengeResolvedHistory(cross(cur), 10))

	// Advance recorded height offset directly in unit test to simulate ScavengeGraceBlocks passing.
	rec1 := historyLog.Get(taintcodec.PadUint64(1)).(*HistoryRecord)
	rec1.Height = currentHeight() - ScavengeGraceBlocks - 1
	historyLog.Set(taintcodec.PadUint64(1), rec1)

	removed := ScavengeResolvedHistory(cross(cur), 10)
	uassert.Equal(t, 1, removed)
	uassert.Equal(t, 0, resolvedQueue.Size())
	uassert.Equal(t, 1, historyLog.Size())

	out := Render("")
	uassert.True(t, strings.Contains(out, "TaintDAG Specification Dependency Engine"))
	uassert.True(t, strings.Contains(Render("nodes/N1"), "Foundation"))
	uassert.True(t, strings.Contains(GetSnapshotJSON(1, 10), `"id":"N1"`))
}
