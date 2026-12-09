package taintdag

import (
	"chain"
	"strconv"
	"strings"

	"gno.land/p/g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5/taintdag/taintcodec/v0"
	"gno.land/p/g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5/taintdag/taintmath/v0"
)

type stagedEdgeCommit struct {
	EdgeIndex      int
	NewPinnedEpoch uint64
	NewPrimary     int64
	NewSecondary   int64
	DeltaPrimary   int64
	DeltaSecondary int64
	Parent         *WorkNode
}

// ApproveRootNode explicitly certifies a root work package (0 parents) by its assigned LeadPE or Coordinator.
// Root packages must be APPROVED before downstream assemblies can clear upward verification.
func ApproveRootNode(cur realm, nodeID string) string {
	assertCurrent(cur)
	raw := nodes.Get(nodeID)
	if raw == nil {
		panic("taintdag: unknown node")
	}
	node := raw.(*WorkNode)
	caller := cur.Previous().Address()
	if caller != node.LeadPE && caller != coordinator {
		panic("taintdag: only assigned LeadPE or coordinator can approve root node")
	}
	if len(node.Parents) != 0 {
		panic("taintdag: non-root node must pass VerifyAndAdvance")
	}

	node.Status = StatusApproved
	node.HoldReason = "NONE"
	node.ActiveDossierID = 0
	node.LastHeight = currentHeight()
	nodes.Set(nodeID, node)

	chain.Emit(EventRootApproved,
		"node_id", nodeID,
		"epoch", strconv.FormatUint(node.SpecEpoch, 10),
	)
	return node.Status
}

// PublishUpstreamAddendum updates an engineered package in O(1) gas by incrementing SpecEpoch
// instead of performing an O(V+E) cascade across downstream subscribers.
func PublishUpstreamAddendum(
	cur realm,
	nodeID string,
	newParamDigest string,
	newVaultURI string,
	newParams []int64,
) uint64 {
	assertCurrent(cur)
	raw := nodes.Get(nodeID)
	if raw == nil {
		panic("taintdag: unknown node")
	}
	node := raw.(*WorkNode)
	if cur.Previous().Address() != node.LeadPE {
		panic("taintdag: caller is not assigned LeadPE")
	}
	if len(newParamDigest) != 64 {
		panic("taintdag: paramDigest must be 64-char sha256 hex")
	}
	if len(newVaultURI) > 256 {
		panic("taintdag: vault URI exceeds 256 bytes")
	}
	validateSupplyVector(node.Discipline, newParams)

	node.ParamDigest = strings.ToLower(newParamDigest)
	node.SealedVaultURI = newVaultURI
	node.Params = cloneInt64Slice(newParams)
	node.SpecEpoch++
	node.LastHeight = currentHeight()
	if node.Status == StatusApproved {
		node.Status = StatusDraft
	}
	nodes.Set(nodeID, node)

	recordHistory(nodeID, node.SpecEpoch, "UPSTREAM_ADDENDUM", "Parameter addendum bumped SpecEpoch")
	chain.Emit(EventUpstreamAddendum,
		"node_id", nodeID,
		"new_epoch", strconv.FormatUint(node.SpecEpoch, 10),
		"digest", node.ParamDigest,
	)
	return node.SpecEpoch
}

// UpdateEdgeDemand lets a node's LeadPE revise a direct parent's edge demand vector and bumps SpecEpoch.
func UpdateEdgeDemand(cur realm, nodeID, parentID string, newDemand []int64, newDigest string) uint64 {
	assertCurrent(cur)
	raw := nodes.Get(nodeID)
	if raw == nil {
		panic("taintdag: unknown node")
	}
	node := raw.(*WorkNode)
	if cur.Previous().Address() != node.LeadPE {
		panic("taintdag: caller is not assigned LeadPE")
	}
	if len(newDigest) != 64 {
		panic("taintdag: paramDigest must be 64-char sha256 hex")
	}

	foundIdx := -1
	for i := 0; i < len(node.Parents); i++ {
		if node.Parents[i].ParentID == parentID {
			foundIdx = i
			break
		}
	}
	if foundIdx < 0 {
		panic("taintdag: edge not found on node")
	}

	validateDemandVector(node.Parents[foundIdx].EdgeDiscipline, newDemand)
	node.Parents[foundIdx].DemandParams = cloneInt64Slice(newDemand)
	node.ParamDigest = strings.ToLower(newDigest)
	node.SpecEpoch++
	node.LastHeight = currentHeight()
	if node.Status == StatusApproved {
		node.Status = StatusDraft
	}
	nodes.Set(nodeID, node)

	recordHistory(nodeID, node.SpecEpoch, "EDGE_DEMAND_REVISED", "Updated demand parameters against "+parentID)
	return node.SpecEpoch
}

