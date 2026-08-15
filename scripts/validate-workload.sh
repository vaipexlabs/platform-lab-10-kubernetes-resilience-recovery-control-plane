#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
REPOSITORY_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

# shellcheck source=../versions.env
source "${REPOSITORY_ROOT}/versions.env"

kubectl --context "${KUBE_CONTEXT}" -n "${BACKUP_NAMESPACE}" rollout status \
  deployment/"${WORKLOAD_NAME}" --timeout=120s

pod_name="$(kubectl --context "${KUBE_CONTEXT}" -n "${BACKUP_NAMESPACE}" get pod \
  -l app.kubernetes.io/name="${WORKLOAD_NAME}" \
  -o jsonpath='{.items[0].metadata.name}')"
expected_checksum="$(jq -r '.seed_data_sha256' "${REPOSITORY_ROOT}/recovery/objectives.json")"
actual_checksum="$(kubectl --context "${KUBE_CONTEXT}" -n "${BACKUP_NAMESPACE}" \
  exec "${pod_name}" -c service -- sha256sum /data/orders.json | awk '{print $1}')"

if [[ "${actual_checksum}" != "${expected_checksum}" ]]; then
  echo "Data integrity check failed." >&2
  echo "Expected: ${expected_checksum}" >&2
  echo "Actual:   ${actual_checksum}" >&2
  exit 1
fi

kubectl --context "${KUBE_CONTEXT}" -n "${BACKUP_NAMESPACE}" exec "${pod_name}" -c service -- \
  python -c 'import json; data=json.load(open("/data/orders.json")); assert data["integrity_marker"] == "vaipex-recovery-contract-v1"; assert len(data["orders"]) == 3'
kubectl --context "${KUBE_CONTEXT}" -n "${BACKUP_NAMESPACE}" exec "${pod_name}" -c service -- \
  python -c 'import json, urllib.request; data=json.load(urllib.request.urlopen("http://127.0.0.1:8080/orders.json")); assert len(data["orders"]) == 3'

recovery_point="$(kubectl --context "${KUBE_CONTEXT}" -n "${BACKUP_NAMESPACE}" \
  exec "${pod_name}" -c service -- cat /data/recovery-point.txt | tr -d '\r\n')"
if [[ ! "${recovery_point}" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z$ ]]; then
  echo "Invalid recovery point timestamp: ${recovery_point}" >&2
  exit 1
fi

echo "Reference workload is healthy."
echo "Data checksum: ${actual_checksum}"
echo "Recovery point: ${recovery_point}"
