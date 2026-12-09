package mep

import (
	"strings"
	"testing"

	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
)

func TestUnauthorizedMEPCertifierRejected(cur realm, t *testing.T) {
	stranger := testutils.TestAddress("stranger")
	testing.SetRealm(testing.NewUserRealm(stranger))

	uassert.AbortsContains(t, cur, "not an authorized MEP certifier", func() {
		CertifyHydronicEdge(
			cross(cur),
			"AHU",
			"HDR",
			1,
			strings.Repeat("b", 64),
			[]int64{900, 40000, 500},
			[]int64{250, 20000, 120},
			0,
			0,
			"test",
		)
	})
}
