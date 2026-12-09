#!/usr/bin/env bash
set -euo pipefail

RPC_URL="${GNO_RPC_URL:-https://rpc.onyx.testnets.gno.land:443}"
NS="${GNO_NAMESPACE:-g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5}"

audit_one() {
  local remote_path="$1"
  local local_file="$2"
  echo "Auditing ${remote_path} against ${local_file}..."
  (cd cli && go run ./cmd/taintctl audit -rpc "${RPC_URL}" -pkgfile "${remote_path}" -local "../${local_file}")
}

audit_one "gno.land/p/${NS}/taintdag/taintmath/v0/structural.gno" "gno/p/taintmath/structural.gno"
audit_one "gno.land/p/${NS}/taintdag/taintmath/v0/mep.gno" "gno/p/taintmath/mep.gno"
audit_one "gno.land/p/${NS}/taintdag/taintmath/v0/electrical.gno" "gno/p/taintmath/electrical.gno"
audit_one "gno.land/r/${NS}/taintdag/taintdag/v0/verify.gno" "gno/r/taintdag/verify.gno"
audit_one "gno.land/r/${NS}/taintdag/taintescrow/v0/escrow.gno" "gno/r/taintescrow/escrow.gno"
