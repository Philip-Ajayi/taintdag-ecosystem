package taintmath

// CheckElectricalFeeder enforces bus voltage compatibility, 1.25x continuous NEC ampacity derating,
// interrupting fault capacity, and maximum branch voltage drop.
func CheckElectricalFeeder(panel ElectricalSpec, feeder FeederSpec, priorAmps int64) EvalResult {
	if panel.BusRatingAmps <= 0 || panel.FaultCapacityKA <= 0 || panel.NominalVoltageV <= 0 || panel.MaxVoltageDropBps <= 0 {
		return EvalResult{Pass: false, UtilBps: BpsScale, Margin: 0, Code: "INVALID_PANEL_SPEC"}
	}
	if feeder.DemandAmps < 0 || feeder.BranchFaultKA < 0 || feeder.LineVoltageV <= 0 || feeder.EstimatedDropBps < 0 || priorAmps < 0 {
		return EvalResult{Pass: false, UtilBps: BpsScale, Margin: 0, Code: "INVALID_FEEDER_SPEC"}
	}
	if feeder.LineVoltageV != panel.NominalVoltageV {
		return EvalResult{
			Pass:    false,
			UtilBps: BpsScale,
			Margin:  0,
			Code:    "VOLTAGE_MISMATCH",
		}
	}
	if feeder.BranchFaultKA > panel.FaultCapacityKA {
		return EvalResult{
			Pass:    false,
			UtilBps: ComputeUtilBps(feeder.BranchFaultKA, panel.FaultCapacityKA),
			Margin:  panel.FaultCapacityKA - feeder.BranchFaultKA,
			Code:    "FAULT_RATING_EXCEEDED",
		}
	}
	if feeder.EstimatedDropBps > panel.MaxVoltageDropBps {
		return EvalResult{
			Pass:    false,
			UtilBps: ComputeUtilBps(feeder.EstimatedDropBps, panel.MaxVoltageDropBps),
			Margin:  panel.MaxVoltageDropBps - feeder.EstimatedDropBps,
			Code:    "VOLTAGE_DROP_EXCEEDED",
		}
	}

	deratedFeederAmps, ok := CeilMulDivInt64(feeder.DemandAmps, ElectricalContinuousFactorBps, BpsScale)
	if !ok {
		return EvalResult{Pass: false, UtilBps: BpsScale, Margin: 0, Code: "AMPACITY_OVERFLOW"}
	}
	totalAmps, ok := SafeAddInt64(priorAmps, deratedFeederAmps)
	if !ok {
		return EvalResult{Pass: false, UtilBps: BpsScale, Margin: 0, Code: "CUMULATIVE_AMPS_OVERFLOW"}
	}

	utilBps := ComputeUtilBps(totalAmps, panel.BusRatingAmps)
	margin := panel.BusRatingAmps - totalAmps
	if totalAmps > panel.BusRatingAmps {
		return EvalResult{
			Pass:    false,
			UtilBps: utilBps,
			Margin:  margin,
			Code:    "PANEL_AMPACITY_EXCEEDED",
		}
	}

	return EvalResult{
		Pass:    true,
		UtilBps: utilBps,
		Margin:  margin,
		Code:    "PASS",
	}
}