// SubmitEdgeAttestation records an authoritative interrealm certification from a registered adapter realm.
// Decoupling adapter attestation from VerifyAndAdvance allows a single node to require distinct adapters
// across Structural, MEP, and Electrical parents without hitting a single-caller PkgPath deadlock.
func SubmitEdgeAttestation(
	cur realm,
	nodeID string,
	parentID string,
	parentEpoch uint64,
	childDigest string,
	notes string,
) {
	assertCurrent(cur)
	callerPkg := cur.Previous().PkgPath()
	if callerPkg == "" || !IsAdapterAuthorized(callerPkg) {
		panic("taintdag: caller is not an authorized adapter realm")
	}

	cRaw := nodes.Get(nodeID)
	pRaw := nodes.Get(parentID)
	if cRaw == nil || pRaw == nil {
		panic("taintdag: unknown parent or child node")
	}
	child := cRaw.(*WorkNode)
	parent := pRaw.(*WorkNode)

	if parent.SpecEpoch != parentEpoch {
		panic("taintdag: attestation parentEpoch does not match live parent SpecEpoch")
	}
	if strings.ToLower(childDigest) != child.ParamDigest {
		panic("taintdag: attestation childDigest mismatch")
	}

	edgeFound := false
	for i := 0; i < len(child.Parents); i++ {
		if child.Parents[i].ParentID == parentID && child.Parents[i].RequiredAdapter == callerPkg {
			edgeFound = true
			break
		}
	}
	if !edgeFound {
		panic("taintdag: edge does not require caller adapter realm")
	}

	attKey := attestationKey(nodeID, parentID)
	attestations.Set(attKey, &EdgeAttestation{
		NodeID:      nodeID,
		ParentID:    parentID,
		AdapterPkg:  callerPkg,
		ParentEpoch: parentEpoch,
		ChildDigest: child.ParamDigest,
		CertifiedAt: currentHeight(),
		Notes:       notes,
	})

	chain.Emit(EventEdgeAttested,
		"node_id", nodeID,
		"parent_id", parentID,
		"adapter", callerPkg,
		"epoch", strconv.FormatUint(parentEpoch, 10),
	)
}

