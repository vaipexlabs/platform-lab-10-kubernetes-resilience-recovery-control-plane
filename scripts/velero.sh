#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
REPOSITORY_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

# shellcheck source=../versions.env
source "${REPOSITORY_ROOT}/versions.env"

"${SCRIPT_DIR}/download-velero.sh" >/dev/null
exec "${REPOSITORY_ROOT}/.tools/velero" --kubecontext "${KUBE_CONTEXT}" "$@"
