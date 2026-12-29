#!/bin/sh
set -eu

# Installs scoped, root-owned sudo wrappers from ./wrappers/ into
# /usr/local/sbin/ai-allowed/, the shared helper library into
# /usr/local/lib/ai-admin-lite/common.sh, and configures sudoers.
# Supports Linux (Fedora) and FreeBSD.
#
# Usage: sudo sh ./setup-ai-allowed.sh

TARGET_USER="${TARGET_USER:-ai}"
OS="$(uname -s)"
ALLOWED_DIR="/usr/local/sbin/ai-allowed"
LIB_DIR="/usr/local/lib/ai-admin-lite"
SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
WRAPPERS_DIR="${SCRIPT_DIR}/wrappers"
LIB_SRC="${SCRIPT_DIR}/lib/common.sh"

case "${OS}" in
  Linux)
    ROOT_GROUP="root"
    SUDOERS_DIR="/etc/sudoers.d"
    ;;
  FreeBSD)
    ROOT_GROUP="wheel"
    SUDOERS_DIR="/usr/local/etc/sudoers.d"
    ;;
  *)
    echo "Error: unsupported OS: ${OS}" >&2
    exit 1
    ;;
esac

SUDOERS_FILE="${SUDOERS_DIR}/${TARGET_USER}-allowed"

if [ "$(id -u)" -ne 0 ]; then
  echo "Error: run this script with sudo or as root." >&2
  exit 1
fi

if [ ! -d "${WRAPPERS_DIR}" ]; then
  echo "Error: wrappers directory not found: ${WRAPPERS_DIR}" >&2
  exit 1
fi

if [ ! -f "${LIB_SRC}" ]; then
  echo "Error: shared library not found: ${LIB_SRC}" >&2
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

# 1. Create root-owned directories (not writable by non-root users).
install -d -o root -g "${ROOT_GROUP}" -m 0755 "${ALLOWED_DIR}"
install -d -o root -g "${ROOT_GROUP}" -m 0755 "${LIB_DIR}"
install -d -o root -g "${ROOT_GROUP}" -m 0750 "${SUDOERS_DIR}"

# 2. Install shared helper library (outside ai-allowed/).
install -o root -g "${ROOT_GROUP}" -m 0644 "${LIB_SRC}" "${LIB_DIR}/common.sh"

# 3. Install every wrapper script from wrappers/.
installed=""
for src in "${WRAPPERS_DIR}"/*; do
  [ -f "${src}" ] || continue
  name="$(basename "${src}")"
  install -o root -g "${ROOT_GROUP}" -m 0755 "${src}" "${ALLOWED_DIR}/${name}"
  if [ -z "${installed}" ]; then
    installed="${name}"
  else
    installed="${installed} ${name}"
  fi
done

if [ -z "${installed}" ]; then
  echo "Error: no wrapper files found in ${WRAPPERS_DIR}" >&2
  exit 1
fi

# 4. Write and validate the single sudoers drop-in.
TMP_SUDOERS="$(mktemp)"
trap 'rm -f "${TMP_SUDOERS}"' EXIT

cat >"${TMP_SUDOERS}" <<EOF
# Managed by setup-ai-allowed.sh (${OS})
# Only root may place or modify executables in ${ALLOWED_DIR}.
Defaults:${TARGET_USER} env_reset
Defaults:${TARGET_USER} secure_path="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"
${TARGET_USER} ALL=(root) NOPASSWD: ${ALLOWED_DIR}/*
EOF

visudo -cf "${TMP_SUDOERS}"
install -o root -g "${ROOT_GROUP}" -m 0440 "${TMP_SUDOERS}" "${SUDOERS_FILE}"

echo "Done (${OS})."
echo "Library:   ${LIB_DIR}/common.sh"
echo "Directory: ${ALLOWED_DIR}"
echo "Sudoers:   ${SUDOERS_FILE}"
echo "Installed: ${installed}"
