package taintcodec

import (
	"testing"

	"gno.land/p/nt/uassert/v0"
)

func TestParamDigestDeterminismAndPrefixSafety(t *testing.T) {
	d1 := ComputeParamDigest("STRUCTURAL", "2O2Fr$t4X799", []int64{320, 1200, 200, 40}, "saltA")
	d2 := ComputeParamDigest("STRUCTURAL", "2O2Fr$t4X799", []int64{320, 1200, 200, 40}, "saltA")
	uassert.Equal(t, 64, len(d1))
	uassert.Equal(t, d1, d2)
	uassert.True(t, VerifyParamDigest(d1, "STRUCTURAL", "2O2Fr$t4X799", []int64{320, 1200, 200, 40}, "saltA"))

	// Boundary shift across string fields must never collide because fields are length-prefixed.
	dShift := ComputeParamDigest("STRUCTURA", "L2O2Fr$t4X799", []int64{320, 1200, 200, 40}, "saltA")
	uassert.False(t, VerifyParamDigest(dShift, "STRUCTURAL", "2O2Fr$t4X799", []int64{320, 1200, 200, 40}, "saltA"))

	// Negative parameter encoding must not match unsigned misinterpretation.
	dNeg := ComputeParamDigest("STRUCTURAL", "2O2Fr$t4X799", []int64{-1, 1200, 200, 40}, "saltA")
	uassert.False(t, d1 == dNeg)
	uassert.False(t, VerifyParamDigest("invalid", "STRUCTURAL", "2O2Fr$t4X799", []int64{320, 1200, 200, 40}, "saltA"))
}

func TestPadUint64LexOrder(t *testing.T) {
	k1 := PadUint64(9)
	k2 := PadUint64(10)
	k3 := PadUint64(18446744073709551615)
	uassert.Equal(t, 20, len(k1))
	uassert.Equal(t, 20, len(k2))
	uassert.True(t, k1 < k2)
	uassert.True(t, k2 < k3)
}

func TestBuildPageWindowBounds(t *testing.T) {
	w := BuildPageWindow(53, 2, 20, 25)
	uassert.Equal(t, 2, w.Page)
	uassert.Equal(t, 20, w.Limit)
	uassert.Equal(t, 20, w.Offset)
	uassert.True(t, w.HasPrev)
	uassert.True(t, w.HasNext)

	wClamp := BuildPageWindow(53, -3, 999, 25)
	uassert.Equal(t, 1, wClamp.Page)
	uassert.Equal(t, 25, wClamp.Limit)
	uassert.Equal(t, 0, wClamp.Offset)
	uassert.False(t, wClamp.HasPrev)
	uassert.True(t, wClamp.HasNext)
}
