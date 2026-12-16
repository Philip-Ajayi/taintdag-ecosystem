#!/usr/bin/env bash
set -euo pipefail

RPC_URL="${GNO_RPC_URL:-http://127.0.0.1:26657}"
CHAIN_ID="${GNO_CHAIN_ID:-dev}"
KEY_NAME="${GNO_KEY_NAME:-test1}"
NS="${GNO_NAMESPACE:-g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5}"

echo "Authorizing structural and MEP adapters on gnodev..."

printf "\n" | gnokey maketx call \
  -pkgpath "gno.land/r/${NS}/taintdag/taintdag/v0" \
  -func "SetAdapterAuthorized" \
  -args "gno.land/r/${NS}/taintdag/adapters/structural/v0" \
  -args "true" \
  -gas-fee 100000ugnot -gas-wanted 20000000 \
  -chainid "${CHAIN_ID}" -remote "${RPC_URL}" \
  -insecure-password-stdin \
  -broadcast "${KEY_NAME}" || true

printf "\n" | gnokey maketx call \
  -pkgpath "gno.land/r/${NS}/taintdag/taintdag/v0" \
  -func "SetAdapterAuthorized" \
  -args "gno.land/r/${NS}/taintdag/adapters/mep/v0" \
  -args "true" \
  -gas-fee 100000ugnot -gas-wanted 20000000 \
  -chainid "${CHAIN_ID}" -remote "${RPC_URL}" \
  -insecure-password-stdin \
  -broadcast "${KEY_NAME}" || true

echo "Adapters authorized successfully."
