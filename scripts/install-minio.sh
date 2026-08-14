#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
REPOSITORY_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

# shellcheck source=../versions.env
source "${REPOSITORY_ROOT}/versions.env"

if [[ ! -f "${REPOSITORY_ROOT}/.env" ]]; then
  echo "Missing .env. Run: cp .env.example .env" >&2
  exit 1
fi

# shellcheck source=/dev/null
source "${REPOSITORY_ROOT}/.env"

if [[ -z "${MINIO_ROOT_USER:-}" || -z "${MINIO_ROOT_PASSWORD:-}" ]]; then
  echo "MINIO_ROOT_USER and MINIO_ROOT_PASSWORD must be set in .env." >&2
  exit 1
fi
if [[ "${MINIO_ROOT_PASSWORD}" == *replace-with* || ${#MINIO_ROOT_PASSWORD} -lt 12 ]]; then
  echo "Replace the example MinIO password with at least 12 characters." >&2
  exit 1
fi

if ! kind get clusters | grep -Fxq "${CLUSTER_NAME}"; then
  echo "Cluster ${CLUSTER_NAME} does not exist. Run ./scripts/create-cluster.sh first." >&2
  exit 1
fi

kubectl --context "${KUBE_CONTEXT}" apply \
  -f "${REPOSITORY_ROOT}/kubernetes/minio/namespace.yaml"

kubectl --context "${KUBE_CONTEXT}" -n "${MINIO_NAMESPACE}" create secret generic minio-credentials \
  --from-literal=MINIO_ROOT_USER="${MINIO_ROOT_USER}" \
  --from-literal=MINIO_ROOT_PASSWORD="${MINIO_ROOT_PASSWORD}" \
  --dry-run=client \
  -o yaml | kubectl --context "${KUBE_CONTEXT}" apply -f -

kubectl --context "${KUBE_CONTEXT}" apply \
  -f "${REPOSITORY_ROOT}/kubernetes/minio/service.yaml" \
  -f "${REPOSITORY_ROOT}/kubernetes/minio/statefulset.yaml"
kubectl --context "${KUBE_CONTEXT}" -n "${MINIO_NAMESPACE}" rollout status \
  statefulset/minio --timeout=180s

kubectl --context "${KUBE_CONTEXT}" -n "${MINIO_NAMESPACE}" delete job minio-create-bucket \
  --ignore-not-found
kubectl --context "${KUBE_CONTEXT}" apply \
  -f "${REPOSITORY_ROOT}/kubernetes/minio/create-bucket-job.yaml"
kubectl --context "${KUBE_CONTEXT}" -n "${MINIO_NAMESPACE}" wait \
  --for=condition=Complete job/minio-create-bucket --timeout=120s

"${SCRIPT_DIR}/minio-status.sh"