// VerifyAndAdvance performs bounded upward BFS across the entire ancestor cone with strict authorization,
// idempotent cumulative load conservation, adapter-attestation checking, and atomic commit semantics.
// No edge PinnedEpoch or parent CumulativePrimary/Secondary value is mutated if any check fails.
func VerifyAndAdvance(cur realm, nodeID string, ackNewEpochs bool, forceHoldOnFail bool) string {
	assertCurrent(cur)
	raw := nodes.Get(nodeID)
	if raw == nil {
		panic("taintdag: unknown node")
	}
	target := raw.(*WorkNode)

	if !isAuthorizedVerifier(cur, target) {
		panic("taintdag: caller is not authorized to verify this work package")
	}

	if len(target.Parents) == 0 {
		panic("taintdag: root node must use ApproveRootNode")
	}

	// Only LeadPE or Coordinator may acknowledge shifted upstream specification epochs.
	callerAddr := cur.Previous().Address()
	if ackNewEpochs && callerAddr != target.LeadPE && callerAddr != coordinator {
		panic("taintdag: only LeadPE or coordinator may acknowledge new upstream epochs")
	}

	// Stage parent cumulative adjustments by parent ID in case a diamond DAG path visits the same
	// parent across multiple edges in the cone; never mutate realm objects during read validation.
	parentUsedPrimary := make(map[string]int64)
	parentUsedSecondary := make(map[string]int64)
	stagedCommits := make([]stagedEdgeCommit, 0, len(target.Parents))

	visited := make(map[string]bool)
	queue := make([]string, 0, 16)
	queue = append(queue, nodeID)
	visited[nodeID] = true
	edgeCount := 0

	for head := 0; head < len(queue); head++ {
		if len(visited) > MaxConeNodes {
			panic("taintdag: verification cone exceeds MaxConeNodes")
		}
		currID := queue[head]
		currRaw := nodes.Get(currID)
		if currRaw == nil {
			panic("taintdag: missing node in cone")
		}
		currNode := currRaw.(*WorkNode)

		for i := 0; i < len(currNode.Parents); i++ {
			edgeCount++
			if edgeCount > MaxConeEdges {
				panic("taintdag: verification cone exceeds MaxConeEdges")
			}

			edge := currNode.Parents[i]
			pRaw := nodes.Get(edge.ParentID)
			if pRaw == nil {
				panic("taintdag: dangling parent edge")
			}
			parent := pRaw.(*WorkNode)

			// 1. Every upstream parent (including roots) must hold APPROVED status before descendants advance.
			if parent.Status != StatusApproved {
				return failOrOpenHold(
					target,
					parent.ID,
					"UNAPPROVED_ANCESTOR:"+parent.ID+"@status="+parent.Status,
					taintmath.BpsScale,
					0,
					forceHoldOnFail,
				)
			}

			// 2. Check transitive SpecEpoch freshness.
			resolvedEpoch := edge.PinnedEpoch
			if parent.SpecEpoch != edge.PinnedEpoch {
				if currID == nodeID && ackNewEpochs {
					resolvedEpoch = parent.SpecEpoch
				} else {
					return failOrOpenHold(
						target,
						parent.ID,
						"STALE_ANCESTOR:"+parent.ID+"@epoch="+strconv.FormatUint(parent.SpecEpoch, 10),
						taintmath.BpsScale,
						0,
						forceHoldOnFail,
					)
				}
			}

			// 3. Check external adapter realm attestation when pinned to this edge.
			if edge.RequiredAdapter != "" {
				attRaw := attestations.Get(attestationKey(currID, parent.ID))
				if attRaw == nil {
					return failOrOpenHold(
						target,
						parent.ID,
						"MISSING_ADAPTER_ATTESTATION:"+edge.RequiredAdapter,
						taintmath.BpsScale,
						0,
						forceHoldOnFail,
					)
				}
				att := attRaw.(*EdgeAttestation)
				if att.AdapterPkg != edge.RequiredAdapter ||
					att.ParentEpoch != resolvedEpoch ||
					att.ChildDigest != currNode.ParamDigest {
					return failOrOpenHold(
						target,
						parent.ID,
						"STALE_OR_MISMATCHED_ATTESTATION:"+edge.RequiredAdapter,
						taintmath.BpsScale,
						0,
						forceHoldOnFail,
					)
				}
			}

			// 4. Compute idempotent prior consumption on parent excluding this edge's previous allocation.
			if _, exists := parentUsedPrimary[parent.ID]; !exists {
				parentUsedPrimary[parent.ID] = parent.CumulativePrimary
				parentUsedSecondary[parent.ID] = parent.CumulativeSecondary
			}
			priorPrim := parentUsedPrimary[parent.ID] - edge.AccountedPrimary
			priorSec := parentUsedSecondary[parent.ID] - edge.AccountedSecondary
			if priorPrim < 0 {
				priorPrim = 0
			}
			if priorSec < 0 {
				priorSec = 0
			}

			// 5. Evaluate deterministic fixed-point engineering constraint.
			res := taintmath.EvaluateEdge(edge.EdgeDiscipline, parent.Params, edge.DemandParams, priorPrim, priorSec)
			if !res.Pass {
				return failOrOpenHold(
					target,
					parent.ID,
					"PHYSICAL_VIOLATION:"+currID+"->"+parent.ID+":"+res.Code,
					res.UtilBps,
					res.Margin,
					forceHoldOnFail,
				)
			}

			// 6. Stage cumulative delta for direct target edges so retries remain idempotent.
			if currID == nodeID {
				newPrim, newSec, okContrib := taintmath.PrimaryContribution(edge.EdgeDiscipline, edge.DemandParams)
				if !okContrib {
					panic("taintdag: invalid edge contribution vector")
				}
				deltaP := newPrim - edge.AccountedPrimary
				deltaS := newSec - edge.AccountedSecondary
				parentUsedPrimary[parent.ID] = priorPrim + newPrim
				parentUsedSecondary[parent.ID] = priorSec + newSec

				stagedCommits = append(stagedCommits, stagedEdgeCommit{
					EdgeIndex:      i,
					NewPinnedEpoch: resolvedEpoch,
					NewPrimary:     newPrim,
					NewSecondary:   newSec,
					DeltaPrimary:   deltaP,
					DeltaSecondary: deltaS,
					Parent:         parent,
				})
			}

			if !visited[parent.ID] {
				visited[parent.ID] = true
				queue = append(queue, parent.ID)
			}
		}
	}

	// All cone checks passed; commit staged edge pinning and parent cumulative load allocations atomically.
	for i := 0; i < len(stagedCommits); i++ {
		st := stagedCommits[i]
		target.Parents[st.EdgeIndex].PinnedEpoch = st.NewPinnedEpoch
		target.Parents[st.EdgeIndex].AccountedPrimary = st.NewPrimary
		target.Parents[st.EdgeIndex].AccountedSecondary = st.NewSecondary
		st.Parent.CumulativePrimary += st.DeltaPrimary
		st.Parent.CumulativeSecondary += st.DeltaSecondary
		nodes.Set(st.Parent.ID, st.Parent)
	}

	target.Status = StatusApproved
	target.HoldReason = "NONE"
	target.ActiveDossierID = 0
	target.LastHeight = currentHeight()
	nodes.Set(nodeID, target)

	recordHistory(nodeID, target.SpecEpoch, "NODE_APPROVED", "Verified upward cone cleanly")
	chain.Emit(EventNodeApproved,
		"node_id", nodeID,
		"epoch", strconv.FormatUint(target.SpecEpoch, 10),
		"cone_nodes", strconv.Itoa(len(visited)),
	)
	return target.Status
}

