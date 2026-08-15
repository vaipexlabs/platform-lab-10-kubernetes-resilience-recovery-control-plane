#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
REPOSITORY_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

# shellcheck source=../versions.env
source "${REPOSITORY_ROOT}/versions.env"

docker exec "${KIND_NODE_NAME}" mkdir -p "${LOCAL_VOLUME_PATH}"
docker exec "${KIND_NODE_NAME}" chown 1000:1000 "${LOCAL_VOLUME_PATH}"

kubectl --context "${KUBE_CONTEXT}" apply \
  -f "${REPOSITORY_ROOT}/kubernetes/workload/namespace.yaml" \
  -f "${REPOSITORY_ROOT}/kubernetes/workload/persistent-volume.yaml" \
  -f "${REPOSITORY_ROOT}/kubernetes/workload/persistent-volume-claim.yaml" \
  -f "${REPOSITORY_ROOT}/kubernetes/workload/deployment.yaml" \
  -f "${REPOSITORY_ROOT}/kubernetes/workload/service.yaml"
kubectl --context "${KUBE_CONTEXT}" -n "${BACKUP_NAMESPACE}" rollout status \
  deployment/"${WORKLOAD_NAME}" --timeout=120s

pod_name="$(kubectl --context "${KUBE_CONTEXT}" -n "${BACKUP_NAMESPACE}" get pod \
  -l app.kubernetes.io/name="${WORKLOAD_NAME}" \
  -o jsonpath='{.items[0].metadata.name}')"

seed_data_base64="$(base64 <"${REPOSITORY_ROOT}/recovery/seed-data.json" | tr -d '\r\n')"
kubectl --context "${KUBE_CONTEXT}" -n "${BACKUP_NAMESPACE}" \
  exec "${pod_name}" -c service -- \
  python -c 'import base64, sys; open("/data/orders.json", "wb").write(base64.b64decode(sys.argv[1]))' \
  "${seed_data_base64}"
kubectl --context "${KUBE_CONTEXT}" -n "${BACKUP_NAMESPACE}" \
  exec "${pod_name}" -c service -- \
  sh -c "date -u +'%Y-%m-%dT%H:%M:%SZ' > /data/recovery-point.txt"

"${SCRIPT_DIR}/validate-workload.sh"
