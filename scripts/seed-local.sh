#!/usr/bin/env bash
set -euo pipefail

RPC_URL="${GNO_RPC_URL:-http://127.0.0.1:26657}"
CHAIN_ID="${GNO_CHAIN_ID:-dev}"
NS="${GNO_NAMESPACE:-g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5}"
COORD_KEY="${GNO_KEY_NAME:-test1}"
PE_ADDR="${GNO_PE_ADDR:-g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5}"
SUB_ADDR="${GNO_SUB_ADDR:-g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj}"
ARBITER_ADDR="${GNO_ARBITER_ADDR:-g1vh7kdkq62s5g8z9e5v43q8t8t03h3q7r7n82s8}"
DAG_PKG="gno.land/r/${NS}/taintdag/taintdag/v0"
ESCROW_PKG="gno.land/r/${NS}/taintdag/taintescrow/v0"

call_tx() {
  local key="$1"
  local pkg="$2"
  local fn="$3"
  local send_coin="$4"
  shift 4
  local cmd=(gnokey maketx call -pkgpath "${pkg}" -func "${fn}" -gas-fee 100000ugnot -gas-wanted 3000000 -chainid "${CHAIN_ID}" -remote "${RPC_URL}" -broadcast)
  if [[ -n "${send_coin}" ]]; then
    cmd+=(-send "${send_coin}")
  fi
  for a in "$@"; do
    cmd+=(-args "${a}")
  done
  cmd+=("${key}")
  "${cmd[@]}"
}

D_SLAB="7b2f9e2c1a4d50819c7b6a1f94d3b620e5b4120c3d98e4c809f7d6e5a3b2c1d4"
D_BEAM="8c4a1b3d5e7f90214a6c8e0b2d4f6a8c0e2b4d6f8a0c2e4b6d8f0a2c4e6b8d0f"
D_CHILLER="9d5b2c4e6f8013579bdf02468ace13579bdf02468ace13579bdf02468ace1357"

echo "Seeding multi-trade DAG work packages..."
call_tx "${COORD_KEY}" "${DAG_PKG}" "RegisterNode" "" "ROOT_SLAB" "Level 40 Roof Transfer Slab" "STRUCTURAL" "2O2Fr\$t4X79901" "${PE_ADDR}" "${SUB_ADDR}" "${D_SLAB}" "" "350,1200,200,40"
call_tx "${COORD_KEY}" "${DAG_PKG}" "RegisterNode" "" "MAIN_SWG" "Main 480V Penthouse Switchgear" "ELECTRICAL" "2O2Fr\$t4X79902" "${PE_ADDR}" "${SUB_ADDR}" "${D_BEAM}" "" "800,65,480,300"
call_tx "${COORD_KEY}" "${DAG_PKG}" "RegisterNode" "" "GIRDER_G12" "North Transfer Girder G12" "STRUCTURAL" "2O2Fr\$t4X79903" "${PE_ADDR}" "${SUB_ADDR}" "${D_BEAM}" "" "350,1200,200,40"
call_tx "${COORD_KEY}" "${DAG_PKG}" "RegisterNode" "" "CHILLER_P1" "Magnetic Bearing Chiller P1" "MEP" "2O2Fr\$t4X79904" "${PE_ADDR}" "${SUB_ADDR}" "${D_CHILLER}" "" "1000,45000,500"

call_tx "${COORD_KEY}" "${DAG_PKG}" "AddDependency" "" "GIRDER_G12" "ROOT_SLAB" "STRUCTURAL" "" "240,300,35,15000"
call_tx "${COORD_KEY}" "${DAG_PKG}" "AddDependency" "" "CHILLER_P1" "ROOT_SLAB" "STRUCTURAL" "" "180,300,35,15000"
call_tx "${COORD_KEY}" "${DAG_PKG}" "AddDependency" "" "CHILLER_P1" "MAIN_SWG" "ELECTRICAL" "" "300,40,480,200"

call_tx "${COORD_KEY}" "${DAG_PKG}" "ApproveRootNode" "" "ROOT_SLAB"
call_tx "${COORD_KEY}" "${DAG_PKG}" "ApproveRootNode" "" "MAIN_SWG"
call_tx "${COORD_KEY}" "${DAG_PKG}" "VerifyAndAdvance" "" "GIRDER_G12" "false" "true"
call_tx "${COORD_KEY}" "${DAG_PKG}" "VerifyAndAdvance" "" "CHILLER_P1" "false" "true"

echo "Creating initial milestone escrow for CHILLER_P1 (2,500,000 ugnot)..."
call_tx "${COORD_KEY}" "${ESCROW_PKG}" "CreateDrawEscrow" "2500000ugnot" "CHILLER_P1" "${ARBITER_ADDR}" "10000"

echo "Seed complete. Query snapshot:"
gnokey query vm/qeval -remote "${RPC_URL}" -data "${DAG_PKG}.GetSnapshotJSON(1, 25)"
