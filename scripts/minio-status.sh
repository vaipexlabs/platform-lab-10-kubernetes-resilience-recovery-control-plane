#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
REPOSITORY_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

# shellcheck source=../versions.env
source "${REPOSITORY_ROOT}/versions.env"

kubectl --context "${KUBE_CONTEXT}" -n "${MINIO_NAMESPACE}" rollout status \
  statefulset/minio --timeout=30s
kubectl --context "${KUBE_CONTEXT}" -n "${MINIO_NAMESPACE}" wait \
  --for=condition=Complete job/minio-create-bucket --timeout=30s

echo
kubectl --context "${KUBE_CONTEXT}" -n "${MINIO_NAMESPACE}" get \
  statefulset,pod,persistentvolumeclaim,service,job
echo
kubectl --context "${KUBE_CONTEXT}" -n "${MINIO_NAMESPACE}" logs \
  job/minio-create-bucket
echo
echo "MinIO backup repository is ready."
echo "Bucket: ${MINIO_BUCKET} (versioning enabled)"
