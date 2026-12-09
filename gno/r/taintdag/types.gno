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
	EventDependencyRemoved      = "DependencyRemoved"
	EventUpstreamAddendum       = "UpstreamAddendumPublished"
	EventRootApproved           = "RootNodeApproved"
	EventEdgeAttested           = "EdgeAttested"
	EventNodeApproved           = "WorkNodeApproved"
	EventHoldOpened             = "ChangeOrderHoldOpened"
	EventHistoryResolved        = "HistoryResolved"
	EventHistoryScavenged       = "HistoryScavenged"
)

type ParentEdge struct {
	ParentID           string
	EdgeDiscipline     string
	PinnedEpoch        uint64
	RequiredAdapter    string
	DemandParams       []int64
	AccountedPrimary   int64
	AccountedSecondary int64
}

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

type EdgeAttestation struct {
	NodeID      string
	ParentID    string
	AdapterPkg  string
	ParentEpoch uint64
	ChildDigest string
	CertifiedAt int64
	Notes       string
}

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
	authorizedAdapters avl.Tree
	nodes              avl.Tree
	childrenIndex      avl.Tree
	attestations       avl.Tree
	dossiers           avl.Tree
	historyLog         avl.Tree
	resolvedQueue      avl.Tree
	nextDossierID      uint64
	nextHistorySeq     uint64
)
