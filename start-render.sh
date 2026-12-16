#!/usr/bin/env bash
set -eo pipefail

export GNOROOT="${GNOROOT:-/opt/gno}"
export PATH="/go/bin:/root/.gno/bin:${PATH}"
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

echo "=== [2/5] Waiting for gnodev RPC on 127.0.0.1:26657 ==="
MAX_WAIT=60
COUNT=0
until (echo > /dev/tcp/127.0.0.1/26657) 2>/dev/null; do
  sleep 1
  COUNT=$((COUNT + 1))
  if [ "$COUNT" -ge "$MAX_WAIT" ]; then
    echo "ERROR: gnodev RPC did not become ready within ${MAX_WAIT}s"
    exit 1
  fi
done
echo "gnodev is healthy and accepting RPC transactions."

echo "=== [3/5] Setting up dev test1 keybase ==="
if ! gnokey list 2>/dev/null | grep -q "test1"; then
  printf "source bonus chronic canvas draft south burst lottery vacant surface solve popular case indicate oppose farm nothing bullet exhibit title speed wink action roast\n\n\n" | gnokey add test1 --recover --insecure-password-stdin 2>/dev/null || true
fi

echo "=== [4/5] Deploying Gno realms and seeding multi-trade DAG ==="
# SKIP_TESTS=1 avoids OOM on Render 512MB RAM free tier
SKIP_TESTS=1 bash ./scripts/deploy-local.sh
bash ./scripts/seed-local.sh

echo "=== [5/5] Launching Next.js Web Studio on port ${PORT} ==="
cd /app/web
exec npx next start -p "${PORT}" -H 0.0.0.0
