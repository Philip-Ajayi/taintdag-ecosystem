package mep

import (
	"gno.land/p/g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5/taintdag/taintcodec/v0"
	"gno.land/p/g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5/taintdag/taintmath/v0"
	"gno.land/p/nt/avl/v0"
	"gno.land/r/g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5/taintdag/taintdag/v0"
)

var (
	admin         address
	mepCertifiers avl.Tree
)

func init(cur realm) {
	admin = cur.Previous().Address()
	mepCertifiers.Set(admin.String(), true)
}

func SetCertifier(cur realm, eng address, active bool) {
	if !cur.IsCurrent() || cur.Previous().Address() != admin {
		panic("mep_adapter: admin required")
	}
	if !eng.IsValid() {
		panic("mep_adapter: invalid address")
	}
	if active {
		mepCertifiers.Set(eng.String(), true)
	} else {
		mepCertifiers.Remove(eng.String())
	}
}

func CertifyHydronicEdge(
	cur realm,
	nodeID string,
	parentID string,
	parentEpoch uint64,
	childDigest string,
	parentVecCSV string,
	childVecCSV string,
	priorFlowLPM int64,
	priorThermalKW int64,
	stampNote string,
) taintmath.EvalResult {
	if !cur.IsCurrent() {
		panic("mep_adapter: invalid realm frame")
	}
	caller := cur.Previous().Address()
	raw := mepCertifiers.Get(caller.String())
	if raw == nil || !raw.(bool) {
		panic("mep_adapter: caller is not an authorized MEP certifier")
	}

	parentVec, okP := taintcodec.ParseInt64CSV(parentVecCSV)
	childVec, okC := taintcodec.ParseInt64CSV(childVecCSV)
	if !okP || !okC {
		panic("mep_adapter: malformed CSV parameter vector")
	}

	res := taintmath.EvaluateEdge(taintmath.DisciplineMEP, parentVec, childVec, priorFlowLPM, priorThermalKW)
	if !res.Pass {
		panic("mep_adapter: hydronic check failed: " + res.Code)
	}

	taintdag.SubmitEdgeAttestation(cross(cur), nodeID, parentID, parentEpoch, childDigest, stampNote)
	return res
}

func Render(_ string) string {
	return "# MEP Constraint Adapter\n\nHydronic & thermal certifier realm for TaintDAG edges.\n"
}
