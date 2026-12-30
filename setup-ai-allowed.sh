#!/bin/sh
set -eu

# Installs scoped, root-owned sudo wrappers from ./wrappers/ and the shared
# helper library (lib/common.sh) into /usr/local/sbin/ai-allowed/, and
# configures sudoers. Supports Linux (Fedora) and FreeBSD.
#
# Usage: sudo sh ./setup-ai-allowed.sh

TARGET_USER="${TARGET_USER:-ai}"
OS="$(uname -s)"
ALLOWED_DIR="/usr/local/sbin/ai-allowed"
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
install -d -o root -g "${ROOT_GROUP}" -m 0750 "${SUDOERS_DIR}"

# 2. Install shared helper library (non-executable, mode 0644).
install -o root -g "${ROOT_GROUP}" -m 0644 "${LIB_SRC}" "${ALLOWED_DIR}/common.sh"

# 3. Prune stale wrappers and install every wrapper script from wrappers/.
for existing in "${ALLOWED_DIR}"/*; do
  [ -e "${existing}" ] || continue
  existing_name="$(basename "${existing}")"
  if [ "${existing_name}" != "common.sh" ] && [ ! -f "${WRAPPERS_DIR}/${existing_name}" ]; then
    rm -f "${existing}"
  fi
done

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

# 4. Write and validate the single sudoers drop-in with explicit per-wrapper rules.
TMP_SUDOERS="$(mktemp)"
trap 'rm -f "${TMP_SUDOERS}"' EXIT

{
  printf '# Managed by setup-ai-allowed.sh (%s)\n' "${OS}"
  printf '# Only root may place or modify executables in %s.\n' "${ALLOWED_DIR}"
  printf 'Defaults:%s env_reset\n' "${TARGET_USER}"
  printf 'Defaults:%s secure_path="/usr/sbin:/usr/bin:/sbin:/bin:/usr/local/sbin:/usr/local/bin"\n' "${TARGET_USER}"
  for name in ${installed}; do
    case "${name}" in
      poweroff|reboot|stage-updates|upgrade-packages)
        printf '%s ALL=(root) NOPASSWD: %s/%s ""\n' "${TARGET_USER}" "${ALLOWED_DIR}" "${name}"
        ;;
      *)
        printf '%s ALL=(root) NOPASSWD: %s/%s\n' "${TARGET_USER}" "${ALLOWED_DIR}" "${name}"
        ;;
    esac
  done
} >"${TMP_SUDOERS}"

visudo -cf "${TMP_SUDOERS}"
install -o root -g "${ROOT_GROUP}" -m 0440 "${TMP_SUDOERS}" "${SUDOERS_FILE}"

echo "Done (${OS})."
echo "Directory: ${ALLOWED_DIR}"
echo "Library:   ${ALLOWED_DIR}/common.sh"
echo "Sudoers:   ${SUDOERS_FILE}"
echo "Installed: ${installed}"
