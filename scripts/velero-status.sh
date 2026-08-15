#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
REPOSITORY_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

# shellcheck source=../versions.env
source "${REPOSITORY_ROOT}/versions.env"

kubectl --context "${KUBE_CONTEXT}" -n "${VELERO_NAMESPACE}" rollout status \
  deployment/velero --timeout=60s
kubectl --context "${KUBE_CONTEXT}" -n "${VELERO_NAMESPACE}" rollout status \
  daemonset/node-agent --timeout=60s
kubectl --context "${KUBE_CONTEXT}" -n "${VELERO_NAMESPACE}" wait \
  --for=jsonpath='{.status.phase}'=Available \
  backupstoragelocation/default --timeout=90s

backup_location_phase="$(kubectl --context "${KUBE_CONTEXT}" -n "${VELERO_NAMESPACE}" \
  get backupstoragelocation/default -o jsonpath='{.status.phase}')"
if [[ "${backup_location_phase}" != "Available" ]]; then
  echo "Velero backup storage location is ${backup_location_phase:-not ready}." >&2
  kubectl --context "${KUBE_CONTEXT}" -n "${VELERO_NAMESPACE}" \
    describe backupstoragelocation/default >&2
  exit 1
fi

echo
kubectl --context "${KUBE_CONTEXT}" -n "${VELERO_NAMESPACE}" get \
  deployment,daemonset,pod,backupstoragelocation
echo
echo "Velero control plane is ready."
echo "Backup location: ${MINIO_BUCKET} (${backup_location_phase})"
