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
  echo "MinIO credentials must be set in .env." >&2
  exit 1
fi

if ! kubectl --context "${KUBE_CONTEXT}" -n "${MINIO_NAMESPACE}" get \
  statefulset/minio >/dev/null 2>&1; then
  echo "MinIO is not installed. Run ./scripts/install-minio.sh first." >&2
  exit 1
fi

"${SCRIPT_DIR}/download-velero.sh"
kubectl --context "${KUBE_CONTEXT}" apply \
  -f "${REPOSITORY_ROOT}/kubernetes/velero/namespace.yaml"

credentials_file="$(mktemp)"
crd_manifest="$(mktemp)"
rendered_manifest="$(mktemp)"
pinned_manifest="$(mktemp)"
trap 'rm -f "${credentials_file}" "${crd_manifest}" "${rendered_manifest}" "${pinned_manifest}"' EXIT
chmod 600 "${credentials_file}"
printf '[default]\naws_access_key_id=%s\naws_secret_access_key=%s\n' \
  "${MINIO_ROOT_USER}" "${MINIO_ROOT_PASSWORD}" >"${credentials_file}"

plugin_tag_image="${VELERO_AWS_PLUGIN_IMAGE%@sha256:*}"

"${REPOSITORY_ROOT}/.tools/velero" install \
  --crds-only \
  --dry-run \
  --output yaml >"${crd_manifest}"
kubectl --context "${KUBE_CONTEXT}" apply -f "${crd_manifest}"
kubectl --context "${KUBE_CONTEXT}" wait \
  --for=condition=Established \
  --timeout=60s \
  customresourcedefinition/backuprepositories.velero.io \
  customresourcedefinition/backups.velero.io \
  customresourcedefinition/backupstoragelocations.velero.io \
  customresourcedefinition/deletebackuprequests.velero.io \
  customresourcedefinition/downloadrequests.velero.io \
  customresourcedefinition/podvolumebackups.velero.io \
  customresourcedefinition/podvolumerestores.velero.io \
  customresourcedefinition/restores.velero.io \
  customresourcedefinition/schedules.velero.io \
  customresourcedefinition/serverstatusrequests.velero.io \
  customresourcedefinition/volumesnapshotlocations.velero.io \
  customresourcedefinition/datadownloads.velero.io \
  customresourcedefinition/datauploads.velero.io

"${REPOSITORY_ROOT}/.tools/velero" install \
  --kubecontext "${KUBE_CONTEXT}" \
  --namespace "${VELERO_NAMESPACE}" \
  --provider aws \
  --plugins "${plugin_tag_image}" \
  --image "${VELERO_IMAGE}" \
  --bucket "${MINIO_BUCKET}" \
  --secret-file "${credentials_file}" \
  --backup-location-config "region=minio,s3ForcePathStyle=true,s3Url=${MINIO_S3_URL}" \
  --use-volume-snapshots=false \
  --use-node-agent \
  --privileged-node-agent \
  --default-volumes-to-fs-backup \
  --dry-run \
  --output yaml >"${rendered_manifest}"

# Velero derives an invalid init-container name from a digest-qualified plugin
# argument. Render with the compatible release tag, then pin the image before
# applying any workload to the cluster.
sed "s|${plugin_tag_image}|${VELERO_AWS_PLUGIN_IMAGE}|g" \
  "${rendered_manifest}" >"${pinned_manifest}"
if ! grep -F "image: ${VELERO_AWS_PLUGIN_IMAGE}" "${pinned_manifest}" >/dev/null; then
  echo "Failed to pin the Velero AWS plugin image in the rendered manifest." >&2
  exit 1
fi

kubectl --context "${KUBE_CONTEXT}" apply -f "${pinned_manifest}"

"${SCRIPT_DIR}/velero-status.sh"
