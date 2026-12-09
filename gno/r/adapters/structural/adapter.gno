package structural

import (
	"gno.land/p/g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5/taintdag/taintcodec/v0"
	"gno.land/p/g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5/taintdag/taintmath/v0"
	"gno.land/p/nt/avl/v0"
	"gno.land/r/g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5/taintdag/taintdag/v0"
)

var (
	admin             address
	licensedEngineers avl.Tree
)

func init(cur realm) {
	admin = cur.Previous().Address()
	licensedEngineers.Set(admin.String(), true)
}
func SetLicensedEngineer(cur realm, pe address, active bool) {
	if !cur.IsCurrent() || cur.Previous().Address() != admin {
		panic("structural_adapter: admin required")
	}
	if !pe.IsValid() {
		panic("structural_adapter: invalid PE address")
	}
	if active {
		licensedEngineers.Set(pe.String(), true)
	} else {
		licensedEngineers.Remove(pe.String())
	}
}

// CertifyEdge runs pure taintmath structural validation and posts an interrealm attestation to taintdag.
func CertifyEdge(
	cur realm,
	nodeID string,
	parentID string,
	parentEpoch uint64,
	childDigest string,
	parentVecCSV string,
	childVecCSV string,
	priorKN int64,
	stampNote string,
) taintmath.EvalResult {
	if !cur.IsCurrent() {
		panic("structural_adapter: invalid realm frame")
	}
	caller := cur.Previous().Address()
	raw := licensedEngineers.Get(caller.String())
	if raw == nil || !raw.(bool) {
		panic("structural_adapter: caller is not a registered structural engineer")
	}

	parentVec, okP := taintcodec.ParseInt64CSV(parentVecCSV)
	childVec, okC := taintcodec.ParseInt64CSV(childVecCSV)
	if !okP || !okC {
		panic("structural_adapter: malformed csv parameter vector")
	}

	res := taintmath.EvaluateEdge(taintmath.DisciplineStructural, parentVec, childVec, priorKN, 0)
	if !res.Pass {
		panic("structural_adapter: physical check failed: " + res.Code)
	}

	taintdag.SubmitEdgeAttestation(cross(cur), nodeID, parentID, parentEpoch, childDigest, stampNote)
	return res
}

func Render(_ string) string {
	return "# Structural Constraint Adapter\n\nLicensed structural certifier realm for TaintDAG edges.\n"
}
