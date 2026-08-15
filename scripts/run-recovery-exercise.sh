#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
REPOSITORY_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

# shellcheck source=../versions.env
source "${REPOSITORY_ROOT}/versions.env"

target_rto_seconds="$(jq -r '.target_rto_seconds' "${REPOSITORY_ROOT}/recovery/objectives.json")"
target_rpo_seconds="$(jq -r '.target_rpo_seconds' "${REPOSITORY_ROOT}/recovery/objectives.json")"

"${SCRIPT_DIR}/backup-workload.sh"
backup_name="$(<"${REPOSITORY_ROOT}/${RECOVERY_EVIDENCE_DIRECTORY}/latest-backup")"

failure_started_at="$(date -u +'%Y-%m-%dT%H:%M:%SZ')"
failure_started_epoch="$(date +%s)"
echo "Simulating bounded namespace loss at ${failure_started_at}..."
kubectl --context "${KUBE_CONTEXT}" delete namespace "${BACKUP_NAMESPACE}" --wait=false
kubectl --context "${KUBE_CONTEXT}" wait --for=delete \
  namespace/"${BACKUP_NAMESPACE}" --timeout=300s
if kubectl --context "${KUBE_CONTEXT}" get namespace "${BACKUP_NAMESPACE}" >/dev/null 2>&1; then
  echo "Failure simulation did not remove ${BACKUP_NAMESPACE}." >&2
  exit 1
fi
kubectl --context "${KUBE_CONTEXT}" delete persistentvolume recovery-demo-data \
  --wait=true --timeout=60s
docker exec "${KIND_NODE_NAME}" rm -rf "${LOCAL_VOLUME_PATH}"
docker exec "${KIND_NODE_NAME}" mkdir -p "${LOCAL_VOLUME_PATH}"
docker exec "${KIND_NODE_NAME}" chown 1000:1000 "${LOCAL_VOLUME_PATH}"

"${SCRIPT_DIR}/restore-workload.sh" "${backup_name}"
recovered_at="$(date -u +'%Y-%m-%dT%H:%M:%SZ')"
recovered_epoch="$(date +%s)"
actual_rto_seconds="$((recovered_epoch - failure_started_epoch))"

pod_name="$(kubectl --context "${KUBE_CONTEXT}" -n "${BACKUP_NAMESPACE}" get pod \
  -l app.kubernetes.io/name="${WORKLOAD_NAME}" \
  -o jsonpath='{.items[0].metadata.name}')"
recovery_point="$(kubectl --context "${KUBE_CONTEXT}" -n "${BACKUP_NAMESPACE}" \
  exec "${pod_name}" -c service -- cat /data/recovery-point.txt | tr -d '\r\n')"
recovery_point_epoch="$(jq -nr --arg timestamp "${recovery_point}" '$timestamp | fromdateiso8601')"
actual_rpo_seconds="$((failure_started_epoch - recovery_point_epoch))"
if [[ "${actual_rpo_seconds}" -lt 0 ]]; then
  actual_rpo_seconds=0
fi

rto_met=false
rpo_met=false
[[ "${actual_rto_seconds}" -le "${target_rto_seconds}" ]] && rto_met=true
[[ "${actual_rpo_seconds}" -le "${target_rpo_seconds}" ]] && rpo_met=true
overall_result="failed"
if [[ "${rto_met}" == true && "${rpo_met}" == true ]]; then
  overall_result="passed"
fi

mkdir -p "${REPOSITORY_ROOT}/${RECOVERY_EVIDENCE_DIRECTORY}"
evidence_file="${REPOSITORY_ROOT}/${RECOVERY_EVIDENCE_DIRECTORY}/exercise-${backup_name}.json"
jq -n \
  --arg backup_name "${backup_name}" \
  --arg failure_started_at "${failure_started_at}" \
  --arg recovered_at "${recovered_at}" \
  --arg recovery_point "${recovery_point}" \
  --arg result "${overall_result}" \
  --argjson target_rto_seconds "${target_rto_seconds}" \
  --argjson actual_rto_seconds "${actual_rto_seconds}" \
  --argjson rto_met "${rto_met}" \
  --argjson target_rpo_seconds "${target_rpo_seconds}" \
  --argjson actual_rpo_seconds "${actual_rpo_seconds}" \
  --argjson rpo_met "${rpo_met}" \
  '{schema_version:"1", result:$result, backup_name:$backup_name, failure_started_at:$failure_started_at, recovered_at:$recovered_at, recovery_point:$recovery_point, rto:{target_seconds:$target_rto_seconds,actual_seconds:$actual_rto_seconds,met:$rto_met}, rpo:{target_seconds:$target_rpo_seconds,actual_seconds:$actual_rpo_seconds,met:$rpo_met}}' \
  >"${evidence_file}"

echo
echo "Recovery exercise result: ${overall_result}"
echo "RTO: ${actual_rto_seconds}s / ${target_rto_seconds}s target (met=${rto_met})"
echo "RPO: ${actual_rpo_seconds}s / ${target_rpo_seconds}s target (met=${rpo_met})"
echo "Evidence: ${evidence_file}"

if [[ "${overall_result}" != "passed" ]]; then
  exit 1
fi
