package taintcodec

import (
	"crypto/sha256"
	"encoding/binary"
	"encoding/hex"
	"strconv"
)

// ComputeParamDigest produces a canonical SHA-256 commitment over a discipline tag, IFC GlobalId,
// fixed-point parameter vector, and optional salt. Every variable-length field is length-prefixed
// with big-endian uint32 so boundary shifts across inputs cannot collide.
func ComputeParamDigest(discipline, ifcGUID string, params []int64, salt string) string {
	h := sha256.New()

	writeStringWithLen(h, "TAINTDAG_V1")
	writeStringWithLen(h, discipline)
	writeStringWithLen(h, ifcGUID)

	var lenBuf [8]byte
	binary.BigEndian.PutUint32(lenBuf[:4], uint32(len(params)))
	h.Write(lenBuf[:4])

	for i := 0; i < len(params); i++ {
		binary.BigEndian.PutUint64(lenBuf[:8], uint64(params[i]))
		h.Write(lenBuf[:8])
	}

	writeStringWithLen(h, salt)
	sum := h.Sum(nil)
	return hex.EncodeToString(sum)
}

// VerifyParamDigest verifies that a 64-char hex digest matches the canonical commitment.
func VerifyParamDigest(expectedHex, discipline, ifcGUID string, params []int64, salt string) bool {
	if len(expectedHex) != 64 {
		return false
	}
	actual := ComputeParamDigest(discipline, ifcGUID, params, salt)
	// Constant-time byte comparison avoids side-channel leakage patterns even in off-chain reuse.
	var diff byte
	for i := 0; i < 64; i++ {
		diff |= actual[i] ^ expectedHex[i]
	}
	return diff == 0
}

// PadUint64 encodes an integer into a 20-digit zero-padded decimal string for lexicographic AVL ordering.
func PadUint64(v uint64) string {
	s := strconv.FormatUint(v, 10)
	if len(s) >= 20 {
		return s
	}
	zeros := "00000000000000000000"
	return zeros[:20-len(s)] + s
}

func writeStringWithLen(h interface{ Write([]byte) (int, error) }, s string) {
	var lenBuf [4]byte
	binary.BigEndian.PutUint32(lenBuf[:], uint32(len(s)))
	h.Write(lenBuf[:])
	h.Write([]byte(s))
}
