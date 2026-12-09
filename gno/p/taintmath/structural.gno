package taintmath

// CheckStructuralBearing verifies slab thickness, concrete grade, and cumulative factored shear load.
// cumulativePriorKN must hold the sum of factored reactions from all sibling edges already approved
// against the same parent slab/column so multi-beam assemblies cannot overload capacity piecemeal.
func CheckStructuralBearing(parent StructuralSpec, child BeamSpec, cumulativePriorKN int64) EvalResult {
	if parent.SlabThicknessMM <= 0 || parent.MaxShearKN <= 0 || parent.DeadLoadKN < 0 || parent.ConcreteMPa <= 0 {
		return EvalResult{Pass: false, UtilBps: BpsScale, Margin: 0, Code: "INVALID_PARENT_STRUCTURAL_SPEC"}
	}
	if child.ReactionKN < 0 || child.MinSlabMM <= 0 || child.MinConcreteMPa <= 0 || cumulativePriorKN < 0 {
		return EvalResult{Pass: false, UtilBps: BpsScale, Margin: 0, Code: "INVALID_CHILD_BEAM_SPEC"}
	}
	if child.SafetyFactorBps < MinSafetyFactorBps || child.SafetyFactorBps > MaxSafetyFactorBps {
		return EvalResult{Pass: false, UtilBps: BpsScale, Margin: 0, Code: "SAFETY_FACTOR_OUT_OF_RANGE"}
	}
	if parent.SlabThicknessMM < child.MinSlabMM {
		return EvalResult{
			Pass:    false,
			UtilBps: BpsScale,
			Margin:  parent.SlabThicknessMM - child.MinSlabMM,
			Code:    "SLAB_THICKNESS_UNDER_MINIMUM",
		}
	}
	if parent.ConcreteMPa < child.MinConcreteMPa {
		return EvalResult{
			Pass:    false,
			UtilBps: BpsScale,
			Margin:  parent.ConcreteMPa - child.MinConcreteMPa,
			Code:    "CONCRETE_STRENGTH_UNDER_MINIMUM",
		}
	}

	factoredChild, ok := CeilMulDivInt64(child.ReactionKN, child.SafetyFactorBps, BpsScale)
	if !ok {
		return EvalResult{Pass: false, UtilBps: BpsScale, Margin: 0, Code: "REACTION_OVERFLOW"}
	}

	subTotal, ok := SafeAddInt64(parent.DeadLoadKN, cumulativePriorKN)
	if !ok {
		return EvalResult{Pass: false, UtilBps: BpsScale, Margin: 0, Code: "CUMULATIVE_SHEAR_OVERFLOW"}
	}
	totalFactored, ok := SafeAddInt64(subTotal, factoredChild)
	if !ok {
		return EvalResult{Pass: false, UtilBps: BpsScale, Margin: 0, Code: "TOTAL_SHEAR_OVERFLOW"}
	}

	utilBps := ComputeUtilBps(totalFactored, parent.MaxShearKN)
	margin := parent.MaxShearKN - totalFactored
	if totalFactored > parent.MaxShearKN {
		return EvalResult{
			Pass:    false,
			UtilBps: utilBps,
			Margin:  margin,
			Code:    "CUMULATIVE_SHEAR_EXCEEDED",
		}
	}

	return EvalResult{
		Pass:    true,
		UtilBps: utilBps,
		Margin:  margin,
		Code:    "PASS",
	}
}
