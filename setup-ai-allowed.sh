#!/usr/bin/env bash
set -euo pipefail

# Installs scoped, root-owned sudo wrappers from ./wrappers/ into
# /usr/local/sbin/ai-allowed/ and configures /etc/sudoers.d/ai-allowed.
#
# Usage: sudo bash ./setup-ai-allowed.sh

TARGET_USER="ai"
ALLOWED_DIR="/usr/local/sbin/ai-allowed"
SUDOERS_FILE="/etc/sudoers.d/${TARGET_USER}-allowed"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WRAPPERS_DIR="${SCRIPT_DIR}/wrappers"

if [[ "${EUID}" -ne 0 ]]; then
  echo "Error: run this script with sudo or as root." >&2
  exit 1
fi

if [[ ! -d "${WRAPPERS_DIR}" ]]; then
  echo "Error: wrappers directory not found: ${WRAPPERS_DIR}" >&2
  exit 1
fi

if ! command -v visudo >/dev/null 2>&1; then
  echo "Error: visudo is required to validate sudoers syntax." >&2
  exit 1
fi

if ! command -v realpath >/dev/null 2>&1; then
  echo "Error: realpath is required by wrappers." >&2
  exit 1
fi

# 1. Create the root-owned wrapper directory (not writable by non-root users).
install -d -o root -g root -m 0755 "${ALLOWED_DIR}"

# 2. Install every wrapper script from wrappers/.
installed=()
for src in "${WRAPPERS_DIR}"/*; do
  [[ -f "${src}" ]] || continue
  name="$(basename "${src}")"
  install -o root -g root -m 0755 "${src}" "${ALLOWED_DIR}/${name}"
  installed+=("${name}")
done

if [[ ${#installed[@]} -eq 0 ]]; then
  echo "Error: no wrapper files found in ${WRAPPERS_DIR}" >&2
  exit 1
fi

# 3. Write and validate the single sudoers drop-in.
TMP_SUDOERS="$(mktemp)"
trap 'rm -f "${TMP_SUDOERS}"' EXIT

cat >"${TMP_SUDOERS}" <<EOF
# Managed by setup-ai-allowed.sh
# Only root may place or modify executables in ${ALLOWED_DIR}.
${TARGET_USER} ALL=(root) NOPASSWD: ${ALLOWED_DIR}/*
EOF

visudo -cf "${TMP_SUDOERS}"
install -o root -g root -m 0440 "${TMP_SUDOERS}" "${SUDOERS_FILE}"

echo "Done."
echo "Directory: ${ALLOWED_DIR}"
echo "Sudoers:   ${SUDOERS_FILE}"
echo "Installed: ${installed[*]}"
