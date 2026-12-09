package structural

import (
	"strings"
	"testing"

	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
)

func TestUnauthorizedEngineerRejected(cur realm, t *testing.T) {
	stranger := testutils.TestAddress("stranger")
	testing.SetRealm(testing.NewUserRealm(stranger))

	uassert.AbortsContains(t, cur, "not a registered structural engineer", func() {
		CertifyEdge(
			cross(cur),
			"B1",
			"S1",
			1,
			strings.Repeat("a", 64),
			[]int64{350, 1200, 200, 40},
			[]int64{200, 300, 35, 15000},
			0,
			"test",
		)
	})
}
