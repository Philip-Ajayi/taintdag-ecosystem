#!/usr/bin/env bash
set -euo pipefail

# Deploys the full TaintDAG package & realm dependency DAG onto Gno.land Testnet (onyx-1).
# Prerequisites:
#   1. Run ./scripts/set-namespace.sh <your-g1-address> (or registered namereg)
#   2. Fund your key via https://faucet.gno.land
#   3. Export GNO_KEY_NAME=<your-key-name> and GNO_NAMESPACE=<your-g1-address>
RPC_URL="${GNO_RPC_URL:-https://rpc.onyx.testnets.gno.land:443}"
CHAIN_ID="${GNO_CHAIN_ID:-onyx-1}"
KEY_NAME="${GNO_KEY_NAME:?Set GNO_KEY_NAME to your gnokey key name}"
NS="${GNO_NAMESPACE:?Set GNO_NAMESPACE to your g1 address or registered namespace}"

echo "Running full Gno unit and adversarial tests..."
gno test -v ./gno/p/... ./gno/r/...

add_pkg() {
  local pkg_path="$1"
  local pkg_dir="$2"
  echo "Publishing ${pkg_path} to ${CHAIN_ID} (${RPC_URL})..."
  gnokey maketx addpkg \
    -pkgpath "${pkg_path}" \
    -pkgdir "${pkg_dir}" \
    -gas-fee 1000000ugnot \
    -gas-wanted 12000000 \
    -chainid "${CHAIN_ID}" \
    -remote "${RPC_URL}" \
    -broadcast \
    "${KEY_NAME}"
}

add_pkg "gno.land/p/${NS}/taintdag/taintmath/v0" "./gno/p/taintmath"
add_pkg "gno.land/p/${NS}/taintdag/taintcodec/v0" "./gno/p/taintcodec"
add_pkg "gno.land/r/${NS}/taintdag/taintdag/v0" "./gno/r/taintdag"
add_pkg "gno.land/r/${NS}/taintdag/taintescrow/v0" "./gno/r/taintescrow"
add_pkg "gno.land/r/${NS}/taintdag/adapters/structural/v0" "./gno/r/adapters/structural"
add_pkg "gno.land/r/${NS}/taintdag/adapters/mep/v0" "./gno/r/adapters/mep"

gnokey maketx call \
  -pkgpath "gno.land/r/${NS}/taintdag/taintdag/v0" \
  -func "SetAdapterAuthorized" \
  -args "gno.land/r/${NS}/taintdag/adapters/structural/v0" \
  -args "true" \
  -gas-fee 100000ugnot -gas-wanted 2000000 \
  -chainid "${CHAIN_ID}" -remote "${RPC_URL}" -broadcast "${KEY_NAME}"

gnokey maketx call \
  -pkgpath "gno.land/r/${NS}/taintdag/taintdag/v0" \
  -func "SetAdapterAuthorized" \
  -args "gno.land/r/${NS}/taintdag/adapters/mep/v0" \
  -args "true" \
  -gas-fee 100000ugnot -gas-wanted 2000000 \
  -chainid "${CHAIN_ID}" -remote "${RPC_URL}" -broadcast "${KEY_NAME}"

echo "Deployed TaintDAG ecosystem to ${CHAIN_ID} under namespace ${NS}."
