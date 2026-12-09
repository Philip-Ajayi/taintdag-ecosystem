package taintdag

import (
	"gno.land/p/nt/avl/v0"
)

const (
	MaxConeNodes        = 128
	MaxConeEdges        = 256
	MaxParentsPerNode   = 16
	MaxChildrenPerNode  = 256
	ScavengeGraceBlocks = int64(10)
	MaxScavengeSteps    = 32

	StatusDraft           = "DRAFT"
	StatusApproved        = "APPROVED"
	StatusChangeOrderHold = "CHANGE_ORDER_HOLD"

	EventCoordinatorTransferred = "CoordinatorTransferred"
	EventAdapterUpdated         = "AdapterRegistryUpdated"
	EventNodeRegistered         = "WorkNodeRegistered"
	EventDependencyAdded        = "DependencyAdded"
	EventUpstreamAddendum       = "UpstreamAddendumPublished"
	EventRootApproved           = "RootNodeApproved"
	EventEdgeAttested           = "EdgeAttested"
	EventNodeApproved           = "WorkNodeApproved"
	EventHoldOpened             = "ChangeOrderHoldOpened"
	EventHistoryResolved        = "HistoryResolved"
	EventHistoryScavenged       = "HistoryScavenged"
)

// ParentEdge encodes an upstream dependency together with edge-specific demand constraints.
// Storing DemandParams on the edge allows a single downstream node (e.g. an HVAC chiller) to bear
// structurally on a slab while drawing electrical load from a switchgear without vector conflicts.
type ParentEdge struct {
	ParentID           string
	EdgeDiscipline     string
	PinnedEpoch        uint64
	RequiredAdapter    string // Optional /r/ adapter PkgPath whose attestation is required per epoch.
	DemandParams       []int64
	AccountedPrimary   int64
	AccountedSecondary int64
}

// WorkNode stores an engineered work package, its output supply parameters, and its upstream edges.
type WorkNode struct {
	ID                  string
	Title               string
	Discipline          string
	IfcGUID             string
	LeadPE              address
	Subcontractor       address
	ParamDigest         string
	SealedVaultURI      string
	SpecEpoch           uint64
	LastHeight          int64
	Status              string
	HoldReason          string
	ActiveDossierID     uint64
	Params              []int64
	CumulativePrimary   int64
	CumulativeSecondary int64
	Parents             []ParentEdge
}

// EdgeAttestation records a fresh interrealm certification posted by a registered adapter realm.
type EdgeAttestation struct {
	NodeID        string
	ParentID      string
	AdapterPkg    string
	ParentEpoch   uint64
	ChildDigest   string
	CertifiedAt   int64
	Notes         string
}

// HoldDossier captures quantified variance data when VerifyAndAdvance isolates a spec conflict.
type HoldDossier struct {
	DossierID       uint64
	NodeID          string
	BlockerParentID string
	ReasonCode      string
	UtilBps         int64
	Margin          int64
	Height          int64
	Resolved        bool
	ResolutionNote  string
}

// HistoryRecord logs immutable revision and hold milestones for off-chain indexing and bounded pruning.
type HistoryRecord struct {
	SeqID    uint64
	NodeID   string
	Epoch    uint64
	Kind     string
	Summary  string
	Height   int64
	Resolved bool
}

var (
	coordinator        address
	pendingCoordinator address
	authorizedAdapters avl.Tree // adapterPkgPath -> bool
	nodes              avl.Tree // nodeID -> *WorkNode
	childrenIndex      avl.Tree // nodeID -> []string (direct child IDs for bidirectional cone checks)
	attestations       avl.Tree // nodeID + "\x00" + parentID -> *EdgeAttestation
	dossiers           avl.Tree // padUint64(dossierID) -> *HoldDossier
	historyLog         avl.Tree // padUint64(seqID) -> *HistoryRecord
	resolvedQueue      avl.Tree // padUint64(seqID) -> true (enables O(k) scavenge without scanning unresolved items)
	nextDossierID      uint64
	nextHistorySeq     uint64
)
