package taintdag

import (
	"strings"
	"testing"

	"gno.land/p/g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5/taintdag/taintmath/v0"
	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
)

func TestAdversarialAuthBypassBlocked(cur realm, t *testing.T) {
	resetRealmState(coordAddr)
	testing.SetRealm(testing.NewUserRealm(coordAddr))

	RegisterNode(cross(cur), "SLAB", "Slab", taintmath.DisciplineStructural, "G1", structPE, steelSub, sampleDig, "", []int64{350, 1200, 200, 40})
	RegisterNode(cross(cur), "BEAM", "Beam", taintmath.DisciplineStructural, "G2", structPE, steelSub, sampleDig, "", []int64{350, 1200, 200, 40})
	AddDependency(cross(cur), "BEAM", "SLAB", taintmath.DisciplineStructural, "", []int64{200, 300, 35, 15000})

	testing.SetRealm(testing.NewUserRealm(structPE))
	ApproveRootNode(cross(cur), "SLAB")

	// Unauthorized third-party realm must be rejected even when edge RequiredAdapter is empty.
	testing.SetRealm(testing.NewCodeRealm("gno.land/r/evil/attacker"))
	uassert.AbortsContains(t, cur, "not authorized to verify", func() {
		VerifyAndAdvance(cross(cur), "BEAM", false, true)
	})

	// Unauthorized stranger EOA must be rejected.
	stranger := testutils.TestAddress("stranger")
	testing.SetRealm(testing.NewUserRealm(stranger))
	uassert.AbortsContains(t, cur, "not authorized to verify", func() {
		VerifyAndAdvance(cross(cur), "BEAM", false, true)
	})

	// Subcontractor cannot unilaterally acknowledge an upstream spec shift (ackNewEpochs=true).
	testing.SetRealm(testing.NewUserRealm(steelSub))
	uassert.AbortsContains(t, cur, "only LeadPE or coordinator may acknowledge", func() {
		VerifyAndAdvance(cross(cur), "BEAM", true, true)
	})
}

func TestAtomicRollbackPreventsPartialPinnedEpochMutation(cur realm, t *testing.T) {
	resetRealmState(coordAddr)
	testing.SetRealm(testing.NewUserRealm(coordAddr))

	RegisterNode(cross(cur), "P1", "Parent 1", taintmath.DisciplineStructural, "G1", structPE, steelSub, sampleDig, "", []int64{350, 1200, 200, 40})
	RegisterNode(cross(cur), "P2", "Parent 2", taintmath.DisciplineStructural, "G2", structPE, steelSub, sampleDig, "", []int64{250, 1200, 200, 40})
	RegisterNode(cross(cur), "CHILD", "Transfer Beam", taintmath.DisciplineStructural, "G3", structPE, steelSub, sampleDig, "", []int64{350, 1200, 200, 40})

	AddDependency(cross(cur), "CHILD", "P1", taintmath.DisciplineStructural, "", []int64{100, 300, 35, 15000})
	AddDependency(cross(cur), "CHILD", "P2", taintmath.DisciplineStructural, "", []int64{100, 300, 35, 15000}) // P2 slab is 250 < 300 -> fails!

	testing.SetRealm(testing.NewUserRealm(structPE))
	ApproveRootNode(cross(cur), "P1")
	ApproveRootNode(cross(cur), "P2")

	// Advance P1 to epoch 2.
	PublishUpstreamAddendum(cross(cur), "P1", sampleDigB, "", []int64{360, 1200, 200, 40})
	ApproveRootNode(cross(cur), "P1")

	// LeadPE calls VerifyAndAdvance with ackNewEpochs=true: edge 0 (P1) passes, edge 1 (P2) fails physically.
	// Edge 0's PinnedEpoch MUST remain 1 (unmutated) because overall verification entered CHANGE_ORDER_HOLD.
	status := VerifyAndAdvance(cross(cur), "CHILD", true, true)
	uassert.Equal(t, StatusChangeOrderHold, status)

	child := nodes.Get("CHILD").(*WorkNode)
	uassert.Equal(t, uint64(1), child.Parents[0].PinnedEpoch)
	uassert.Equal(t, int64(0), nodes.Get("P1").(*WorkNode).CumulativePrimary)
}

