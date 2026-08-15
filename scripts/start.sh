#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"

"${SCRIPT_DIR}/create-cluster.sh"
"${SCRIPT_DIR}/install-minio.sh"
"${SCRIPT_DIR}/install-velero.sh"
"${SCRIPT_DIR}/deploy-workload.sh"

echo
echo "Vaipex recovery lab is ready."
echo "Run: ./scripts/two-minute-demo.sh"
