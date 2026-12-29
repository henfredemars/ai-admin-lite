# Shared helper library for ai-admin-lite wrappers (POSIX sh).
# Installed to /usr/local/lib/ai-admin-lite/common.sh (root-owned, mode 0644).
# Intentionally located outside /usr/local/sbin/ai-allowed/ so it is not
# directly runnable via sudo.

# Immediately re-exec the calling wrapper with a strict env -i allowlist.
# Inside a sourced file, "$0" and "$@" refer to the calling wrapper script.
if [ "${_AI_ADMIN_LITE_CLEAN:-}" != "1" ]; then
  exec /usr/bin/env -i \
    _AI_ADMIN_LITE_CLEAN=1 \
    PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" \
    HOME="/root" \
    USER="root" \
    LOGNAME="root" \
    LANG="C" \
    LC_ALL="C" \
    "$0" "$@"
fi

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
  realpath -e -- "${target}" 2>/dev/null || realpath "${target}" 2>/dev/null || true
}

validate_regex() {
  printf '%s' "$1" | grep -Eq "$2"
}

validate_username() {
  user="$1"
  caller="$2"
  validate_regex "${user}" '^[a-zA-Z0-9._-]+$' || die "${caller}: invalid username: ${user}" 2
}

get_user_home() {
  user="$1"
  caller="$2"
  home="$(/usr/bin/getent passwd "${user}" | cut -d: -f6 || true)"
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
