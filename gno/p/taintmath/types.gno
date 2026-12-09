package taintmath

const (
	// Discipline identifiers stored on WorkNode records and checked during edge evaluation.
	DisciplineStructural = "STRUCTURAL"
	DisciplineMEP        = "MEP"
	DisciplineElectrical = "ELECTRICAL"
	DisciplineDigestOnly = "DIGEST_ONLY"

	// Bounds for fixed-point safety factors expressed in basis points (10000 = 1.00x).
	MinSafetyFactorBps = int64(10000)
	MaxSafetyFactorBps = int64(50000)

	// NEC continuous branch circuit multiplier (1.25x = 12500 bps).
	ElectricalContinuousFactorBps = int64(12500)
	BpsScale                      = int64(10000)
)

// EvalResult captures deterministic pass/fail output, utilization in bps, and remaining margin.
type EvalResult struct {
	Pass    bool
	UtilBps int64
	Margin  int64
	Code    string
}

// StructuralSpec describes load-bearing slab/column parent capacities in fixed millimeters, kN, and MPa.
type StructuralSpec struct {
	SlabThicknessMM int64
	MaxShearKN      int64
	DeadLoadKN      int64
	ConcreteMPa     int64
}

// BeamSpec describes a dependent structural element's demand against its parent slab/column.
type BeamSpec struct {
	ReactionKN      int64
	MinSlabMM       int64
	MinConcreteMPa  int64
	SafetyFactorBps int64
}

// MEPSpec describes upstream chiller/header supply capacity in L/min, Pa, and kW.
type MEPSpec struct {
	SupplyFlowLPM      int64
	MaxHeadLossPa      int64
	AvailableThermalKW int64
}

// MEPLoadSpec describes downstream branch demand against an MEP header/chiller.
type MEPLoadSpec struct {
	DemandFlowLPM      int64
	BranchHeadLossPa   int64
	RequiredThermalKW  int64
}

// ElectricalSpec describes upstream switchgear/busway rating.
type ElectricalSpec struct {
	BusRatingAmps     int64
	FaultCapacityKA   int64
	NominalVoltageV   int64
	MaxVoltageDropBps int64
}

// FeederSpec describes downstream feeder/panel load attached to an upstream bus.
type FeederSpec struct {
	DemandAmps       int64
	BranchFaultKA    int64
	LineVoltageV     int64
	EstimatedDropBps int64
}