// ResolveChangeOrderHold clears an open hold dossier after off-chain/arbitration resolution and resets node to DRAFT.
func ResolveChangeOrderHold(cur realm, dossierID uint64, resolutionNote string) {
	assertCurrent(cur)
	key := taintcodec.PadUint64(dossierID)
	raw := dossiers.Get(key)
	if raw == nil {
		panic("taintdag: dossier not found")
	}
	dossier := raw.(*HoldDossier)
	if dossier.Resolved {
		panic("taintdag: dossier already resolved")
	}

	nRaw := nodes.Get(dossier.NodeID)
	if nRaw == nil {
		panic("taintdag: target node missing")
	}
	node := nRaw.(*WorkNode)
	caller := cur.Previous().Address()
	if caller != coordinator && caller != node.LeadPE {
		panic("taintdag: only coordinator or node LeadPE can resolve hold dossier")
	}
	if len(strings.TrimSpace(resolutionNote)) == 0 || len(resolutionNote) > 256 {
		panic("taintdag: resolutionNote must be 1..256 bytes")
	}

	dossier.Resolved = true
	dossier.ResolutionNote = strings.TrimSpace(resolutionNote)
	dossiers.Set(key, dossier)

	if node.Status == StatusChangeOrderHold && node.ActiveDossierID == dossierID {
		node.Status = StatusDraft
		node.HoldReason = "RESOLVED_PENDING_REVERIFY"
		node.LastHeight = currentHeight()
		nodes.Set(node.ID, node)
	}

	recordHistory(node.ID, node.SpecEpoch, "HOLD_RESOLVED", "Dossier #"+strconv.FormatUint(dossierID, 10)+" settled")
}

func isAuthorizedVerifier(cur realm, target *WorkNode) bool {
	if cur.Previous().IsUserCall() {
		addr := cur.Previous().Address()
		return addr == target.Subcontractor || addr == target.LeadPE || addr == coordinator
	}
	callerPkg := cur.Previous().PkgPath()
	if callerPkg == "" || !IsAdapterAuthorized(callerPkg) {
		return false
	}
	for i := 0; i < len(target.Parents); i++ {
		if target.Parents[i].RequiredAdapter == callerPkg {
			return true
		}
	}
	return false
}

func failOrOpenHold(
	target *WorkNode,
	blockerParentID string,
	reasonCode string,
	utilBps int64,
	margin int64,
	forceHoldOnFail bool,
) string {
	if !forceHoldOnFail {
		panic("taintdag: verification failed: " + reasonCode)
	}

	nextDossierID++
	dKey := taintcodec.PadUint64(nextDossierID)
	dossier := &HoldDossier{
		DossierID:       nextDossierID,
		NodeID:          target.ID,
		BlockerParentID: blockerParentID,
		ReasonCode:      reasonCode,
		UtilBps:         utilBps,
		Margin:          margin,
		Height:          currentHeight(),
		Resolved:        false,
	}
	dossiers.Set(dKey, dossier)

	target.Status = StatusChangeOrderHold
	target.HoldReason = reasonCode
	target.ActiveDossierID = nextDossierID
	target.LastHeight = currentHeight()
	nodes.Set(target.ID, target)

	recordHistory(target.ID, target.SpecEpoch, "CHANGE_ORDER_HOLD", reasonCode)
	chain.Emit(EventHoldOpened,
		"node_id", target.ID,
		"blocker_parent", blockerParentID,
		"dossier_id", strconv.FormatUint(nextDossierID, 10),
		"reason", reasonCode,
		"util_bps", strconv.FormatInt(utilBps, 10),
	)
	return target.Status
}

func attestationKey(nodeID, parentID string) string {
	return nodeID + "\x00" + parentID
}

// GetNodeStatus exposes read-only package status for cross-realm settlement gates (e.g. r/taintescrow).
func GetNodeStatus(nodeID string) string {
	raw := nodes.Get(nodeID)
	if raw == nil {
		return ""
	}
	return raw.(*WorkNode).Status
}

// GetNodeParties exposes read-only node roles and status without returning mutable realm pointers.
func GetNodeParties(nodeID string) (status string, leadPE address, subcontractor address, activeDossier uint64, ok bool) {
	raw := nodes.Get(nodeID)
	if raw == nil {
		return "", "", "", 0, false
	}
	n := raw.(*WorkNode)
	return n.Status, n.LeadPE, n.Subcontractor, n.ActiveDossierID, true
}
