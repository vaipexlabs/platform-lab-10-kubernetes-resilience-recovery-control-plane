#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
REPOSITORY_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

# shellcheck source=../versions.env
source "${REPOSITORY_ROOT}/versions.env"

backup_name="${1:-vaipex-recovery-$(date -u +'%Y%m%d%H%M%S')}"
if [[ ! "${backup_name}" =~ ^[a-z0-9]([-a-z0-9]*[a-z0-9])?$ || ${#backup_name} -gt 63 ]]; then
  echo "Invalid Kubernetes backup name: ${backup_name}" >&2
  exit 1
fi

"${SCRIPT_DIR}/velero-status.sh" >/dev/null
"${SCRIPT_DIR}/validate-workload.sh"

pod_name="$(kubectl --context "${KUBE_CONTEXT}" -n "${BACKUP_NAMESPACE}" get pod \
  -l app.kubernetes.io/name="${WORKLOAD_NAME}" \
  -o jsonpath='{.items[0].metadata.name}')"
kubectl --context "${KUBE_CONTEXT}" -n "${BACKUP_NAMESPACE}" \
  exec "${pod_name}" -c service -- \
  sh -c "date -u +'%Y-%m-%dT%H:%M:%SZ' > /data/recovery-point.txt"

echo "Creating filesystem backup ${backup_name}..."
"${SCRIPT_DIR}/velero.sh" backup create "${backup_name}" \
  --include-namespaces "${BACKUP_NAMESPACE}" \
  --default-volumes-to-fs-backup \
  --wait

backup_json="$(kubectl --context "${KUBE_CONTEXT}" -n "${VELERO_NAMESPACE}" \
  get backup "${backup_name}" -o json)"
backup_phase="$(jq -r '.status.phase // "Unknown"' <<<"${backup_json}")"
if [[ "${backup_phase}" != "Completed" ]]; then
  echo "Backup ${backup_name} finished in phase ${backup_phase}." >&2
  "${SCRIPT_DIR}/velero.sh" backup describe "${backup_name}" --details >&2
  exit 1
fi

completed_volume_backups="$(kubectl --context "${KUBE_CONTEXT}" -n "${VELERO_NAMESPACE}" \
  get podvolumebackups -l velero.io/backup-name="${backup_name}" -o json | \
  jq '[.items[] | select(.status.phase == "Completed")] | length')"
if [[ "${completed_volume_backups}" -lt 1 ]]; then
  echo "Backup ${backup_name} contains no completed filesystem volume backup." >&2
  exit 1
fi

mkdir -p "${REPOSITORY_ROOT}/${RECOVERY_EVIDENCE_DIRECTORY}"
started_at="$(jq -r '.status.startTimestamp' <<<"${backup_json}")"
completed_at="$(jq -r '.status.completionTimestamp' <<<"${backup_json}")"
jq -n \
  --arg backup_name "${backup_name}" \
  --arg namespace "${BACKUP_NAMESPACE}" \
  --arg phase "${backup_phase}" \
  --arg started_at "${started_at}" \
  --arg completed_at "${completed_at}" \
  --argjson completed_volume_backups "${completed_volume_backups}" \
  '{schema_version:"1", backup_name:$backup_name, namespace:$namespace, phase:$phase, started_at:$started_at, completed_at:$completed_at, completed_volume_backups:$completed_volume_backups}' \
  >"${REPOSITORY_ROOT}/${RECOVERY_EVIDENCE_DIRECTORY}/backup-${backup_name}.json"
printf '%s\n' "${backup_name}" \
  >"${REPOSITORY_ROOT}/${RECOVERY_EVIDENCE_DIRECTORY}/latest-backup"

echo "Backup ${backup_name} completed with ${completed_volume_backups} protected volume(s)."
