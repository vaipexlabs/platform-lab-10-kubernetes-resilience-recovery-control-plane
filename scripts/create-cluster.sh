#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
REPOSITORY_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

# shellcheck source=../versions.env
source "${REPOSITORY_ROOT}/versions.env"

"${SCRIPT_DIR}/preflight.sh"

if kind get clusters | grep -Fxq "${CLUSTER_NAME}"; then
  echo "Cluster ${CLUSTER_NAME} already exists; leaving it unchanged."
else
  echo "Creating ${CLUSTER_NAME} with ${KIND_NODE_IMAGE}..."
  kind create cluster \
    --config "${REPOSITORY_ROOT}/kind/cluster.yaml" \
    --image "${KIND_NODE_IMAGE}" \
    --wait 120s
fi

kubectl --context "${KUBE_CONTEXT}" wait \
  --for=condition=Ready node \
  --all \
  --timeout=120s

"${SCRIPT_DIR}/cluster-status.sh"
