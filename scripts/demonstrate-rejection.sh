#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"

invalid_backup="untrusted-backup-does-not-exist"
temporary_output="$(mktemp)"
trap 'rm -f "${temporary_output}"' EXIT

echo "Attempting restore from an invalid backup: ${invalid_backup}"
if "${SCRIPT_DIR}/restore-workload.sh" "${invalid_backup}" >"${temporary_output}" 2>&1; then
  echo "FAIL: invalid backup was accepted." >&2
  exit 1
fi

cat "${temporary_output}"
if ! grep -F "REJECTED:" "${temporary_output}" >/dev/null; then
  echo "FAIL: restore failed without the expected control decision." >&2
  exit 1
fi

echo "PASS: the recovery control plane rejected an unavailable backup."
