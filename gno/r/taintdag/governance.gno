package taintdag

import (
	"chain"
	"chain/runtime"
	"strings"
)

func init(cur realm) {
	coordinator = cur.Previous().Address()
}

func assertCurrent(cur realm) {
	if !cur.IsCurrent() {
		panic("taintdag: invalid realm frame")
	}
}

func requireCoordinator(cur realm) address {
	assertCurrent(cur)
	caller := cur.Previous().Address()
	if !coordinator.IsValid() || caller != coordinator {
		panic("taintdag: caller is not project coordinator")
	}
	return caller
}

// BootstrapCoordinator initializes the project coordinator once when init(cur realm) had no
// deployer address (such as when taintdag is imported under `gno test`). On-chain deployments
// always populate coordinator in init(cur realm), so this permanently aborts on-chain.
func BootstrapCoordinator(cur realm) {
	assertCurrent(cur)
	if coordinator.IsValid() {
		panic("taintdag: coordinator already initialized")
	}
	if !cur.Previous().IsUserCall() {
		panic("taintdag: bootstrap requires direct user caller")
	}
	caller := cur.Previous().Address()
	if !caller.IsValid() {
		panic("taintdag: invalid bootstrap coordinator address")
	}
	coordinator = caller
	chain.Emit(EventCoordinatorTransferred, "from", "", "to", coordinator.String())
}

// ProposeCoordinator starts a two-step governance handoff so mistyped addresses cannot brick the project.
func ProposeCoordinator(cur realm, candidate address) {
	requireCoordinator(cur)
	if !candidate.IsValid() {
		panic("taintdag: invalid coordinator candidate address")
	}
	pendingCoordinator = candidate
}

// AcceptCoordinator finalizes the two-step coordinator handoff.
func AcceptCoordinator(cur realm) {
	assertCurrent(cur)
	caller := cur.Previous().Address()
	if !pendingCoordinator.IsValid() || caller != pendingCoordinator {
		panic("taintdag: caller is not pending coordinator")
	}
	prev := coordinator
	coordinator = pendingCoordinator
	pendingCoordinator = ""
	chain.Emit(EventCoordinatorTransferred, "from", prev.String(), "to", coordinator.String())
}

// SetAdapterAuthorized whitelists or revokes an external constraint-adapter realm PkgPath.
func SetAdapterAuthorized(cur realm, adapterPkgPath string, allowed bool) {
	requireCoordinator(cur)
	trimmed := strings.TrimSpace(adapterPkgPath)
	if !strings.HasPrefix(trimmed, "gno.land/r/") {
		panic("taintdag: adapter path must begin with gno.land/r/")
	}
	if allowed {
		authorizedAdapters.Set(trimmed, true)
	} else {
		authorizedAdapters.Remove(trimmed)
	}
	val := "false"
	if allowed {
		val = "true"
	}
	chain.Emit(EventAdapterUpdated, "adapter", trimmed, "allowed", val)
}

// IsAdapterAuthorized returns whether a realm path is whitelisted as an edge certifier.
func IsAdapterAuthorized(adapterPkgPath string) bool {
	raw := authorizedAdapters.Get(adapterPkgPath)
	if raw == nil {
		return false
	}
	ok, valid := raw.(bool)
	return valid && ok
}

// Coordinator returns the active project coordinator address.
func Coordinator() address {
	return coordinator
}

// PendingCoordinator returns the proposed coordinator awaiting acceptance, if any.
func PendingCoordinator() address {
	return pendingCoordinator
}

func currentHeight() int64 {
	return runtime.ChainHeight()
}
