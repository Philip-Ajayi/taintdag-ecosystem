#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 ]]; then
  echo "Usage: $0 <your-g1-address-or-registered-namespace>"
  exit 1
fi

TARGET_NS="$1"
DEFAULT_NS="g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5"

find gno cli scripts web -type f \( -name "*.toml" -o -name "*.gno" -o -name "*.go" -o -name "*.sh" -o -name "*.ts" -o -name "*.tsx" \) -print0 \
  | xargs -0 sed -i.bak "s|${DEFAULT_NS}|${TARGET_NS}|g"

if [[ -f docker-compose.yml ]]; then
  sed -i.bak "s|${DEFAULT_NS}|${TARGET_NS}|g" docker-compose.yml
fi

find . -name "*.bak" -delete
echo "Updated deployer namespace across repository and docker-compose.yml to: ${TARGET_NS}"
