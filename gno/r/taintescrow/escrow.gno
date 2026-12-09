package taintescrow

import (
	"chain"
	"chain/banker"
	"chain/runtime"
	"chain/runtime/unsafe"
	"strconv"
	"strings"

	"gno.land/p/g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5/taintdag/taintcodec/v0"
	"gno.land/p/nt/avl/v0"
	"gno.land/r/g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5/taintdag/taintdag/v0"
)

const (
	DenomUgnot = "ugnot"

	EscrowFunded   = "FUNDED"
	EscrowDisputed = "DISPUTED"
	EscrowReleased = "RELEASED"
	EscrowRefunded = "REFUNDED"
)

// DrawEscrow binds a funded ugnot milestone draw to a specific taintdag WorkNode.
// Funds cannot release while the bound node is DRAFT or CHANGE_ORDER_HOLD unless settled via arbitration.
type DrawEscrow struct {
	EscrowID      uint64
	NodeID        string
	Depositor     address
	Recipient     address
	Arbiter       address
	AmountUgnot   int64
	DeadlineH     int64
	Status        string
	DisputeNote   string
	SettledReason string
}

var (
	escrows      avl.Tree // padUint64(escrowID) -> *DrawEscrow
	nextEscrowID uint64
	totalLocked  int64
)

// CreateDrawEscrow locks exact attached ugnot funds against a registered taintdag WorkNode.
func CreateDrawEscrow(
	cur realm,
	nodeID string,
	arbiter address,
	durationBlocks int64,
) uint64 {
	if !cur.IsCurrent() {
		panic("taintescrow: invalid realm frame")
	}
	// EOA check paired with unsafe.OriginSend guarantees coins arrived at this realm's address.
	if !cur.Previous().IsUserCall() {
		panic("taintescrow: CreateDrawEscrow requires direct EOA call")
	}
	sent := unsafe.OriginSend()
	if len(sent) != 1 || sent[0].Denom != DenomUgnot || sent[0].Amount <= 0 {
		panic("taintescrow: attach single positive ugnot coin")
	}
	amount := sent[0].Amount

	if durationBlocks <= 0 || durationBlocks > 2000000 {
		panic("taintescrow: invalid durationBlocks")
	}
	if !arbiter.IsValid() {
		panic("taintescrow: invalid arbiter address")
	}

	status, leadPE, sub, _, ok := taintdag.GetNodeParties(nodeID)
	if !ok || status == "" {
		panic("taintescrow: nodeID does not exist in taintdag")
	}
	depositor := cur.Previous().Address()
	if depositor == sub {
		panic("taintescrow: recipient subcontractor cannot fund own draw")
	}
	if arbiter == depositor || arbiter == sub {
		panic("taintescrow: arbiter must be independent of depositor and subcontractor")
	}
	_ = leadPE

	nextEscrowID++
	key := taintcodec.PadUint64(nextEscrowID)
	esc := &DrawEscrow{
		EscrowID:    nextEscrowID,
		NodeID:      nodeID,
		Depositor:   depositor,
		Recipient:   sub,
		Arbiter:     arbiter,
		AmountUgnot: amount,
		DeadlineH:   runtime.ChainHeight() + durationBlocks,
		Status:      EscrowFunded,
	}
	escrows.Set(key, esc)
	totalLocked += amount

	chain.Emit("DrawEscrowCreated",
		"escrow_id", strconv.FormatUint(nextEscrowID, 10),
		"node_id", nodeID,
		"ugnot", strconv.FormatInt(amount, 10),
		"recipient", sub.String(),
	)
	return nextEscrowID
}

// ReleaseApprovedDraw pays the subcontractor if and only if the bound taintdag node is APPROVED.
func ReleaseApprovedDraw(cur realm, escrowID uint64) {
	if !cur.IsCurrent() {
		panic("taintescrow: invalid realm frame")
	}
	key := taintcodec.PadUint64(escrowID)
	raw := escrows.Get(key)
	if raw == nil {
		panic("taintescrow: escrow not found")
	}
	esc := raw.(*DrawEscrow)
	if esc.Status != EscrowFunded {
		panic("taintescrow: escrow is not releasable in status " + esc.Status)
	}

	caller := cur.Previous().Address()
	if caller != esc.Depositor && caller != esc.Recipient {
		panic("taintescrow: caller is neither depositor nor recipient")
	}

	nodeStatus := taintdag.GetNodeStatus(esc.NodeID)
	if nodeStatus != taintdag.StatusApproved {
		panic("taintescrow: bound work package status is " + nodeStatus + ", must be APPROVED")
	}

	// Checks-Effects-Interactions ordering prior to banker transfer.
	amount := esc.AmountUgnot
	esc.Status = EscrowReleased
	esc.SettledReason = "WORK_PACKAGE_APPROVED"
	totalLocked -= amount
	escrows.Set(key, esc)

	b := banker.NewBanker(banker.BankerTypeRealmSend, cur)
	b.SendCoins(cur.Address(), esc.Recipient, chain.Coins{chain.NewCoin(DenomUgnot, amount)})

	chain.Emit("DrawEscrowReleased",
		"escrow_id", strconv.FormatUint(escrowID, 10),
		"recipient", esc.Recipient.String(),
		"ugnot", strconv.FormatInt(amount, 10),
	)
}

