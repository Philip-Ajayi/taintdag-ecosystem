package taintmath

// CheckMEPCapacity verifies cumulative hydraulic flow, branch static head loss, and thermal load.
func CheckMEPCapacity(parent MEPSpec, branch MEPLoadSpec, priorFlowLPM, priorThermalKW int64) EvalResult {
	if parent.SupplyFlowLPM <= 0 || parent.MaxHeadLossPa <= 0 || parent.AvailableThermalKW <= 0 {
		return EvalResult{Pass: false, UtilBps: BpsScale, Margin: 0, Code: "INVALID_PARENT_MEP_SPEC"}
	}
	if branch.DemandFlowLPM < 0 || branch.BranchHeadLossPa < 0 || branch.RequiredThermalKW < 0 ||
		priorFlowLPM < 0 || priorThermalKW < 0 {
		return EvalResult{Pass: false, UtilBps: BpsScale, Margin: 0, Code: "INVALID_BRANCH_MEP_SPEC"}
	}
	if branch.BranchHeadLossPa > parent.MaxHeadLossPa {
		return EvalResult{
			Pass:    false,
			UtilBps: ComputeUtilBps(branch.BranchHeadLossPa, parent.MaxHeadLossPa),
			Margin:  parent.MaxHeadLossPa - branch.BranchHeadLossPa,
			Code:    "HEAD_LOSS_LIMIT_EXCEEDED",
		}
	}

	totalFlow, ok := SafeAddInt64(priorFlowLPM, branch.DemandFlowLPM)
	if !ok {
		return EvalResult{Pass: false, UtilBps: BpsScale, Margin: 0, Code: "MEP_FLOW_OVERFLOW"}
	}
	if totalFlow > parent.SupplyFlowLPM {
		return EvalResult{
			Pass:    false,
			UtilBps: ComputeUtilBps(totalFlow, parent.SupplyFlowLPM),
			Margin:  parent.SupplyFlowLPM - totalFlow,
			Code:    "CUMULATIVE_FLOW_EXCEEDED",
		}
	}

	totalThermal, ok := SafeAddInt64(priorThermalKW, branch.RequiredThermalKW)
	if !ok {
		return EvalResult{Pass: false, UtilBps: BpsScale, Margin: 0, Code: "MEP_THERMAL_OVERFLOW"}
	}
	flowUtil := ComputeUtilBps(totalFlow, parent.SupplyFlowLPM)
	thermalUtil := ComputeUtilBps(totalThermal, parent.AvailableThermalKW)
	peakUtil := flowUtil
	if thermalUtil > peakUtil {
		peakUtil = thermalUtil
	}

	if totalThermal > parent.AvailableThermalKW {
		return EvalResult{
			Pass:    false,
			UtilBps: peakUtil,
			Margin:  parent.AvailableThermalKW - totalThermal,
			Code:    "CUMULATIVE_THERMAL_EXCEEDED",
		}
	}

	return EvalResult{
		Pass:    true,
		UtilBps: peakUtil,
		Margin:  parent.AvailableThermalKW - totalThermal,
		Code:    "PASS",
	}
}
