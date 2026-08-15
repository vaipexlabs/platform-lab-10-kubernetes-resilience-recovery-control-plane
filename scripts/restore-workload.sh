#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
REPOSITORY_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

# shellcheck source=../versions.env
source "${REPOSITORY_ROOT}/versions.env"

backup_name="${1:-}"
if [[ -z "${backup_name}" ]]; then
  echo "Usage: ./scripts/restore-workload.sh BACKUP_NAME" >&2
  exit 1
fi

if ! backup_phase="$(kubectl --context "${KUBE_CONTEXT}" -n "${VELERO_NAMESPACE}" \
  get backup "${backup_name}" -o jsonpath='{.status.phase}' 2>/dev/null)"; then
  echo "REJECTED: backup ${backup_name} does not exist." >&2
  exit 1
fi
if [[ "${backup_phase}" != "Completed" ]]; then
  echo "REJECTED: backup ${backup_name} is ${backup_phase:-not complete}; restore requires Completed." >&2
  exit 1
fi

# The local lab has no dynamic provisioner for its supported local volume type.
# Recreate empty replacement capacity before Velero restores the PVC and data.
docker exec "${KIND_NODE_NAME}" mkdir -p "${LOCAL_VOLUME_PATH}"
docker exec "${KIND_NODE_NAME}" chown 1000:1000 "${LOCAL_VOLUME_PATH}"
kubectl --context "${KUBE_CONTEXT}" apply \
  -f "${REPOSITORY_ROOT}/kubernetes/workload/persistent-volume.yaml"

restore_name="${backup_name}-restore"
if kubectl --context "${KUBE_CONTEXT}" -n "${VELERO_NAMESPACE}" get restore \
  "${restore_name}" >/dev/null 2>&1; then
  echo "Restore ${restore_name} already exists; delete it or choose another backup." >&2
  exit 1
fi

"${SCRIPT_DIR}/velero.sh" restore create "${restore_name}" \
  --from-backup "${backup_name}" \
  --wait

restore_phase="$(kubectl --context "${KUBE_CONTEXT}" -n "${VELERO_NAMESPACE}" \
  get restore "${restore_name}" -o jsonpath='{.status.phase}')"
if [[ "${restore_phase}" != "Completed" ]]; then
  echo "Restore ${restore_name} finished in phase ${restore_phase}." >&2
  "${SCRIPT_DIR}/velero.sh" restore describe "${restore_name}" --details >&2
  exit 1
fi

"${SCRIPT_DIR}/validate-workload.sh"
echo "Restore ${restore_name} completed and passed integrity validation."
