# Shared helper library for ai-admin-lite wrappers (POSIX sh).
# Installed to /usr/local/sbin/ai-allowed/common.sh (root-owned, mode 0644,
# non-executable so it cannot be executed directly via sudo).

# Immediately re-exec the calling wrapper with a strict env -i allowlist.
# Inside a sourced file, "$0" and "$@" refer to the calling wrapper script.
if [ "${_AI_ADMIN_LITE_CLEAN:-}" != "1" ]; then
  exec /usr/bin/env -i -- \
    _AI_ADMIN_LITE_CLEAN=1 \
    _AI_ADMIN_LITE_CALLER="${SUDO_USER:-}" \
    PATH="/usr/sbin:/usr/bin:/sbin:/bin:/usr/local/sbin:/usr/local/bin" \
    HOME="/root" \
    USER="root" \
    LOGNAME="root" \
    LANG="C" \
    LC_ALL="C" \
    PAGER="/bin/cat" \
    LESSSECURE="1" \
    SYSTEMD_PAGER="" \
    SYSTEMD_PAGERSECURE="1" \
    "$0" "$@"
fi

# Always run from a known-good working directory so caller CWD cannot affect
# relative paths or tools that read config files from ".".
cd / || exit 1

OS="$(uname -s)"

die() {
  msg="$1"
  code="${2:-2}"
  printf '%s\n' "${msg}" >&2
  exit "${code}"
}

find_exec() {
  shift # first arg is label for errors
  for p in "$@"; do
    if [ -x "${p}" ]; then
      printf '%s\n' "${p}"
      return 0
    fi
  done
  return 1
}

resolve_path() {
  target="$1"
  realpath -e -- "${target}" 2>/dev/null || realpath -- "${target}" 2>/dev/null || true
}

validate_regex() {
  case "$1" in
    *'
'*) return 1 ;;
  esac
  printf '%s' "$1" | grep -Eq "$2"
}

validate_username() {
  user="$1"
  caller="$2"
  validate_regex "${user}" '^[a-zA-Z0-9_][a-zA-Z0-9._-]*$' || die "${caller}: invalid username: ${user}" 2
}

get_user_home() {
  user="$1"
  caller="$2"
  home="$(/usr/bin/getent passwd -- "${user}" | cut -d: -f6 || true)"
  if [ -z "${home}" ] || [ ! -d "${home}" ]; then
    die "${caller}: home directory not found for user: ${user}" 1
  fi
  printf '%s\n' "${home}"
}

require_linux() {
  caller="$1"
  label="$2"
  bin="${3:-}"
  if [ "${OS}" != "Linux" ]; then
    die "${caller}: unsupported on ${OS} (${label} only)" 1
  fi
  if [ -n "${bin}" ] && [ ! -x "${bin}" ]; then
    die "${caller}: required binary not found: ${bin}" 1
  fi
}

exec_cat() {
  cat_bin="$(find_exec cat /usr/bin/cat /bin/cat)" || die "cat not found" 1
  exec "${cat_bin}" -- "$1"
}

exec_ls_la() {
  ls_bin="$(find_exec ls /usr/bin/ls /bin/ls)" || die "ls not found" 1
  exec "${ls_bin}" -la -- "$1"
}

reject_unsafe_target_user() {
  user="$1"
  caller="$2"
  # Compare UIDs, not names: getent also accepts numbers ("0"), and more than
  # one account may share a UID (FreeBSD "toor").
  uid="$(/usr/bin/getent passwd -- "${user}" | cut -d: -f3 || true)"
  if [ "${user}" = "root" ] || [ "${uid}" = "0" ]; then
    die "${caller}: targeting root is not allowed" 2
  fi
  caller_uid=""
  if [ -n "${_AI_ADMIN_LITE_CALLER:-}" ]; then
    caller_uid="$(/usr/bin/getent passwd -- "${_AI_ADMIN_LITE_CALLER}" | cut -d: -f3 || true)"
  fi
  if [ -n "${uid}" ] && [ "${uid}" = "${caller_uid}" ]; then
    die "${caller}: targeting the invoking user (${user}) via sudo is not allowed" 2
  fi
}

exec_as_user() {
  user="$1"
  shift
  if [ "$(id -u)" -ne 0 ]; then
    exec "$@"
  fi
  pw_entry="$(/usr/bin/getent passwd -- "${user}" || true)"
  uid="$(printf '%s' "${pw_entry}" | cut -d: -f3)"
  gid="$(printf '%s' "${pw_entry}" | cut -d: -f4)"
  if [ -z "${uid}" ] || [ -z "${gid}" ] || [ "${uid}" = "0" ]; then
    die "refused to drop privileges to invalid or root user: ${user}" 2
  fi
  if setpriv_bin="$(find_exec setpriv /usr/bin/setpriv /bin/setpriv)"; then
    exec "${setpriv_bin}" --reuid="${uid}" --regid="${gid}" --clear-groups -- "$@"
  fi
  exec /usr/bin/su -m "${user}" -c 'exec "$@"' _ "$@"
}

exec_cat_as_user() {
  user="$1"
  file="$2"
  cat_bin="$(find_exec cat /usr/bin/cat /bin/cat)" || die "cat not found" 1
  exec_as_user "${user}" "${cat_bin}" -- "${file}"
}

exec_ls_la_as_user() {
  user="$1"
  dir="$2"
  ls_bin="$(find_exec ls /usr/bin/ls /bin/ls)" || die "ls not found" 1
  exec_as_user "${user}" "${ls_bin}" -la -- "${dir}"
}
