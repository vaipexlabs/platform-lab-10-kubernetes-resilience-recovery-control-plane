#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
REPOSITORY_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

# shellcheck source=../versions.env
source "${REPOSITORY_ROOT}/versions.env"

cd "${REPOSITORY_ROOT}"

echo "1/4 Validate shell syntax"
bash -n "${REPOSITORY_ROOT}"/scripts/*.sh

echo "2/4 Lint shell scripts when ShellCheck is available"
if command -v shellcheck >/dev/null 2>&1; then
  shellcheck --external-sources --source-path=SCRIPTDIR \
    "${REPOSITORY_ROOT}"/scripts/*.sh
else
  echo "ShellCheck not installed; Bash syntax validation completed."
fi

echo "3/4 Parse repository YAML"
ruby -e '
  require "yaml"
  files = Dir[".github/workflows/*.{yaml,yml}", "kind/*.{yaml,yml}", "kubernetes/**/*.{yaml,yml}"].sort
  abort("No YAML files found.") if files.empty?
  files.each do |file|
    YAML.load_stream(File.read(file))
    puts "Parsed YAML: #{file}"
  end
'
ruby -rjson -e '
  Dir["recovery/*.json"].sort.each do |file|
    JSON.parse(File.read(file))
    puts "Parsed JSON: #{file}"
  end
'

echo "4/4 Verify the pinned environment contract"
if [[ "${KIND_NODE_IMAGE}" != "kindest/node:${KUBERNETES_VERSION}@sha256:"* ]]; then
  echo "KIND_NODE_IMAGE must bind KUBERNETES_VERSION to a sha256 digest." >&2
  exit 1
fi
if [[ ! "${KIND_NODE_IMAGE##*@sha256:}" =~ ^[0-9a-f]{64}$ ]]; then
  echo "KIND_NODE_IMAGE does not contain a valid sha256 digest." >&2
  exit 1
fi
if ! grep -F "name: ${CLUSTER_NAME}" "${REPOSITORY_ROOT}/kind/cluster.yaml" >/dev/null; then
  echo "kind/cluster.yaml does not match CLUSTER_NAME." >&2
  exit 1
fi
if ! grep -R -F "${MINIO_IMAGE}" "${REPOSITORY_ROOT}/kubernetes/minio" >/dev/null; then
  echo "MinIO workload does not use the pinned MINIO_IMAGE." >&2
  exit 1
fi
if ! grep -R -F "${MINIO_CLIENT_IMAGE}" "${REPOSITORY_ROOT}/kubernetes/minio" >/dev/null; then
  echo "MinIO bucket job does not use the pinned MINIO_CLIENT_IMAGE." >&2
  exit 1
fi
if [[ "${VELERO_IMAGE}" != *"${VELERO_VERSION}@sha256:"* ]]; then
  echo "VELERO_IMAGE must bind VELERO_VERSION to a sha256 digest." >&2
  exit 1
fi
if [[ ! "${VELERO_AWS_PLUGIN_IMAGE}" =~ @sha256:[0-9a-f]{64}$ ]]; then
  echo "VELERO_AWS_PLUGIN_IMAGE must be digest-qualified." >&2
  exit 1
fi
if ! grep -R -F "${WORKLOAD_IMAGE}" "${REPOSITORY_ROOT}/kubernetes/workload" >/dev/null; then
  echo "Reference workload does not use the pinned WORKLOAD_IMAGE." >&2
  exit 1
fi
expected_seed_checksum="$(jq -r '.seed_data_sha256' "${REPOSITORY_ROOT}/recovery/objectives.json")"
actual_seed_checksum="$(shasum -a 256 "${REPOSITORY_ROOT}/recovery/seed-data.json" | awk '{print $1}')"
if [[ "${actual_seed_checksum}" != "${expected_seed_checksum}" ]]; then
  echo "Seed data does not match the declared integrity checksum." >&2
  exit 1
fi
for script in "${REPOSITORY_ROOT}"/scripts/*.sh; do
  if [[ ! -x "${script}" ]]; then
    echo "Script is not executable: ${script}" >&2
    exit 1
  fi
done

echo "Repository validation passed."
