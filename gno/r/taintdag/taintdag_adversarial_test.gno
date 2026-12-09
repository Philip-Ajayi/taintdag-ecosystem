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

	RegisterNode(cross(cur), "SLAB", "Slab", taintmath.DisciplineStructural, "G1", structPE, steelSub, sampleDig, "", "350,1200,200,40")
	RegisterNode(cross(cur), "BEAM", "Beam", taintmath.DisciplineStructural, "G2", structPE, steelSub, sampleDig, "", "350,1200,200,40")
	AddDependency(cross(cur), "BEAM", "SLAB", taintmath.DisciplineStructural, "", "200,300,35,15000")

	testing.SetRealm(testing.NewUserRealm(structPE))
	ApproveRootNode(cross(cur), "SLAB")

	testing.SetRealm(testing.NewCodeRealm("gno.land/r/evil/attacker"))
	uassert.AbortsContains(t, cur, "not authorized to verify", func() {
		VerifyAndAdvance(cross(cur), "BEAM", false, true)
	})

	stranger := testutils.TestAddress("stranger")
	testing.SetRealm(testing.NewUserRealm(stranger))
	uassert.AbortsContains(t, cur, "not authorized to verify", func() {
		VerifyAndAdvance(cross(cur), "BEAM", false, true)
	})

	testing.SetRealm(testing.NewUserRealm(steelSub))
	uassert.AbortsContains(t, cur, "only LeadPE or coordinator may acknowledge", func() {
		VerifyAndAdvance(cross(cur), "BEAM", true, true)
	})
}

func TestAtomicRollbackPreventsPartialPinnedEpochMutation(cur realm, t *testing.T) {
	resetRealmState(coordAddr)
	testing.SetRealm(testing.NewUserRealm(coordAddr))

	RegisterNode(cross(cur), "P1", "Parent 1", taintmath.DisciplineStructural, "G1", structPE, steelSub, sampleDig, "", "350,1200,200,40")
	RegisterNode(cross(cur), "P2", "Parent 2", taintmath.DisciplineStructural, "G2", structPE, steelSub, sampleDig, "", "250,1200,200,40")
	RegisterNode(cross(cur), "CHILD", "Transfer Beam", taintmath.DisciplineStructural, "G3", structPE, steelSub, sampleDig, "", "350,1200,200,40")

	AddDependency(cross(cur), "CHILD", "P1", taintmath.DisciplineStructural, "", "100,300,35,15000")
	AddDependency(cross(cur), "CHILD", "P2", taintmath.DisciplineStructural, "", "100,300,35,15000")

	testing.SetRealm(testing.NewUserRealm(structPE))
	ApproveRootNode(cross(cur), "P1")
	ApproveRootNode(cross(cur), "P2")

	PublishUpstreamAddendum(cross(cur), "P1", sampleDigB, "", "360,1200,200,40")
	ApproveRootNode(cross(cur), "P1")

	status := VerifyAndAdvance(cross(cur), "CHILD", true, true)
	uassert.Equal(t, StatusChangeOrderHold, status)

	child := nodes.Get("CHILD").(*WorkNode)
	uassert.Equal(t, uint64(1), child.Parents[0].PinnedEpoch)
	uassert.Equal(t, int64(0), nodes.Get("P1").(*WorkNode).CumulativePrimary)
}

func TestCycleCumulativeAndDigestOnlyAdapterChecks(cur realm, t *testing.T) {
	resetRealmState(coordAddr)
	testing.SetRealm(testing.NewUserRealm(coordAddr))

	RegisterNode(cross(cur), "A", "Slab A", taintmath.DisciplineStructural, "GA", structPE, steelSub, sampleDig, "", "350,1000,200,40")
	RegisterNode(cross(cur), "B", "Beam B", taintmath.DisciplineStructural, "GB", structPE, steelSub, sampleDig, "", "350,1000,200,40")
	RegisterNode(cross(cur), "C", "Beam C", taintmath.DisciplineStructural, "GC", structPE, steelSub, sampleDig, "", "350,1000,200,40")
	RegisterNode(cross(cur), "SEC", "Sealed Spec", taintmath.DisciplineDigestOnly, "GD", structPE, steelSub, sampleDig, "vault://sec.enc", "")

	AddDependency(cross(cur), "B", "A", taintmath.DisciplineStructural, "", "300,300,35,15000")
	AddDependency(cross(cur), "C", "A", taintmath.DisciplineStructural, "", "300,300,35,15000")

	uassert.AbortsContains(t, cur, "cycle detected", func() {
		AddDependency(cross(cur), "A", "B", taintmath.DisciplineStructural, "", "100,300,35,15000")
	})

	uassert.AbortsContains(t, cur, "DIGEST_ONLY edge requires an authorized adapter", func() {
		AddDependency(cross(cur), "C", "SEC", taintmath.DisciplineDigestOnly, "", "")
	})

	testing.SetRealm(testing.NewUserRealm(structPE))
	ApproveRootNode(cross(cur), "A")
	uassert.Equal(t, StatusApproved, VerifyAndAdvance(cross(cur), "B", false, true))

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

	RegisterNode(cross(cur), "SLAB", "Slab", taintmath.DisciplineStructural, "G1", structPE, steelSub, sampleDig, "", "400,1500,200,40")
	RegisterNode(cross(cur), "HDR", "Chilled Water Header", taintmath.DisciplineMEP, "G2", mepPE, hvacSub, sampleDig, "", "900,40000,500")
	RegisterNode(cross(cur), "AHU", "Air Handler #4", taintmath.DisciplineMEP, "G3", mepPE, hvacSub, sampleDigB, "", "300,25000,150")

	AddDependency(cross(cur), "AHU", "SLAB", taintmath.DisciplineStructural, sAdapter, "120,300,35,15000")
	AddDependency(cross(cur), "AHU", "HDR", taintmath.DisciplineMEP, mAdapter, "250,20000,120")

	testing.SetRealm(testing.NewUserRealm(structPE))
	ApproveRootNode(cross(cur), "SLAB")
	testing.SetRealm(testing.NewUserRealm(mepPE))
	ApproveRootNode(cross(cur), "HDR")

	testing.SetRealm(testing.NewUserRealm(hvacSub))
	uassert.Equal(t, StatusChangeOrderHold, VerifyAndAdvance(cross(cur), "AHU", false, true))

	testing.SetRealm(testing.NewCodeRealm(sAdapter))
	SubmitEdgeAttestation(cross(cur), "AHU", "SLAB", 1, sampleDigB, "Bearing check stamped")
	testing.SetRealm(testing.NewCodeRealm(mAdapter))
	SubmitEdgeAttestation(cross(cur), "AHU", "HDR", 1, sampleDigB, "Hydronic head check stamped")

	testing.SetRealm(testing.NewUserRealm(mepPE))
	ResolveChangeOrderHold(cross(cur), 1, "Adapter attestations posted for structural and MEP edges")

	testing.SetRealm(testing.NewUserRealm(hvacSub))
	uassert.Equal(t, StatusApproved, VerifyAndAdvance(cross(cur), "AHU", false, true))
}
