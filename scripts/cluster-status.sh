#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
REPOSITORY_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

# shellcheck source=../versions.env
source "${REPOSITORY_ROOT}/versions.env"

for required_command in jq kind kubectl; do
  if ! command -v "${required_command}" >/dev/null 2>&1; then
    echo "Required command not found: ${required_command}" >&2
    exit 1
  fi
done

if ! kind get clusters | grep -Fxq "${CLUSTER_NAME}"; then
  echo "Cluster ${CLUSTER_NAME} does not exist." >&2
  echo "Create it with ./scripts/create-cluster.sh" >&2
  exit 1
fi

if ! kubectl config get-contexts "${KUBE_CONTEXT}" --no-headers >/dev/null 2>&1; then
  echo "Expected kubectl context not found: ${KUBE_CONTEXT}" >&2
  exit 1
fi

echo "Vaipex recovery environment"
echo "==========================="
echo "Cluster: ${CLUSTER_NAME}"
echo "Context: ${KUBE_CONTEXT}"
echo
kubectl --context "${KUBE_CONTEXT}" get nodes \
  -L vaipex.io/recovery-lab \
  -o wide

not_ready_nodes="$(kubectl --context "${KUBE_CONTEXT}" get nodes -o json | jq -r '
  .items[]
  | select(([.status.conditions[] | select(.type == "Ready")][0].status) != "True")
  | .metadata.name
')"
if [[ -n "${not_ready_nodes}" ]]; then
  echo "Nodes not Ready:" >&2
  echo "${not_ready_nodes}" >&2
  exit 1
fi

echo
echo "Status: ready"
