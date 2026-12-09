package taintmath

// IsSupportedDiscipline validates whether a WorkNode discipline matches an on-chain evaluator.
func IsSupportedDiscipline(discipline string) bool {
	switch discipline {
	case DisciplineStructural, DisciplineMEP, DisciplineElectrical, DisciplineDigestOnly:
		return true
	default:
		return false
	}
}

// StructuralParamVecLen and sibling constants specify canonical parameter slice lengths.
const (
	StructuralParentVecLen = 4 // [SlabThicknessMM, MaxShearKN, DeadLoadKN, ConcreteMPa]
	StructuralChildVecLen  = 4 // [ReactionKN, MinSlabMM, MinConcreteMPa, SafetyFactorBps]
	MEPParentVecLen        = 3 // [SupplyFlowLPM, MaxHeadLossPa, AvailableThermalKW]
	MEPChildVecLen         = 3 // [DemandFlowLPM, BranchHeadLossPa, RequiredThermalKW]
	ElectricalParentVecLen = 4 // [BusRatingAmps, FaultCapacityKA, NominalVoltageV, MaxVoltageDropBps]
	ElectricalChildVecLen  = 4 // [DemandAmps, BranchFaultKA, LineVoltageV, EstimatedDropBps]
)

func EncodeStructuralParent(s StructuralSpec) []int64 {
	return []int64{s.SlabThicknessMM, s.MaxShearKN, s.DeadLoadKN, s.ConcreteMPa}
}

func DecodeStructuralParent(v []int64) (StructuralSpec, bool) {
	if len(v) != StructuralParentVecLen {
		return StructuralSpec{}, false
	}
	return StructuralSpec{
		SlabThicknessMM: v[0],
		MaxShearKN:      v[1],
		DeadLoadKN:      v[2],
		ConcreteMPa:     v[3],
	}, true
}

func EncodeBeamChild(b BeamSpec) []int64 {
	return []int64{b.ReactionKN, b.MinSlabMM, b.MinConcreteMPa, b.SafetyFactorBps}
}

func DecodeBeamChild(v []int64) (BeamSpec, bool) {
	if len(v) != StructuralChildVecLen {
		return BeamSpec{}, false
	}
	return BeamSpec{
		ReactionKN:      v[0],
		MinSlabMM:       v[1],
		MinConcreteMPa:  v[2],
		SafetyFactorBps: v[3],
	}, true
}

func EncodeMEPParent(m MEPSpec) []int64 {
	return []int64{m.SupplyFlowLPM, m.MaxHeadLossPa, m.AvailableThermalKW}
}

func DecodeMEPParent(v []int64) (MEPSpec, bool) {
	if len(v) != MEPParentVecLen {
		return MEPSpec{}, false
	}
	return MEPSpec{
		SupplyFlowLPM:      v[0],
		MaxHeadLossPa:      v[1],
		AvailableThermalKW: v[2],
	}, true
}

func EncodeMEPChild(m MEPLoadSpec) []int64 {
	return []int64{m.DemandFlowLPM, m.BranchHeadLossPa, m.RequiredThermalKW}
}

func DecodeMEPChild(v []int64) (MEPLoadSpec, bool) {
	if len(v) != MEPChildVecLen {
		return MEPLoadSpec{}, false
	}
	return MEPLoadSpec{
		DemandFlowLPM:     v[0],
		BranchHeadLossPa:  v[1],
		RequiredThermalKW: v[2],
	}, true
}

func EncodeElectricalParent(e ElectricalSpec) []int64 {
	return []int64{e.BusRatingAmps, e.FaultCapacityKA, e.NominalVoltageV, e.MaxVoltageDropBps}
}

func DecodeElectricalParent(v []int64) (ElectricalSpec, bool) {
	if len(v) != ElectricalParentVecLen {
		return ElectricalSpec{}, false
	}
	return ElectricalSpec{
		BusRatingAmps:     v[0],
		FaultCapacityKA:   v[1],
		NominalVoltageV:   v[2],
		MaxVoltageDropBps: v[3],
	}, true
}

