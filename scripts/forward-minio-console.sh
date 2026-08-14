#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
REPOSITORY_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

# shellcheck source=../versions.env
source "${REPOSITORY_ROOT}/versions.env"

echo "MinIO console: http://localhost:19001"
echo "Press Ctrl+C to stop forwarding."
kubectl --context "${KUBE_CONTEXT}" -n "${MINIO_NAMESPACE}" port-forward \
  service/minio 19001:9001
