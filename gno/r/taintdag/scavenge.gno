package taintdag

import (
	"chain"
	"strconv"

	"gno.land/p/g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5/taintdag/taintcodec/v0"
)

// MarkHistoryResolved flags a historical event as settled and indexes it into resolvedQueue
// so subsequent scavenging runs in strict O(k) steps without scanning unresolved entries.
func MarkHistoryResolved(cur realm, seqID uint64) {
	assertCurrent(cur)
	key := taintcodec.PadUint64(seqID)
	raw := historyLog.Get(key)
	if raw == nil {
		panic("taintdag: history record not found")
	}
	rec := raw.(*HistoryRecord)
	if rec.Resolved {
		return
	}

	nRaw := nodes.Get(rec.NodeID)
	caller := cur.Previous().Address()
	authorized := caller == coordinator
	if !authorized && nRaw != nil {
		authorized = caller == nRaw.(*WorkNode).LeadPE
	}
	if !authorized {
		panic("taintdag: only coordinator or node LeadPE can resolve history record")
	}

	rec.Resolved = true
	historyLog.Set(key, rec)
	resolvedQueue.Set(key, true)

	chain.Emit(EventHistoryResolved, "seq_id", strconv.FormatUint(seqID, 10), "node_id", rec.NodeID)
}

// ScavengeResolvedHistory deletes up to maxSteps settled records past ScavengeGraceBlocks,
// reclaiming AVL storage in O(k) bounded gas while preserving an on-chain event audit trail.
func ScavengeResolvedHistory(cur realm, maxSteps int) int {
	assertCurrent(cur)
	if maxSteps <= 0 || maxSteps > MaxScavengeSteps {
		panic("taintdag: maxSteps must be in 1..32")
	}

	nowH := currentHeight()
	toDelete := make([]string, 0, maxSteps)

	resolvedQueue.Iterate("", "", func(key string, _ any) bool {
		raw := historyLog.Get(key)
		if raw == nil {
			toDelete = append(toDelete, key)
		} else {
			rec := raw.(*HistoryRecord)
			if rec.Resolved && nowH >= rec.Height+ScavengeGraceBlocks {
				toDelete = append(toDelete, key)
			}
		}
		return len(toDelete) >= maxSteps
	})

	for i := 0; i < len(toDelete); i++ {
		k := toDelete[i]
		resolvedQueue.Remove(k)
		historyLog.Remove(k)
	}

	if len(toDelete) > 0 {
		chain.Emit(EventHistoryScavenged, "deleted", strconv.Itoa(len(toDelete)))
	}
	return len(toDelete)
}
