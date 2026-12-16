#!/usr/bin/env bash
set -euo pipefail

RPC_URL="${GNO_RPC_URL:-http://127.0.0.1:26657}"
CHAIN_ID="${GNO_CHAIN_ID:-dev}"
KEY_NAME="${GNO_KEY_NAME:-test1}"
NS="${GNO_NAMESPACE:-g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5}"
COORD="${GNO_COORD_ADDR:-g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5}"
SUB_ADDR="${GNO_SUB_ADDR:-g1us8428u2a5satrlxzagqqa5m6vmuze025anjlj}"
ARB_ADDR="${GNO_ARBITER_ADDR:-g1vh7krmmzfua5xjmkatvmx09z37w34lsvd2mxa5}"

DIG_SLAB="747f0a69e4a183f52ecbd8f420f8b3714d31c0a3a18f21e8800e2c36b4a13022"
DIG_SWG="5d1e8b34e5d3a776097a29bfcf82aa72b4e5a1088ff6f99f3376a325c542ca81"
DIG_CH="3f21a1d89833a44089a1f3107f62c8fa3cb0913d76985f891cd9755a5dcbb341"

call_dag() {
  printf "\n" | gnokey maketx call \
    -pkgpath "gno.land/r/${NS}/taintdag/taintdag/v0" \
    "$@" \
    -gas-fee 100000ugnot -gas-wanted 20000000 \
    -chainid "${CHAIN_ID}" -remote "${RPC_URL}" \
    -insecure-password-stdin \
    -broadcast "${KEY_NAME}" || true
}

echo "Seeding Work Nodes..."
call_dag -func RegisterNode \
  -args "ROOT_SLAB" -args "Roof Transfer Slab Podium" -args "STRUCTURAL" -args '2O2Fr$t4X79901' \
  -args "${COORD}" -args "${SUB_ADDR}" -args "${DIG_SLAB}" -args "" -args "350,1200,200,40"

call_dag -func RegisterNode \
  -args "MAIN_SWG" -args "Main 480V Distribution Switchgear" -args "ELECTRICAL" -args '3B9Km$q1P88210' \
  -args "${COORD}" -args "${SUB_ADDR}" -args "${DIG_SWG}" -args "" -args "800,65,480,300"

call_dag -func RegisterNode \
  -args "CH_HDR" -args "Primary Chilled Water Header" -args "MEP" -args '1Z8Lp$w2M44109' \
  -args "${COORD}" -args "${SUB_ADDR}" -args "${DIG_CH}" -args "" -args "1200,45000,600"

call_dag -func RegisterNode \
  -args "ROOF_CHILLER" -args "Penthouse Chiller Unit #1" -args "MEP" -args '4N7Rt$x5K11042' \
  -args "${COORD}" -args "${SUB_ADDR}" -args "${DIG_CH}" -args "vault://chiller-1.enc" -args "600,32000,320"

echo "Linking dependencies..."
call_dag -func AddDependency -args "ROOF_CHILLER" -args "ROOT_SLAB" -args "STRUCTURAL" -args "" -args "240,300,35,15000"
call_dag -func AddDependency -args "ROOF_CHILLER" -args "MAIN_SWG" -args "ELECTRICAL" -args "" -args "300,40,480,200"
call_dag -func AddDependency -args "ROOF_CHILLER" -args "CH_HDR" -args "MEP" -args "" -args "450,30000,250"

echo "Approving root packages..."
call_dag -func ApproveRootNode -args "ROOT_SLAB"
call_dag -func ApproveRootNode -args "MAIN_SWG"
call_dag -func ApproveRootNode -args "CH_HDR"
call_dag -func VerifyAndAdvance -args "ROOF_CHILLER" -args "false" -args "true"

echo "Funding surety milestone escrow..."
printf "\n" | gnokey maketx call \
  -pkgpath "gno.land/r/${NS}/taintdag/taintescrow/v0" \
  -func "CreateDrawEscrow" \
  -args "ROOF_CHILLER" -args "${ARB_ADDR}" -args "2500" \
  -send "2500000ugnot" \
  -gas-fee 100000ugnot -gas-wanted 20000000 \
  -chainid "${CHAIN_ID}" -remote "${RPC_URL}" \
  -insecure-password-stdin \
  -broadcast "${KEY_NAME}" || true

echo "Multi-trade DAG seeding complete."