// FlagHoldDispute freezes an escrow when its node enters CHANGE_ORDER_HOLD or when a party escalates.
func FlagHoldDispute(cur realm, escrowID uint64, reason string) {
	if !cur.IsCurrent() {
		panic("taintescrow: invalid realm frame")
	}
	key := taintcodec.PadUint64(escrowID)
	raw := escrows.Get(key)
	if raw == nil {
		panic("taintescrow: escrow not found")
	}
	esc := raw.(*DrawEscrow)
	if esc.Status != EscrowFunded {
		panic("taintescrow: only funded escrows can enter dispute")
	}

	caller := cur.Previous().Address()
	_, leadPE, _, _, okNode := taintdag.GetNodeParties(esc.NodeID)
	nodeStatus := taintdag.GetNodeStatus(esc.NodeID)
	isParty := caller == esc.Depositor || caller == esc.Recipient || caller == esc.Arbiter || (okNode && caller == leadPE)
	if !isParty {
		panic("taintescrow: caller is not an authorized project party for dispute")
	}
	if caller != esc.Depositor && nodeStatus != taintdag.StatusChangeOrderHold {
		panic("taintescrow: non-depositor may escalate only when node is in CHANGE_ORDER_HOLD")
	}
	if len(strings.TrimSpace(reason)) == 0 || len(reason) > 200 {
		panic("taintescrow: reason must be 1..200 bytes")
	}

	esc.Status = EscrowDisputed
	esc.DisputeNote = strings.TrimSpace(reason)
	escrows.Set(key, esc)

	chain.Emit("DrawEscrowDisputed",
		"escrow_id", strconv.FormatUint(escrowID, 10),
		"node_id", esc.NodeID,
		"node_status", nodeStatus,
	)
}

// ResolveDispute lets the designated independent arbiter split locked funds (0..10000 bps to recipient).
func ResolveDispute(cur realm, escrowID uint64, recipientShareBps int64, settlementNote string) {
	if !cur.IsCurrent() {
		panic("taintescrow: invalid realm frame")
	}
	key := taintcodec.PadUint64(escrowID)
	raw := escrows.Get(key)
	if raw == nil {
		panic("taintescrow: escrow not found")
	}
	esc := raw.(*DrawEscrow)
	if esc.Status != EscrowDisputed && esc.Status != EscrowFunded {
		panic("taintescrow: escrow already settled")
	}
	if cur.Previous().Address() != esc.Arbiter {
		panic("taintescrow: only designated arbiter can resolve dispute")
	}
	if recipientShareBps < 0 || recipientShareBps > 10000 {
		panic("taintescrow: recipientShareBps must be 0..10000")
	}
	if len(strings.TrimSpace(settlementNote)) == 0 || len(settlementNote) > 200 {
		panic("taintescrow: settlementNote must be 1..200 bytes")
	}

	amount := esc.AmountUgnot
	recipientAmt := (amount * recipientShareBps) / 10000
	depositorAmt := amount - recipientAmt

	esc.Status = EscrowReleased
	if recipientAmt == 0 {
		esc.Status = EscrowRefunded
	}
	esc.SettledReason = strings.TrimSpace(settlementNote)
	totalLocked -= amount
	escrows.Set(key, esc)

	b := banker.NewBanker(banker.BankerTypeRealmSend, cur)
	if recipientAmt > 0 {
		b.SendCoins(cur.Address(), esc.Recipient, chain.Coins{chain.NewCoin(DenomUgnot, recipientAmt)})
	}
	if depositorAmt > 0 {
		b.SendCoins(cur.Address(), esc.Depositor, chain.Coins{chain.NewCoin(DenomUgnot, depositorAmt)})
	}

	chain.Emit("DrawEscrowArbitrated",
		"escrow_id", strconv.FormatUint(escrowID, 10),
		"recipient_ugnot", strconv.FormatInt(recipientAmt, 10),
		"depositor_ugnot", strconv.FormatInt(depositorAmt, 10),
	)
}

// ReclaimExpiredDraw refunds the depositor after DeadlineH if the work package remains unapproved.
func ReclaimExpiredDraw(cur realm, escrowID uint64) {
	if !cur.IsCurrent() {
		panic("taintescrow: invalid realm frame")
	}
	key := taintcodec.PadUint64(escrowID)
	raw := escrows.Get(key)
	if raw == nil {
		panic("taintescrow: escrow not found")
	}
	esc := raw.(*DrawEscrow)
	if esc.Status != EscrowFunded {
		panic("taintescrow: disputed or settled escrow cannot be reclaimed via expiry")
	}
	if cur.Previous().Address() != esc.Depositor {
		panic("taintescrow: only depositor may reclaim expired draw")
	}
	if runtime.ChainHeight() < esc.DeadlineH {
		panic("taintescrow: escrow deadline not yet reached")
	}
	if taintdag.GetNodeStatus(esc.NodeID) == taintdag.StatusApproved {
		panic("taintescrow: cannot reclaim draw for APPROVED package")
	}

	amount := esc.AmountUgnot
	esc.Status = EscrowRefunded
	esc.SettledReason = "EXPIRED_UNAPPROVED"
	totalLocked -= amount
	escrows.Set(key, esc)

	b := banker.NewBanker(banker.BankerTypeRealmSend, cur)
	b.SendCoins(cur.Address(), esc.Depositor, chain.Coins{chain.NewCoin(DenomUgnot, amount)})
}

// TotalLockedUgnot returns total active escrowed ugnot tracked by the state machine.
func TotalLockedUgnot() int64 {
	return totalLocked
}
