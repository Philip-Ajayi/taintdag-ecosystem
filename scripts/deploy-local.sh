#!/usr/bin/env bash
set -euo pipefail

# Runs against local gnodev using the standard deterministic dev accounts:
# test1 (g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5) -> coordinator
# test2 (g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj) -> structural/MEP PE & subcontractor
RPC_URL="${GNO_RPC_URL:-http://127.0.0.1:26657}"
CHAIN_ID="${GNO_CHAIN_ID:-dev}"
KEY_NAME="${GNO_KEY_NAME:-test1}"
NS="${GNO_NAMESPACE:-g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5}"

echo "Verifying all Gno tests before local deployment..."
gno test -v ./gno/p/... ./gno/r/...

deploy_pkg() {
  local pkg_path="$1"
  local pkg_dir="$2"
  echo "Deploying ${pkg_path} from ${pkg_dir}..."
  gnokey maketx addpkg \
    -pkgpath "${pkg_path}" \
    -pkgdir "${pkg_dir}" \
    -gas-fee 1000000ugnot \
    -gas-wanted 10000000 \
    -chainid "${CHAIN_ID}" \
    -remote "${RPC_URL}" \
    -broadcast \
    "${KEY_NAME}"
}

deploy_pkg "gno.land/p/${NS}/taintdag/taintmath/v0" "./gno/p/taintmath"
deploy_pkg "gno.land/p/${NS}/taintdag/taintcodec/v0" "./gno/p/taintcodec"
deploy_pkg "gno.land/r/${NS}/taintdag/taintdag/v0" "./gno/r/taintdag"
deploy_pkg "gno.land/r/${NS}/taintdag/taintescrow/v0" "./gno/r/taintescrow"
deploy_pkg "gno.land/r/${NS}/taintdag/adapters/structural/v0" "./gno/r/adapters/structural"
deploy_pkg "gno.land/r/${NS}/taintdag/adapters/mep/v0" "./gno/r/adapters/mep"

echo "Authorizing adapters on r/taintdag..."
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

echo "Local deployment and adapter registration complete."
