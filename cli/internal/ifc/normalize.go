package ifc

import (
	"crypto/sha256"
	"encoding/binary"
	"encoding/hex"
	"fmt"
	"math"
	"strconv"
	"strings"
)

const (
	DisciplineStructural = "STRUCTURAL"
	DisciplineMEP        = "MEP"
	DisciplineElectrical = "ELECTRICAL"
	DisciplineDigestOnly = "DIGEST_ONLY"
)

// ExtractedEdge represents an upstream dependency edge normalized into canonical fixed-point integers.
type ExtractedEdge struct {
	ParentID       string  `json:"parentId"`
	EdgeDiscipline string  `json:"edgeDiscipline"`
	DemandParams   []int64 `json:"demandParams"`
	DemandCSV      string  `json:"demandCsv"`
}

// ExtractedNode holds a single extracted construction work package ready for on-chain registration.
type ExtractedNode struct {
	ID           string          `json:"id"`
	Title        string          `json:"title"`
	Discipline   string          `json:"discipline"`
	IfcGUID      string          `json:"ifcGuid"`
	IfcType      string          `json:"ifcType"`
	SupplyParams []int64         `json:"supplyParams"`
	SupplyCSV    string          `json:"supplyCsv"`
	ParamDigest  string          `json:"paramDigest"`
	Salt         string          `json:"salt"`
	Edges        []ExtractedEdge `json:"edges"`
}

// ComputeParamDigest mirrors gno/p/taintcodec.ComputeParamDigest byte-for-byte.
func ComputeParamDigest(discipline, ifcGUID string, params []int64, salt string) string {
	h := sha256.New()
	writeLenPrefixed(h, "TAINTDAG_V1")
	writeLenPrefixed(h, discipline)
	writeLenPrefixed(h, ifcGUID)

	var buf [8]byte
	binary.BigEndian.PutUint32(buf[:4], uint32(len(params)))
	_, _ = h.Write(buf[:4])

	for _, v := range params {
		binary.BigEndian.PutUint64(buf[:8], uint64(v))
		_, _ = h.Write(buf[:8])
	}

	writeLenPrefixed(h, salt)
	return hex.EncodeToString(h.Sum(nil))
}

func writeLenPrefixed(h interface{ Write([]byte) (int, error) }, s string) {
	var lenBuf [4]byte
	binary.BigEndian.PutUint32(lenBuf[:], uint32(len(s)))
	_, _ = h.Write(lenBuf[:])
	_, _ = h.Write([]byte(s))
}

// FormatCSV formats fixed-point integer parameters into canonical MsgCall CSV strings.
func FormatCSV(vals []int64) string {
	parts := make([]string, len(vals))
	for i, v := range vals {
		parts[i] = strconv.FormatInt(v, 10)
	}
	return strings.Join(parts, ",")
}

// ParseFixedUnit converts a numeric string or STEP typed token (e.g. "IFCPOSITIVELENGTHMEASURE(350.0)")
// using scaleFactor (e.g. 1000 to convert meters to mm) and rounds to nearest integer.
func ParseFixedUnit(raw string, scaleFactor float64) (int64, error) {
	clean := strings.TrimSpace(raw)
	if idx := strings.IndexByte(clean, '('); idx >= 0 && strings.HasSuffix(clean, ")") {
		clean = clean[idx+1 : len(clean)-1]
	}
	clean = strings.Trim(clean, "'\"")
	clean = strings.TrimSpace(clean)
	if clean == "" || clean == "$" || clean == "*" {
		return 0, fmt.Errorf("unset value %q", raw)
	}
	f, err := strconv.ParseFloat(clean, 64)
	if err != nil || math.IsNaN(f) || math.IsInf(f, 0) {
		return 0, fmt.Errorf("invalid numeric value %q", raw)
	}
	scaled := math.Round(f * scaleFactor)
	if scaled > float64(math.MaxInt64) || scaled < float64(math.MinInt64) {
		return 0, fmt.Errorf("fixed-point overflow for %q", raw)
	}
	return int64(scaled), nil
}

// SanitizeNodeID normalizes IFC names into valid Gno node identifiers matching ^[a-zA-Z0-9._-]+$.
func SanitizeNodeID(raw string) string {
	var b strings.Builder
	for _, r := range strings.TrimSpace(raw) {
		isOK := (r >= 'a' && r <= 'z') || (r >= 'A' && r <= 'Z') || (r >= '0' && r <= '9') || r == '-' || r == '_' || r == '.'
		if isOK {
			b.WriteRune(r)
		} else if r == ' ' || r == '/' || r == ':' {
			b.WriteByte('_')
		}
	}
	out := strings.Trim(b.String(), "_")
	if len(out) > 64 {
		out = out[:64]
	}
	if out == "" {
		return "NODE_UNNAMED"
	}
	return out
}
