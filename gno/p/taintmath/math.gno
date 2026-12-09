package taintmath

import "math"

// SafeAddInt64 returns (a + b, true) when the sum fits in signed 64-bit integer bounds.
func SafeAddInt64(a, b int64) (int64, bool) {
	if b > 0 && a > math.MaxInt64-b {
		return 0, false
	}
	if b < 0 && a < math.MinInt64-b {
		return 0, false
	}
	return a + b, true
}

// SafeMulInt64 returns (a * b, true) without silent two's-complement wraparound.
func SafeMulInt64(a, b int64) (int64, bool) {
	if a == 0 || b == 0 {
		return 0, true
	}
	if a == -1 && b == math.MinInt64 {
		return 0, false
	}
	if b == -1 && a == math.MinInt64 {
		return 0, false
	}
	res := a * b
	if res/a != b {
		return 0, false
	}
	return res, true
}

// CeilMulDivInt64 computes ceil((val * num) / den) for non-negative val and positive num, den.
// Decomposes val into quotient + remainder before multiplying so large inputs cannot wrap prematurely,
// and rounds any fractional remainder upward so safety requirements never fail unsafe.
func CeilMulDivInt64(val, num, den int64) (int64, bool) {
	if val < 0 || num <= 0 || den <= 0 {
		return 0, false
	}
	if val == 0 {
		return 0, true
	}

	qv := val / den
	rv := val % den

	high, ok := SafeMulInt64(qv, num)
	if !ok {
		return 0, false
	}

	// rv < den, yet check rv * num explicitly when den itself is large.
	remProd, ok := SafeMulInt64(rv, num)
	if !ok {
		return 0, false
	}

	low := remProd / den
	if remProd%den > 0 {
		var okInc bool
		low, okInc = SafeAddInt64(low, 1)
		if !okInc {
			return 0, false
		}
	}

	return SafeAddInt64(high, low)
}

// ComputeUtilBps returns ceil((used * 10000) / capacity), saturating safely at MaxInt64 on overflow
// when used exceeds capacity or capacity is non-positive.
func ComputeUtilBps(used, capacity int64) int64 {
	if capacity <= 0 || used < 0 {
		return BpsScale
	}
	bps, ok := CeilMulDivInt64(used, BpsScale, capacity)
	if !ok {
		return math.MaxInt64
	}
	return bps
}
