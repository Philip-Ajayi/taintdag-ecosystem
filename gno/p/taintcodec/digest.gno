package taintcodec

import (
	"crypto/sha256"
	"encoding/binary"
	"encoding/hex"
	"io"
	"strconv"
	"strings"
)

// ComputeParamDigest produces a canonical SHA-256 commitment over a discipline tag, IFC GlobalId,
// fixed-point parameter vector, and optional salt. Length-prefixing every variable field with a
// big-endian uint32 prevents boundary-shift collisions across adjacent fields.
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

// ParseInt64CSV decodes comma-separated fixed-point integers passed over Gno MsgCall string args.
func ParseInt64CSV(raw string) ([]int64, bool) {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return nil, true
	}
	parts := strings.Split(trimmed, ",")
	if len(parts) > 32 {
		return nil, false
	}
	out := make([]int64, len(parts))
	for i := 0; i < len(parts); i++ {
		token := strings.TrimSpace(parts[i])
		if token == "" {
			return nil, false
		}
		v, err := strconv.ParseInt(token, 10, 64)
		if err != nil {
			return nil, false
		}
		out[i] = v
	}
	return out, true
}

// FormatInt64CSV serializes a slice of int64 values into canonical comma-separated form.
func FormatInt64CSV(vals []int64) string {
	if len(vals) == 0 {
		return ""
	}
	var b strings.Builder
	for i := 0; i < len(vals); i++ {
		if i > 0 {
			b.WriteByte(',')
		}
		b.WriteString(strconv.FormatInt(vals[i], 10))
	}
	return b.String()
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

func writeStringWithLen(w io.Writer, s string) {
	var lenBuf [4]byte
	binary.BigEndian.PutUint32(lenBuf[:], uint32(len(s)))
	_, _ = w.Write(lenBuf[:])
	_, _ = w.Write([]byte(s))
}
