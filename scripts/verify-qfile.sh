#!/usr/bin/env bash
set -euo pipefail

RPC_URL="${GNO_RPC_URL:-https://rpc.onyx.testnets.gno.land:443}"
NS="${GNO_NAMESPACE:-g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5}"

check_file() {
  local remote_path="$1"
  local local_file="$2"
  echo "Auditing ${remote_path} against ${local_file}..."
  local remote_sha local_sha
  remote_sha=$(gnokey query -remote "${RPC_URL}" "vm/qfile" -data "${remote_path}" | tail -n +3 | sha256sum | awk '{print $1}')
  local_sha=$(sha256sum "${local_file}" | awk '{print $1}')
  if [[ "${remote_sha}" != "${local_sha}" ]]; then
    echo "MISMATCH on ${remote_path}: on-chain=${remote_sha} local=${local_sha}"
    exit 1
  fi
  echo "VERIFIED ${remote_path} sha256=${remote_sha}"
}

check_file "gno.land/p/${NS}/taintdag/taintmath/v0/structural.gno" "./gno/p/taintmath/structural.gno"
check_file "gno.land/p/${NS}/taintdag/taintmath/v0/mep.gno" "./gno/p/taintmath/mep.gno"
check_file "gno.land/p/${NS}/taintdag/taintmath/v0/electrical.gno" "./gno/p/taintmath/electrical.gno"
check_file "gno.land/r/${NS}/taintdag/taintdag/v0/verify.gno" "./gno/r/taintdag/verify.gno"
check_file "gno.land/r/${NS}/taintdag/taintescrow/v0/escrow.gno" "./gno/r/taintescrow/escrow.gno"
