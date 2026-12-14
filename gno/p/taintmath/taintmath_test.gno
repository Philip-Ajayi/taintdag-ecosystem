package taintmath

import (
	"math"
	"testing"

	"gno.land/p/nt/uassert/v0"
)

func TestCeilMulDivRoundingAndOverflow(t *testing.T) {
	// Odd load: 101 * 1.50 = 151.5 -> must round UP to 152 kN, never truncate to 151.
	val, ok := CeilMulDivInt64(101, 15000, 10000)
	uassert.True(t, ok)
	uassert.Equal(t, int64(152), val)

	// Exact division must not round upward.
	exact, okExact := CeilMulDivInt64(100, 15000, 10000)
	uassert.True(t, okExact)
	uassert.Equal(t, int64(150), exact)

	// Large values near MaxInt64 / 2 where val * 15000 would overflow raw int64,
	// yet decomposed ceil((val * 15000) / 10000) stays valid or cleanly reports overflow.
	halfMax := int64(math.MaxInt64 / 2)
	bigVal, okBig := CeilMulDivInt64(halfMax, 15000, 10000)
	uassert.True(t, okBig)
	uassert.True(t, bigVal > halfMax)

	_, okOverflow := CeilMulDivInt64(math.MaxInt64, 20000, 10000)
	uassert.False(t, okOverflow)
}

func TestStructuralBearingCumulativeProtection(t *testing.T) {
	slab := StructuralSpec{
		SlabThicknessMM: 320,
		MaxShearKN:      1000,
		DeadLoadKN:      200,
		ConcreteMPa:     40,
	}
	beamA := BeamSpec{
		ReactionKN:      250, // factored 1.5x = 375 kN
		MinSlabMM:       300,
		MinConcreteMPa:  35,
		SafetyFactorBps: 15000,
	}
	res1 := CheckStructuralBearing(slab, beamA, 0)
	uassert.True(t, res1.Pass)
	uassert.Equal(t, int64(5750), res1.UtilBps) // (200 + 375) / 1000 = 57.5%
	uassert.Equal(t, int64(425), res1.Margin)

	// Second beam individually passes against slab if prior load were ignored,
	// yet fails cumulative conservation: 200 + 375 + 450 = 1025 > 1000.
	beamB := BeamSpec{
		ReactionKN:      300, // factored 1.5x = 450 kN
		MinSlabMM:       300,
		MinConcreteMPa:  35,
		SafetyFactorBps: 15000,
	}
	res2 := CheckStructuralBearing(slab, beamB, 375)
	uassert.False(t, res2.Pass)
	uassert.Equal(t, "CUMULATIVE_SHEAR_EXCEEDED", res2.Code)
	uassert.Equal(t, int64(-25), res2.Margin)
}

func TestStructuralThinSlabAndLowConcrete(t *testing.T) {
	slab := StructuralSpec{
		SlabThicknessMM: 250,
		MaxShearKN:      2000,
		DeadLoadKN:      100,
		ConcreteMPa:     30,
	}
	beam := BeamSpec{
		ReactionKN:      100,
		MinSlabMM:       280,
		MinConcreteMPa:  30,
		SafetyFactorBps: 15000,
	}
	resThin := CheckStructuralBearing(slab, beam, 0)
	uassert.False(t, resThin.Pass)
	uassert.Equal(t, "SLAB_THICKNESS_UNDER_MINIMUM", resThin.Code)

	slab.SlabThicknessMM = 300
	beam.MinConcreteMPa = 40
	resWeak := CheckStructuralBearing(slab, beam, 0)
	uassert.False(t, resWeak.Pass)
	uassert.Equal(t, "CONCRETE_STRENGTH_UNDER_MINIMUM", resWeak.Code)
}

func TestMEPAndElectricalEvaluators(t *testing.T) {
	chiller := MEPSpec{SupplyFlowLPM: 1200, MaxHeadLossPa: 45000, AvailableThermalKW: 600}
	ahu := MEPLoadSpec{DemandFlowLPM: 450, BranchHeadLossPa: 32000, RequiredThermalKW: 250}
	mepOK := CheckMEPCapacity(chiller, ahu, 300, 200)
	uassert.True(t, mepOK.Pass)
	uassert.Equal(t, int64(7500), mepOK.UtilBps) // 450/600 = 75% thermal peak

	ahuOver := MEPLoadSpec{DemandFlowLPM: 450, BranchHeadLossPa: 50000, RequiredThermalKW: 100}
	mepFail := CheckMEPCapacity(chiller, ahuOver, 0, 0)
	uassert.False(t, mepFail.Pass)
	uassert.Equal(t, "HEAD_LOSS_LIMIT_EXCEEDED", mepFail.Code)

	panel := ElectricalSpec{BusRatingAmps: 800, FaultCapacityKA: 65, NominalVoltageV: 480, MaxVoltageDropBps: 300}
	feeder := FeederSpec{DemandAmps: 200, BranchFaultKA: 42, LineVoltageV: 480, EstimatedDropBps: 210} // 200*1.25 = 250A
	elecOK := CheckElectricalFeeder(panel, feeder, 400)
	uassert.True(t, elecOK.Pass)
	uassert.Equal(t, int64(8125), elecOK.UtilBps) // 650 / 800

	feederBadV := FeederSpec{DemandAmps: 100, BranchFaultKA: 20, LineVoltageV: 208, EstimatedDropBps: 100}
	elecFail := CheckElectricalFeeder(panel, feederBadV, 0)
	uassert.False(t, elecFail.Pass)
	uassert.Equal(t, "VOLTAGE_MISMATCH", elecFail.Code)
}

func TestDispatchAndPrimaryContribution(t *testing.T) {
	pVec := EncodeStructuralParent(StructuralSpec{SlabThicknessMM: 350, MaxShearKN: 900, DeadLoadKN: 100, ConcreteMPa: 40})
	cVec := EncodeBeamChild(BeamSpec{ReactionKN: 101, MinSlabMM: 300, MinConcreteMPa: 35, SafetyFactorBps: 15000})

	res := EvaluateEdge(DisciplineStructural, pVec, cVec, 0, 0)
	uassert.True(t, res.Pass)

	prim, sec, ok := PrimaryContribution(DisciplineStructural, cVec)
	uassert.True(t, ok)
	uassert.Equal(t, int64(152), prim)
	uassert.Equal(t, int64(0), sec)

	badArity := EvaluateEdge(DisciplineStructural, []int64{1, 2}, cVec, 0, 0)
	uassert.False(t, badArity.Pass)
	uassert.Equal(t, "STRUCTURAL_VECTOR_ARITY_MISMATCH", badArity.Code)
}