func TestCycleAndCumulativeOverloadProtection(cur realm, t *testing.T) {
	resetRealmState(coordAddr)
	testing.SetRealm(testing.NewUserRealm(coordAddr))

	RegisterNode(cross(cur), "A", "Slab A", taintmath.DisciplineStructural, "GA", structPE, steelSub, sampleDig, "", []int64{350, 1000, 200, 40})
	RegisterNode(cross(cur), "B", "Beam B", taintmath.DisciplineStructural, "GB", structPE, steelSub, sampleDig, "", []int64{350, 1000, 200, 40})
	RegisterNode(cross(cur), "C", "Beam C", taintmath.DisciplineStructural, "GC", structPE, steelSub, sampleDig, "", []int64{350, 1000, 200, 40})

	AddDependency(cross(cur), "B", "A", taintmath.DisciplineStructural, "", []int64{300, 300, 35, 15000}) // 450kN factored
	AddDependency(cross(cur), "C", "A", taintmath.DisciplineStructural, "", []int64{300, 300, 35, 15000}) // +450kN + 200 dead = 1100 > 1000!

	// Reverse edge A -> B would form a cycle and must abort.
	uassert.AbortsContains(t, cur, "cycle detected", func() {
		AddDependency(cross(cur), "A", "B", taintmath.DisciplineStructural, "", []int64{100, 300, 35, 15000})
	})

	testing.SetRealm(testing.NewUserRealm(structPE))
	ApproveRootNode(cross(cur), "A")
	uassert.Equal(t, StatusApproved, VerifyAndAdvance(cross(cur), "B", false, true))

	// C individually fits if A were empty, yet fails cumulative conservation on A.
	statusC := VerifyAndAdvance(cross(cur), "C", false, true)
	uassert.Equal(t, StatusChangeOrderHold, statusC)
	uassert.True(t, strings.Contains(nodes.Get("C").(*WorkNode).HoldReason, "CUMULATIVE_SHEAR_EXCEEDED"))
}

func TestMultiAdapterAttestationWithoutDeadlock(cur realm, t *testing.T) {
	resetRealmState(coordAddr)
	testing.SetRealm(testing.NewUserRealm(coordAddr))

	sAdapter := "gno.land/r/g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5/taintdag/adapters/structural/v0"
	mAdapter := "gno.land/r/g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5/taintdag/adapters/mep/v0"
	SetAdapterAuthorized(cross(cur), sAdapter, true)
	SetAdapterAuthorized(cross(cur), mAdapter, true)

	RegisterNode(cross(cur), "SLAB", "Slab", taintmath.DisciplineStructural, "G1", structPE, steelSub, sampleDig, "", []int64{400, 1500, 200, 40})
	RegisterNode(cross(cur), "HDR", "Chilled Water Header", taintmath.DisciplineMEP, "G2", mepPE, hvacSub, sampleDig, "", []int64{900, 40000, 500})
	RegisterNode(cross(cur), "AHU", "Air Handler #4", taintmath.DisciplineMEP, "G3", mepPE, hvacSub, sampleDigB, "", []int64{300, 25000, 150})

	AddDependency(cross(cur), "AHU", "SLAB", taintmath.DisciplineStructural, sAdapter, []int64{120, 300, 35, 15000})
	AddDependency(cross(cur), "AHU", "HDR", taintmath.DisciplineMEP, mAdapter, []int64{250, 20000, 120})

	testing.SetRealm(testing.NewUserRealm(structPE))
	ApproveRootNode(cross(cur), "SLAB")
	testing.SetRealm(testing.NewUserRealm(mepPE))
	ApproveRootNode(cross(cur), "HDR")

	// Missing attestations must hold.
	testing.SetRealm(testing.NewUserRealm(hvacSub))
	uassert.Equal(t, StatusChangeOrderHold, VerifyAndAdvance(cross(cur), "AHU", false, true))

	// Both distinct adapter realms post attestations cleanly without colliding.
	testing.SetRealm(testing.NewCodeRealm(sAdapter))
	SubmitEdgeAttestation(cross(cur), "AHU", "SLAB", 1, sampleDigB, "Bearing check stamped")
	testing.SetRealm(testing.NewCodeRealm(mAdapter))
	SubmitEdgeAttestation(cross(cur), "AHU", "HDR", 1, sampleDigB, "Hydronic head check stamped")

	testing.SetRealm(testing.NewUserRealm(hvacSub))
	uassert.Equal(t, StatusApproved, VerifyAndAdvance(cross(cur), "AHU", false, true))
}
