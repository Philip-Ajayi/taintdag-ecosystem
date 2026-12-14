package taintcodec

import (
	"crypto/sha256"
	"encoding/binary"
	"encoding/hex"
	"strconv"
	"strings"
)

const MaxCSVParams = 16

// ComputeParamDigest produces a canonical SHA-256 commitment over a discipline tag, IFC GlobalId,
// fixed-point parameter vector, and optional salt. Length-prefixing every variable field with a
// big-endian uint32 prevents boundary-shift collisions across adjacent fields.
func ComputeParamDigest(discipline, ifcGUID string, params []int64, salt string) string {
	totalCap := 4 + len("TAINTDAG_V1") +
		4 + len(discipline) +
		4 + len(ifcGUID) +
		4 + len(params)*8 +
		4 + len(salt)
	buf := make([]byte, 0, totalCap)

	buf = appendStringWithLen(buf, "TAINTDAG_V1")
	buf = appendStringWithLen(buf, discipline)
	buf = appendStringWithLen(buf, ifcGUID)

	var lenBuf [8]byte
	binary.BigEndian.PutUint32(lenBuf[:4], uint32(len(params)))
	buf = append(buf, lenBuf[:4]...)

	for i := 0; i < len(params); i++ {
		binary.BigEndian.PutUint64(lenBuf[:8], uint64(params[i]))
		buf = append(buf, lenBuf[:8]...)
	}

	buf = appendStringWithLen(buf, salt)
	sum := sha256.Sum256(buf)
	return hex.EncodeToString(sum[:])
}

// VerifyParamDigest checks a 64-character hex digest against the canonical parameter commitment.
func VerifyParamDigest(expectedHex, discipline, ifcGUID string, params []int64, salt string) bool {
	if len(expectedHex) != 64 {
		return false
	}
	actual := ComputeParamDigest(discipline, ifcGUID, params, salt)
	var diff byte
	for i := 0; i < 64; i++ {
		diff |= actual[i] ^ expectedHex[i]
	}
	return diff == 0
}

// ParseInt64CSV decodes a comma-separated list of signed 64-bit integers for MsgCall compatibility.
// Empty strings return an empty slice cleanly for DIGEST_ONLY sealed packages.
func ParseInt64CSV(raw string) ([]int64, bool) {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return []int64{}, true
	}
	parts := strings.Split(trimmed, ",")
	if len(parts) > MaxCSVParams {
		return nil, false
	}
	out := make([]int64, len(parts))
	for i := 0; i < len(parts); i++ {
		item := strings.TrimSpace(parts[i])
		if item == "" {
			return nil, false
		}
		v, err := strconv.ParseInt(item, 10, 64)
		if err != nil {
			return nil, false
		}
		out[i] = v
	}
	return out, true
}

// PadUint64 formats an unsigned integer into a 20-digit zero-padded string for AVL key ordering.
func PadUint64(v uint64) string {
	s := strconv.FormatUint(v, 10)
	if len(s) >= 20 {
		return s
	}
	zeros := "00000000000000000000"
	return zeros[:20-len(s)] + s
}

func appendStringWithLen(buf []byte, s string) []byte {
	var lenBuf [4]byte
	binary.BigEndian.PutUint32(lenBuf[:], uint32(len(s)))
	buf = append(buf, lenBuf[:]...)
	return append(buf, []byte(s)...)
}
