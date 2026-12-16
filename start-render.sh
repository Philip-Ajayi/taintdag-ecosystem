#!/usr/bin/env bash
set -eo pipefail

export GNOROOT="${GNOROOT:-/opt/gno}"
export PATH="/root/.gno/bin:${PATH}"
export NODE_OPTIONS="--max-old-space-size=256"

PORT="${PORT:-3000}"
RPC_URL="http://127.0.0.1:26657"

echo "=== [1/5] Starting gnodev background blockchain (GNOROOT: ${GNOROOT}) ==="
gnodev &
GNODEV_PID=$!

cleanup() {
  echo "Terminating gnodev (PID: ${GNODEV_PID})..."
  kill -TERM "${GNODEV_PID}" 2>/dev/null || true
}
trap cleanup EXIT INT TERM

echo "=== [2/5] Waiting for gnodev RPC and internal proxy to be fully ready ==="
MAX_WAIT=60
COUNT=0
until curl -fsS "${RPC_URL}/status" >/dev/null 2>&1; do
  sleep 1
  COUNT=$((COUNT + 1))
  if [ "$COUNT" -ge "$MAX_WAIT" ]; then
    echo "ERROR: gnodev RPC /status did not become ready within ${MAX_WAIT}s"
    exit 1
  fi
done

sleep 2
echo "gnodev is healthy and actively serving RPC requests."

echo "=== [3/5] Setting up dev test1 keybase ==="
if ! gnokey list 2>/dev/null | grep -q "test1"; then
  if [ -n "${GNO_TEST1_MNEMONIC:-}" ]; then
    printf '%s\n\n\n' "${GNO_TEST1_MNEMONIC}" | gnokey add test1 --recover --insecure-password-stdin 2>/dev/null || true
  else
    echo "GNO_TEST1_MNEMONIC is unset; skipping automatic test1 key recovery."
  fi
fi

echo "=== [4/5] Authorizing adapters and seeding multi-trade DAG ==="
bash ./scripts/deploy-local.sh || true
bash ./scripts/seed-local.sh || true

echo "=== [5/5] Launching Next.js Web Studio on port ${PORT} ==="
cd /app/web
exec npx next start -p "${PORT}" -H 0.0.0.0
