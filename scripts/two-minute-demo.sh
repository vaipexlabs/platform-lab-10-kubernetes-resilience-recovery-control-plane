#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
REPOSITORY_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

# shellcheck source=../versions.env
source "${REPOSITORY_ROOT}/versions.env"

echo "Vaipex Kubernetes Resilience & Recovery Control Plane"
echo "======================================================"
echo
echo "1/4 Validate the recovery contract and live control plane"
"${SCRIPT_DIR}/validate-repository.sh"
"${SCRIPT_DIR}/minio-status.sh" >/dev/null
"${SCRIPT_DIR}/velero-status.sh" >/dev/null
"${SCRIPT_DIR}/validate-workload.sh"

echo
echo "2/4 Prove that an unavailable backup is rejected"
"${SCRIPT_DIR}/demonstrate-rejection.sh"

echo
echo "3/4 Back up, destroy, restore, and validate the stateful service"
"${SCRIPT_DIR}/run-recovery-exercise.sh"

echo
echo "4/4 Show the recovery evidence"
latest_backup="$(<"${REPOSITORY_ROOT}/${RECOVERY_EVIDENCE_DIRECTORY}/latest-backup")"
jq . "${REPOSITORY_ROOT}/${RECOVERY_EVIDENCE_DIRECTORY}/exercise-${latest_backup}.json"

echo
echo "PASS: recoverability was demonstrated with integrity and objective evidence."
