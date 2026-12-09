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
	coordAddr  = testutils.TestAddress("coordinator")
	structPE   = testutils.TestAddress("struct-pe")
	mepPE      = testutils.TestAddress("mep-pe")
	steelSub   = testutils.TestAddress("steel-sub")
	hvacSub    = testutils.TestAddress("hvac-sub")
	sampleDig  = strings.Repeat("a", 64)
	sampleDigB = strings.Repeat("b", 64)
	sampleDigC = strings.Repeat("c", 64)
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

	RegisterNode(cross(cur), "ROOT_SLAB", "Roof Transfer Slab", taintmath.DisciplineStructural, "IFC-SLAB-01", structPE, steelSub, sampleDig, "", "350,1200,200,40")
	RegisterNode(cross(cur), "MAIN_SWG", "Main 480V Switchgear", taintmath.DisciplineElectrical, "IFC-SWG-01", mepPE, hvacSub, sampleDig, "", "800,65,480,300")
	RegisterNode(cross(cur), "ROOF_CHILLER", "Penthouse Chiller #1", taintmath.DisciplineMEP, "IFC-CH-01", mepPE, hvacSub, sampleDigB, "ipfs://sealed-chiller", "1000,45000,500")

	AddDependency(cross(cur), "ROOF_CHILLER", "ROOT_SLAB", taintmath.DisciplineStructural, "", "240,300,35,15000")
	AddDependency(cross(cur), "ROOF_CHILLER", "MAIN_SWG", taintmath.DisciplineElectrical, "", "300,40,480,200")

	testing.SetRealm(testing.NewUserRealm(structPE))
	uassert.Equal(t, StatusApproved, ApproveRootNode(cross(cur), "ROOT_SLAB"))
	testing.SetRealm(testing.NewUserRealm(mepPE))
	uassert.Equal(t, StatusApproved, ApproveRootNode(cross(cur), "MAIN_SWG"))

	testing.SetRealm(testing.NewUserRealm(hvacSub))
	uassert.Equal(t, StatusApproved, VerifyAndAdvance(cross(cur), "ROOF_CHILLER", false, true))

	uassert.Equal(t, int64(360), nodes.Get("ROOT_SLAB").(*WorkNode).CumulativePrimary)
	uassert.Equal(t, int64(375), nodes.Get("MAIN_SWG").(*WorkNode).CumulativePrimary)

	uassert.Equal(t, StatusApproved, VerifyAndAdvance(cross(cur), "ROOF_CHILLER", false, true))
	uassert.Equal(t, int64(360), nodes.Get("ROOT_SLAB").(*WorkNode).CumulativePrimary)

	testing.SetRealm(testing.NewUserRealm(structPE))
	newEpoch := PublishUpstreamAddendum(cross(cur), "ROOT_SLAB", sampleDigC, "", "280,1200,200,40")
	uassert.Equal(t, uint64(2), newEpoch)
	uassert.Equal(t, StatusApproved, ApproveRootNode(cross(cur), "ROOT_SLAB"))

	testing.SetRealm(testing.NewUserRealm(hvacSub))
	status := VerifyAndAdvance(cross(cur), "ROOF_CHILLER", false, true)
	uassert.Equal(t, StatusChangeOrderHold, status)
	chiller := nodes.Get("ROOF_CHILLER").(*WorkNode)
	uassert.True(t, strings.Contains(chiller.HoldReason, "STALE_ANCESTOR:ROOT_SLAB@epoch=2"))
	uassert.Equal(t, uint64(1), chiller.ActiveDossierID)

	// Re-verifying while dossier #1 is unresolved must abort; LeadPE resolves dossier #1 first.
	testing.SetRealm(testing.NewUserRealm(mepPE))
	uassert.AbortsContains(t, cur, "resolve active hold dossier", func() {
		VerifyAndAdvance(cross(cur), "ROOF_CHILLER", true, true)
	})
	ResolveChangeOrderHold(cross(cur), 1, "Acknowledge epoch 2 for bearing re-evaluation")

	status2 := VerifyAndAdvance(cross(cur), "ROOF_CHILLER", true, true)
	uassert.Equal(t, StatusChangeOrderHold, status2)
	d2 := dossiers.Get(taintcodec.PadUint64(2)).(*HoldDossier)
	uassert.Equal(t, "PHYSICAL_VIOLATION:ROOF_CHILLER->ROOT_SLAB:SLAB_THICKNESS_UNDER_MINIMUM", d2.ReasonCode)
	uassert.Equal(t, int64(-20), d2.Margin)
}

func TestRemoveDependencyReleasesCumulativeLoad(cur realm, t *testing.T) {
	resetRealmState(coordAddr)
	testing.SetRealm(testing.NewUserRealm(coordAddr))

	RegisterNode(cross(cur), "SLAB", "Slab", taintmath.DisciplineStructural, "G1", structPE, steelSub, sampleDig, "", "350,1200,200,40")
	RegisterNode(cross(cur), "BEAM", "Beam", taintmath.DisciplineStructural, "G2", structPE, steelSub, sampleDig, "", "350,1200,200,40")
	AddDependency(cross(cur), "BEAM", "SLAB", taintmath.DisciplineStructural, "", "200,300,35,15000")

	testing.SetRealm(testing.NewUserRealm(structPE))
	ApproveRootNode(cross(cur), "SLAB")
	uassert.Equal(t, StatusApproved, VerifyAndAdvance(cross(cur), "BEAM", false, true))
	uassert.Equal(t, int64(300), nodes.Get("SLAB").(*WorkNode).CumulativePrimary)

	RemoveDependency(cross(cur), "BEAM", "SLAB")
	uassert.Equal(t, int64(0), nodes.Get("SLAB").(*WorkNode).CumulativePrimary)
	uassert.Equal(t, StatusDraft, nodes.Get("BEAM").(*WorkNode).Status)
	uassert.Equal(t, 0, len(nodes.Get("BEAM").(*WorkNode).Parents))
}

func TestScavengeIndexedGraceAndRenderPagination(cur realm, t *testing.T) {
	resetRealmState(coordAddr)
	testing.SetRealm(testing.NewUserRealm(coordAddr))

	RegisterNode(cross(cur), "N1", "Foundation", taintmath.DisciplineStructural, "G1", structPE, steelSub, sampleDig, "", "400,1500,200,40")
	testing.SetRealm(testing.NewUserRealm(structPE))
	PublishUpstreamAddendum(cross(cur), "N1", sampleDigB, "", "420,1500,200,40")

	MarkHistoryResolved(cross(cur), 1)
	uassert.Equal(t, 1, resolvedQueue.Size())
	uassert.Equal(t, 0, ScavengeResolvedHistory(cross(cur), 10))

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
