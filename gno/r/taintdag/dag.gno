package taintdag

import (
	"chain"
	"strconv"
	"strings"

	"gno.land/p/g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5/taintdag/taintcodec/v0"
	"gno.land/p/g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5/taintdag/taintmath/v0"
)

func validateNodeID(id string) {
	if len(id) == 0 || len(id) > 64 {
		panic("taintdag: nodeID length must be 1..64")
	}
	for i := 0; i < len(id); i++ {
		c := id[i]
		isAlphaNum := (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')
		if !isAlphaNum && c != '-' && c != '_' && c != '.' {
			panic("taintdag: nodeID contains unsupported characters")
		}
	}
}

func cloneInt64Slice(in []int64) []int64 {
	if len(in) == 0 {
		return nil
	}
	out := make([]int64, len(in))
	copy(out, in)
	return out
}

func validateSupplyVector(discipline string, params []int64) {
	switch discipline {
	case taintmath.DisciplineStructural:
		if len(params) != taintmath.StructuralParentVecLen {
			panic("taintdag: structural supply vector requires 4 ints [slabMM, maxShearKN, deadLoadKN, concreteMPa]")
		}
		if params[0] <= 0 || params[1] <= 0 || params[2] < 0 || params[3] <= 0 {
			panic("taintdag: invalid structural supply parameters")
		}
	case taintmath.DisciplineMEP:
		if len(params) != taintmath.MEPParentVecLen {
			panic("taintdag: MEP supply vector requires 3 ints [flowLPM, maxHeadPa, thermalKW]")
		}
		if params[0] <= 0 || params[1] <= 0 || params[2] <= 0 {
			panic("taintdag: invalid MEP supply parameters")
		}
	case taintmath.DisciplineElectrical:
		if len(params) != taintmath.ElectricalParentVecLen {
			panic("taintdag: electrical supply vector requires 4 ints [busAmps, faultKA, voltageV, maxDropBps]")
		}
		if params[0] <= 0 || params[1] <= 0 || params[2] <= 0 || params[3] <= 0 {
			panic("taintdag: invalid electrical supply parameters")
		}
	case taintmath.DisciplineDigestOnly:
		// Sealed off-chain vectors anchor their hash commitment via ParamDigest.
	default:
		panic("taintdag: unsupported discipline")
	}
}

func validateDemandVector(edgeDiscipline string, demand []int64) {
	switch edgeDiscipline {
	case taintmath.DisciplineStructural:
		if len(demand) != taintmath.StructuralChildVecLen {
			panic("taintdag: structural edge demand requires 4 ints [reactionKN, minSlabMM, minConcreteMPa, safetyFactorBps]")
		}
		if demand[0] < 0 || demand[1] <= 0 || demand[2] <= 0 ||
			demand[3] < taintmath.MinSafetyFactorBps || demand[3] > taintmath.MaxSafetyFactorBps {
			panic("taintdag: invalid structural edge demand parameters")
		}
	case taintmath.DisciplineMEP:
		if len(demand) != taintmath.MEPChildVecLen {
			panic("taintdag: MEP edge demand requires 3 ints [demandFlowLPM, branchHeadPa, requiredThermalKW]")
		}
		if demand[0] < 0 || demand[1] < 0 || demand[2] < 0 {
			panic("taintdag: invalid MEP edge demand parameters")
		}
	case taintmath.DisciplineElectrical:
		if len(demand) != taintmath.ElectricalChildVecLen {
			panic("taintdag: electrical edge demand requires 4 ints [demandAmps, branchFaultKA, lineVoltageV, estDropBps]")
		}
		if demand[0] < 0 || demand[1] < 0 || demand[2] <= 0 || demand[3] < 0 {
			panic("taintdag: invalid electrical edge demand parameters")
		}
	case taintmath.DisciplineDigestOnly:
		// Sealed edge checks rely on requiredAdapter attestation.
	default:
		panic("taintdag: unsupported edge discipline")
	}
}

func RegisterNode(
	cur realm,
	nodeID string,
	title string,
	discipline string,
	ifcGUID string,
	leadPE address,
	subcontractor address,
	paramDigest string,
	sealedVaultURI string,
	paramsCSV string,
) uint64 {
	requireCoordinator(cur)
	validateNodeID(nodeID)
	if nodes.Has(nodeID) {
		panic("taintdag: node already exists")
	}
	if !leadPE.IsValid() || !subcontractor.IsValid() {
		panic("taintdag: invalid PE or subcontractor address")
	}
	if len(strings.TrimSpace(title)) == 0 || len(title) > 120 {
		panic("taintdag: title must be 1..120 bytes")
	}
	if len(ifcGUID) > 64 || len(sealedVaultURI) > 256 {
		panic("taintdag: metadata string exceeds limit")
	}
	if len(paramDigest) != 64 {
		panic("taintdag: paramDigest must be 64-char sha256 hex")
	}
	if !taintmath.IsSupportedDiscipline(discipline) {
		panic("taintdag: unsupported discipline")
	}
	params, okCSV := taintcodec.ParseInt64CSV(paramsCSV)
	if !okCSV {
		panic("taintdag: malformed paramsCSV")
	}
	validateSupplyVector(discipline, params)

	node := &WorkNode{
		ID:             nodeID,
		Title:          strings.TrimSpace(title),
		Discipline:     discipline,
		IfcGUID:        ifcGUID,
		LeadPE:         leadPE,
		Subcontractor:  subcontractor,
		ParamDigest:    strings.ToLower(paramDigest),
		SealedVaultURI: sealedVaultURI,
		SpecEpoch:      1,
		LastHeight:     currentHeight(),
		Status:         StatusDraft,
		HoldReason:     "NONE",
		Params:         cloneInt64Slice(params),
	}
	nodes.Set(nodeID, node)
	childrenIndex.Set(nodeID, []string{})
	recordHistory(nodeID, node.SpecEpoch, "NODE_REGISTERED", "Initial specification epoch registered")

	chain.Emit(EventNodeRegistered,
		"node_id", nodeID,
		"discipline", discipline,
		"epoch", strconv.FormatUint(node.SpecEpoch, 10),
		"pe", leadPE.String(),
	)
	return node.SpecEpoch
}

func AddDependency(
	cur realm,
	childID string,
	parentID string,
	edgeDiscipline string,
	requiredAdapter string,
	demandCSV string,
) {
	requireCoordinator(cur)
	if childID == parentID {
		panic("taintdag: self-dependency is forbidden")
	}

	cRaw := nodes.Get(childID)
	pRaw := nodes.Get(parentID)
	if cRaw == nil || pRaw == nil {
		panic("taintdag: parent or child node not found")
	}
	child := cRaw.(*WorkNode)
	parent := pRaw.(*WorkNode)

	if len(child.Parents) >= MaxParentsPerNode {
		panic("taintdag: node exceeds MaxParentsPerNode")
	}
	for i := 0; i < len(child.Parents); i++ {
		if child.Parents[i].ParentID == parentID {
			panic("taintdag: duplicate parent dependency")
		}
	}

	if edgeDiscipline != taintmath.DisciplineDigestOnly && parent.Discipline != edgeDiscipline {
		panic("taintdag: edgeDiscipline must match parent node supply discipline unless DIGEST_ONLY")
	}
	demandParams, okCSV := taintcodec.ParseInt64CSV(demandCSV)
	if !okCSV {
		panic("taintdag: malformed demandCSV")
	}
	validateDemandVector(edgeDiscipline, demandParams)

	reqAdapter := strings.TrimSpace(requiredAdapter)
	if edgeDiscipline == taintmath.DisciplineDigestOnly && reqAdapter == "" {
		panic("taintdag: DIGEST_ONLY edge requires an authorized adapter PkgPath")
	}
	if reqAdapter != "" && !IsAdapterAuthorized(reqAdapter) {
		panic("taintdag: required adapter realm is not authorized")
	}
	if reachesAncestor(parentID, childID) {
		panic("taintdag: cycle detected in dependency graph")
	}

	var directChildren []string
	if rawKids := childrenIndex.Get(parentID); rawKids != nil {
		directChildren = rawKids.([]string)
	}
	if len(directChildren) >= MaxChildrenPerNode {
		panic("taintdag: parent exceeds MaxChildrenPerNode")
	}

	affected := collectDescendants(childID)
	for i := 0; i < len(affected); i++ {
		nodeCount, edgeCount := measureUpwardConeWithCandidate(affected[i], childID, parentID)
		if nodeCount > MaxConeNodes || edgeCount > MaxConeEdges {
			panic("taintdag: proposed edge exceeds MaxConeNodes/MaxConeEdges for descendant " + affected[i])
		}
	}

	edge := ParentEdge{
		ParentID:        parentID,
		EdgeDiscipline:  edgeDiscipline,
		PinnedEpoch:     parent.SpecEpoch,
		RequiredAdapter: reqAdapter,
		DemandParams:    cloneInt64Slice(demandParams),
	}
	child.Parents = append(child.Parents, edge)
	if child.Status == StatusApproved {
		child.Status = StatusDraft
	}
	child.LastHeight = currentHeight()
	nodes.Set(childID, child)

	directChildren = append(directChildren, childID)
	childrenIndex.Set(parentID, directChildren)

	chain.Emit(EventDependencyAdded,
		"parent_id", parentID,
		"child_id", childID,
		"edge_discipline", edgeDiscipline,
		"pinned_epoch", strconv.FormatUint(parent.SpecEpoch, 10),
	)
}

// RemoveDependency detaches an edge, releases any cumulative parent capacity held by that edge,
// clears obsolete adapter attestations, and drops child back to DRAFT for re-verification.
func RemoveDependency(cur realm, childID string, parentID string) {
	assertCurrent(cur)
	cRaw := nodes.Get(childID)
	pRaw := nodes.Get(parentID)
	if cRaw == nil || pRaw == nil {
		panic("taintdag: parent or child node not found")
	}
	child := cRaw.(*WorkNode)
	parent := pRaw.(*WorkNode)

	caller := cur.Previous().Address()
	if caller != coordinator && caller != child.LeadPE {
		panic("taintdag: only coordinator or child LeadPE can remove dependency")
	}

	edgeIdx := -1
	for i := 0; i < len(child.Parents); i++ {
		if child.Parents[i].ParentID == parentID {
			edgeIdx = i
			break
		}
	}
	if edgeIdx < 0 {
		panic("taintdag: edge does not exist")
	}

	removed := child.Parents[edgeIdx]
	parent.CumulativePrimary -= removed.AccountedPrimary
	parent.CumulativeSecondary -= removed.AccountedSecondary
	if parent.CumulativePrimary < 0 {
		parent.CumulativePrimary = 0
	}
	if parent.CumulativeSecondary < 0 {
		parent.CumulativeSecondary = 0
	}
	nodes.Set(parentID, parent)

	child.Parents = append(child.Parents[:edgeIdx], child.Parents[edgeIdx+1:]...)
	if child.Status != StatusDraft {
		child.Status = StatusDraft
		child.HoldReason = "DEPENDENCY_REMOVED"
	}
	child.LastHeight = currentHeight()
	nodes.Set(childID, child)

	if rawKids := childrenIndex.Get(parentID); rawKids != nil {
		kids := rawKids.([]string)
		filtered := make([]string, 0, len(kids))
		for i := 0; i < len(kids); i++ {
			if kids[i] != childID {
				filtered = append(filtered, kids[i])
			}
		}
		childrenIndex.Set(parentID, filtered)
	}
	attestations.Remove(attestationKey(childID, parentID))
	recordHistory(childID, child.SpecEpoch, "DEPENDENCY_REMOVED", "Detached parent "+parentID)

	chain.Emit(EventDependencyRemoved,
		"parent_id", parentID,
		"child_id", childID,
		"released_primary", strconv.FormatInt(removed.AccountedPrimary, 10),
	)
}

func reachesAncestor(startID, targetID string) bool {
	visited := make(map[string]bool)
	queue := []string{startID}
	visited[startID] = true

	for head := 0; head < len(queue); head++ {
		currID := queue[head]
		if currID == targetID {
			return true
		}
		raw := nodes.Get(currID)
		if raw == nil {
			continue
		}
		curr := raw.(*WorkNode)
		for i := 0; i < len(curr.Parents); i++ {
			pid := curr.Parents[i].ParentID
			if pid == targetID {
				return true
			}
			if !visited[pid] {
				visited[pid] = true
				queue = append(queue, pid)
			}
		}
	}
	return false
}

func collectDescendants(rootID string) []string {
	visited := make(map[string]bool)
	queue := []string{rootID}
	visited[rootID] = true

	for head := 0; head < len(queue); head++ {
		if len(queue) > MaxConeNodes*4 {
			panic("taintdag: descendant blast radius exceeds bounded validation cap")
		}
		currID := queue[head]
		raw := childrenIndex.Get(currID)
		if raw == nil {
			continue
		}
		kids := raw.([]string)
		for i := 0; i < len(kids); i++ {
			kid := kids[i]
			if !visited[kid] {
				visited[kid] = true
				queue = append(queue, kid)
			}
		}
	}
	return queue
}

func measureUpwardConeWithCandidate(startID, candChild, candParent string) (int, int) {
	visited := make(map[string]bool)
	queue := []string{startID}
	visited[startID] = true
	edgeCount := 0

	for head := 0; head < len(queue); head++ {
		currID := queue[head]
		raw := nodes.Get(currID)
		if raw == nil {
			continue
		}
		curr := raw.(*WorkNode)

		for i := 0; i < len(curr.Parents); i++ {
			edgeCount++
			pid := curr.Parents[i].ParentID
			if !visited[pid] {
				visited[pid] = true
				queue = append(queue, pid)
			}
		}

		if currID == candChild {
			edgeCount++
			if !visited[candParent] {
				visited[candParent] = true
				queue = append(queue, candParent)
			}
		}
	}
	return len(visited), edgeCount
}

func recordHistory(nodeID string, epoch uint64, kind, summary string) uint64 {
	nextHistorySeq++
	key := taintcodec.PadUint64(nextHistorySeq)
	historyLog.Set(key, &HistoryRecord{
		SeqID:    nextHistorySeq,
		NodeID:   nodeID,
		Epoch:    epoch,
		Kind:     kind,
		Summary:  summary,
		Height:   currentHeight(),
		Resolved: false,
	})
	return nextHistorySeq
}
