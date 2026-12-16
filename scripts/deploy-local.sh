#!/usr/bin/env bash
set -euo pipefail

RPC_URL="${GNO_RPC_URL:-http://127.0.0.1:26657}"
CHAIN_ID="${GNO_CHAIN_ID:-dev}"
KEY_NAME="${GNO_KEY_NAME:-test1}"
NS="${GNO_NAMESPACE:-g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5}"
SKIP_TESTS="${SKIP_TESTS:-0}"

if [ "${SKIP_TESTS}" != "1" ]; then
  echo "Verifying all Gno tests before local deployment..."
  gno test -v ./gno/p/... ./gno/r/...
else
  echo "SKIP_TESTS=1: Skipping test suite to conserve memory."
fi

deploy_pkg() {
  local pkg_path="$1"
  local pkg_dir="$2"
  echo "Deploying ${pkg_path} from ${pkg_dir}..."
  printf "\n" | gnokey maketx addpkg \
    -pkgpath "${pkg_path}" \
    -pkgdir "${pkg_dir}" \
    -gas-fee 1000000ugnot \
    -gas-wanted 30000000 \
    -max-deposit 10000000ugnot \
    -chainid "${CHAIN_ID}" \
    -remote "${RPC_URL}" \
    -insecure-password-stdin \
    -broadcast \
    "${KEY_NAME}" || true
}

deploy_pkg "gno.land/p/${NS}/taintdag/taintmath/v0" "./gno/p/taintmath"
deploy_pkg "gno.land/p/${NS}/taintdag/taintcodec/v0" "./gno/p/taintcodec"
deploy_pkg "gno.land/r/${NS}/taintdag/taintdag/v0" "./gno/r/taintdag"
deploy_pkg "gno.land/r/${NS}/taintdag/taintescrow/v0" "./gno/r/taintescrow"
deploy_pkg "gno.land/r/${NS}/taintdag/adapters/structural/v0" "./gno/r/adapters/structural"
deploy_pkg "gno.land/r/${NS}/taintdag/adapters/mep/v0" "./gno/r/adapters/mep"

printf "\n" | gnokey maketx call \
  -pkgpath "gno.land/r/${NS}/taintdag/taintdag/v0" \
  -func "SetAdapterAuthorized" \
  -args "gno.land/r/${NS}/taintdag/adapters/structural/v0" \
  -args "true" \
  -gas-fee 1000000ugnot -gas-wanted 20000000 \
  -chainid "${CHAIN_ID}" -remote "${RPC_URL}" \
  -insecure-password-stdin \
  -broadcast "${KEY_NAME}" || true

printf "\n" | gnokey maketx call \
  -pkgpath "gno.land/r/${NS}/taintdag/taintdag/v0" \
  -func "SetAdapterAuthorized" \
  -args "gno.land/r/${NS}/taintdag/adapters/mep/v0" \
  -args "true" \
  -gas-fee 1000000ugnot -gas-wanted 20000000 \
  -chainid "${CHAIN_ID}" -remote "${RPC_URL}" \
  -insecure-password-stdin \
  -broadcast "${KEY_NAME}" || true

echo "Local deployment and adapter registration complete."