func EncodeElectricalChild(f FeederSpec) []int64 {
	return []int64{f.DemandAmps, f.BranchFaultKA, f.LineVoltageV, f.EstimatedDropBps}
}

func DecodeElectricalChild(v []int64) (FeederSpec, bool) {
	if len(v) != ElectricalChildVecLen {
		return FeederSpec{}, false
	}
	return FeederSpec{
		DemandAmps:       v[0],
		BranchFaultKA:    v[1],
		LineVoltageV:     v[2],
		EstimatedDropBps: v[3],
	}, true
}

// EvaluateEdge dispatches canonical parent/child parameter vectors to the matching pure constraint evaluator.
// When DisciplineDigestOnly is used, raw specs remain sealed off-chain and edge verification checks
// ParamDigest coherence and adapter attestation rather than plaintext tolerances.
func EvaluateEdge(discipline string, parentVec, childVec []int64, priorPrimary, priorSecondary int64) EvalResult {
	switch discipline {
	case DisciplineStructural:
		p, okP := DecodeStructuralParent(parentVec)
		c, okC := DecodeBeamChild(childVec)
		if !okP || !okC {
			return EvalResult{Pass: false, UtilBps: BpsScale, Margin: 0, Code: "STRUCTURAL_VECTOR_ARITY_MISMATCH"}
		}
		return CheckStructuralBearing(p, c, priorPrimary)

	case DisciplineMEP:
		p, okP := DecodeMEPParent(parentVec)
		c, okC := DecodeMEPChild(childVec)
		if !okP || !okC {
			return EvalResult{Pass: false, UtilBps: BpsScale, Margin: 0, Code: "MEP_VECTOR_ARITY_MISMATCH"}
		}
		return CheckMEPCapacity(p, c, priorPrimary, priorSecondary)

	case DisciplineElectrical:
		p, okP := DecodeElectricalParent(parentVec)
		c, okC := DecodeElectricalChild(childVec)
		if !okP || !okC {
			return EvalResult{Pass: false, UtilBps: BpsScale, Margin: 0, Code: "ELECTRICAL_VECTOR_ARITY_MISMATCH"}
		}
		return CheckElectricalFeeder(p, c, priorPrimary)

	case DisciplineDigestOnly:
		return EvalResult{Pass: true, UtilBps: 0, Margin: 0, Code: "SEALED_DIGEST_OK"}

	default:
		return EvalResult{Pass: false, UtilBps: BpsScale, Margin: 0, Code: "UNSUPPORTED_DISCIPLINE"}
	}
}

// PrimaryContribution returns the factored consumption units a child edge adds to a parent node's capacity ledger.
func PrimaryContribution(discipline string, childVec []int64) (primary int64, secondary int64, ok bool) {
	switch discipline {
	case DisciplineStructural:
		c, okC := DecodeBeamChild(childVec)
		if !okC || c.ReactionKN < 0 || c.SafetyFactorBps < MinSafetyFactorBps || c.SafetyFactorBps > MaxSafetyFactorBps {
			return 0, 0, false
		}
		factored, okF := CeilMulDivInt64(c.ReactionKN, c.SafetyFactorBps, BpsScale)
		return factored, 0, okF

	case DisciplineMEP:
		c, okC := DecodeMEPChild(childVec)
		if !okC || c.DemandFlowLPM < 0 || c.RequiredThermalKW < 0 {
			return 0, 0, false
		}
		return c.DemandFlowLPM, c.RequiredThermalKW, true

	case DisciplineElectrical:
		c, okC := DecodeElectricalChild(childVec)
		if !okC || c.DemandAmps < 0 {
			return 0, 0, false
		}
		derated, okD := CeilMulDivInt64(c.DemandAmps, ElectricalContinuousFactorBps, BpsScale)
		return derated, 0, okD

	case DisciplineDigestOnly:
		return 0, 0, true

	default:
		return 0, 0, false
	}
}
