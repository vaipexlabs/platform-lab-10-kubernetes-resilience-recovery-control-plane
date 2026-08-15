#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)"
REPOSITORY_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

# shellcheck source=../versions.env
source "${REPOSITORY_ROOT}/versions.env"

VELERO_BINARY="${REPOSITORY_ROOT}/.tools/velero"
if [[ -x "${VELERO_BINARY}" ]] && [[ "$("${VELERO_BINARY}" version --client-only 2>/dev/null | awk '/Version:/ {print $2}')" == "${VELERO_VERSION}" ]]; then
  echo "Velero CLI ${VELERO_VERSION} is already available."
  exit 0
fi

case "$(uname -s)" in
  Darwin) operating_system="darwin" ;;
  Linux) operating_system="linux" ;;
  *) echo "Unsupported operating system: $(uname -s)" >&2; exit 1 ;;
esac

case "$(uname -m)" in
  arm64|aarch64) architecture="arm64" ;;
  x86_64|amd64) architecture="amd64" ;;
  *) echo "Unsupported architecture: $(uname -m)" >&2; exit 1 ;;
esac

case "${operating_system}-${architecture}" in
  darwin-amd64) expected_checksum="c19ceb2d4b62ad6433e5f63d1bb6855c059c079eb109a081c1830443e36e33e9" ;;
  darwin-arm64) expected_checksum="87e67e35550b8514bc1830d2632c6746ecf98c83400ee7ebad0948b81835d409" ;;
  linux-amd64) expected_checksum="a4e273de70ea2d9555fee7568742ae175fc8746fdb464139edb428cc3abd9705" ;;
  linux-arm64) expected_checksum="453053b79330f307e2eac492915125258292c67c5595acdb3eae87c2b0b86e48" ;;
esac

archive_name="velero-${VELERO_VERSION}-${operating_system}-${architecture}.tar.gz"
download_url="https://github.com/velero-io/velero/releases/download/${VELERO_VERSION}/${archive_name}"
temporary_directory="$(mktemp -d)"
trap 'rm -rf "${temporary_directory}"' EXIT

echo "Downloading Velero CLI ${VELERO_VERSION} for ${operating_system}-${architecture}..."
curl --fail --location --silent --show-error \
  --output "${temporary_directory}/${archive_name}" \
  "${download_url}"

actual_checksum="$(shasum -a 256 "${temporary_directory}/${archive_name}" | awk '{print $1}')"
if [[ "${actual_checksum}" != "${expected_checksum}" ]]; then
  echo "Velero CLI checksum verification failed." >&2
  exit 1
fi

tar -xzf "${temporary_directory}/${archive_name}" -C "${temporary_directory}"
mkdir -p "${REPOSITORY_ROOT}/.tools"
install -m 0755 \
  "${temporary_directory}/velero-${VELERO_VERSION}-${operating_system}-${architecture}/velero" \
  "${VELERO_BINARY}"

echo "Installed verified Velero CLI ${VELERO_VERSION} at ${VELERO_BINARY}."
