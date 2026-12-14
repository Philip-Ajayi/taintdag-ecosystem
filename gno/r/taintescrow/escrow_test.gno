package taintescrow

import (
	"chain"
	"chain/banker"
	"strings"
	"testing"

	"gno.land/p/g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5/taintdag/taintmath/v0"
	"gno.land/p/nt/avl/v0"
	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
	"gno.land/r/g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5/taintdag/taintdag/v0"
)

var (
	ownerAddr = testutils.TestAddress("owner")
	arbiter   = testutils.TestAddress("arbiter")
	leadPE    = testutils.TestAddress("lead-pe")
	subAddr   = testutils.TestAddress("sub-steel")
	stranger  = testutils.TestAddress("stranger")
	digestHex = strings.Repeat("d", 64)
)

func resetEscrowState() {
	escrows = avl.Tree{}
	nextEscrowID = 0
	totalLocked = 0
}

func setupDagWithNodes(cur realm) {
	if !taintdag.Coordinator().IsValid() {
		testing.SetRealm(testing.NewUserRealm(ownerAddr))
		taintdag.BootstrapCoordinator(cross(cur))
	} else if taintdag.Coordinator() != ownerAddr {
		testing.SetRealm(testing.NewUserRealm(taintdag.Coordinator()))
		taintdag.ProposeCoordinator(cross(cur), ownerAddr)
		testing.SetRealm(testing.NewUserRealm(ownerAddr))
		taintdag.AcceptCoordinator(cross(cur))
	} else {
		testing.SetRealm(testing.NewUserRealm(ownerAddr))
	}

	if taintdag.GetNodeStatus("ESC_SLAB") == "" {
		taintdag.RegisterNode(cross(cur), "ESC_SLAB", "Foundation Slab", taintmath.DisciplineStructural, "G-SLAB", leadPE, subAddr, digestHex, "", "350,1200,200,40")
		taintdag.RegisterNode(cross(cur), "ESC_BEAM", "Transfer Girder", taintmath.DisciplineStructural, "G-BEAM", leadPE, subAddr, digestHex, "", "350,1200,200,40")
		taintdag.AddDependency(cross(cur), "ESC_BEAM", "ESC_SLAB", taintmath.DisciplineStructural, "", "250,300,35,15000")
	}
}

func TestEscrowBlockedUntilApprovedAndArbitratedOnHold(cur realm, t *testing.T) {
	escrowRealmAddr := cur.Address()
	resetEscrowState()
	setupDagWithNodes(cur)

	testing.IssueCoins(escrowRealmAddr, chain.Coins{chain.NewCoin(DenomUgnot, 5000000)})
	testing.SetRealm(testing.NewUserRealm(ownerAddr))
	testing.SetOriginSend(chain.Coins{chain.NewCoin(DenomUgnot, 5000000)})
	eid := CreateDrawEscrow(cross(cur), "ESC_BEAM", arbiter, 500)
	testing.SetOriginSend(nil)
	uassert.Equal(t, uint64(1), eid)
	uassert.Equal(t, int64(5000000), totalLocked)

	testing.SetRealm(testing.NewUserRealm(subAddr))
	uassert.AbortsContains(t, cur, "must be APPROVED", func() {
		ReleaseApprovedDraw(cross(cur), eid)
	})

	testing.SetRealm(testing.NewUserRealm(leadPE))
	taintdag.ApproveRootNode(cross(cur), "ESC_SLAB")
	testing.SetRealm(testing.NewUserRealm(subAddr))
	taintdag.VerifyAndAdvance(cross(cur), "ESC_BEAM", false, true)

	ReleaseApprovedDraw(cross(cur), eid)
	uassert.Equal(t, int64(0), totalLocked)

	ro := banker.NewReadonlyBanker()
	uassert.Equal(t, int64(5000000), ro.GetCoin(subAddr, DenomUgnot))

	testing.SetRealm(testing.NewUserRealm(leadPE))
	taintdag.PublishUpstreamAddendum(cross(cur), "ESC_SLAB", strings.Repeat("e", 64), "", "250,1200,200,40")
	taintdag.ApproveRootNode(cross(cur), "ESC_SLAB")

	testing.IssueCoins(escrowRealmAddr, chain.Coins{chain.NewCoin(DenomUgnot, 1000000)})
	testing.SetRealm(testing.NewUserRealm(ownerAddr))
	testing.SetOriginSend(chain.Coins{chain.NewCoin(DenomUgnot, 1000000)})
	eid2 := CreateDrawEscrow(cross(cur), "ESC_BEAM", arbiter, 500)
	testing.SetOriginSend(nil)

	testing.SetRealm(testing.NewUserRealm(subAddr))
	uassert.Equal(t, taintdag.StatusChangeOrderHold, taintdag.VerifyAndAdvance(cross(cur), "ESC_BEAM", false, true))

	testing.SetRealm(testing.NewUserRealm(stranger))
	uassert.AbortsContains(t, cur, "authorized project party", func() {
		FlagHoldDispute(cross(cur), eid2, "Spam")
	})

	testing.SetRealm(testing.NewUserRealm(ownerAddr))
	FlagHoldDispute(cross(cur), eid2, "Slab revision shrank below girder minimum")

	testing.SetRealm(testing.NewUserRealm(arbiter))
	ResolveDispute(cross(cur), eid2, 6000, "60% fabrication incurred before addendum")
	uassert.Equal(t, int64(0), totalLocked)

	uassert.Equal(t, int64(5600000), ro.GetCoin(subAddr, DenomUgnot))
	uassert.Equal(t, int64(400000), ro.GetCoin(ownerAddr, DenomUgnot))
}
