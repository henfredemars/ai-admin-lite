#!/bin/sh
set -eu

# Runs inside the Podman test container as root.
# 1. Installs realistic fixtures and safe stubs for destructive/host binaries.
# 2. Runs setup-ai-allowed.sh to install wrappers + sudoers.
# 3. Executes success and denial tests as unprivileged user "ai" via sudo.

PASS=0
FAIL=0

pass() {
  PASS=$((PASS + 1))
  printf '  [PASS] %s\n' "$1"
}

fail() {
  FAIL=$((FAIL + 1))
  printf '  [FAIL] %s\n' "$1" >&2
}

as_ai() {
  su -s /bin/sh ai -c "$1"
}

expect_ok() {
  desc="$1"
  cmd="$2"
  pattern="${3:-}"
  if out="$(as_ai "${cmd}" 2>&1)"; then
    if [ -n "${pattern}" ] && ! printf '%s' "${out}" | grep -Eq "${pattern}"; then
      fail "${desc} (output did not match /${pattern}/): ${out}"
    else
      pass "${desc}"
    fi
  else
    fail "${desc} (unexpected non-zero exit): ${out}"
  fi
}

expect_fail() {
  desc="$1"
  cmd="$2"
  if out="$(as_ai "${cmd}" 2>&1)"; then
    fail "${desc} (expected failure, but succeeded): ${out}"
  else
    pass "${desc}"
  fi
}

echo "==> Setting up test users, fixtures, and stubs"

id ai >/dev/null 2>&1 || useradd -m -s /bin/sh ai
id alice >/dev/null 2>&1 || useradd -m -s /bin/sh alice

# Root-only log file (mode 0600) and symlink escape attempt.
printf 'root-only log line\n' > /var/log/test-app.log
chmod 0600 /var/log/test-app.log
ln -sfn /etc/shadow /var/log/escape-shadow

# Another user's private home dir, secret file, and SSH keys (public vs private).
mkdir -p /home/alice/.ssh /home/ai/.ssh
printf 'alice secret outside ssh\n' > /home/alice/secret.txt
printf 'ssh-ed25519 AAAA ai@host\n' > /home/ai/.ssh/id_ed25519.pub
chown -R ai:ai /home/ai/.ssh
printf 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAITestKey alice@host\n' > /home/alice/.ssh/id_ed25519.pub
printf 'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAuthKey admin@host\n' > /home/alice/.ssh/authorized_keys
printf 'PRIVATE KEY MATERIAL\n' > /home/alice/.ssh/id_ed25519
ln -sfn /home/alice/.ssh/id_ed25519 /home/alice/.ssh/fake.pub
ln -sfn /etc/shadow /home/alice/.ssh/shadow.pub
chmod 0700 /home/alice /home/alice/.ssh
chmod 0600 /home/alice/.ssh/id_ed25519 /home/alice/.ssh/authorized_keys
chown -R alice:alice /home/alice

# Non-secret config files present in Debian slim.
touch /etc/fstab /etc/hostname /etc/nsswitch.conf /etc/sysctl.conf /etc/crontab
mkdir -p /etc/ssh /etc/selinux /etc/dnf /etc/systemd /etc/NetworkManager
printf 'PermitRootLogin no\n' > /etc/ssh/sshd_config
printf 'KEY=supersecret\n' > /etc/ssh/ssh_host_rsa_key
chmod 0600 /etc/ssh/ssh_host_rsa_key

# Root-only sshd drop-in, and resolv.conf linked the way systemd-resolved does it.
mkdir -p /etc/ssh/sshd_config.d /run/systemd/resolve
printf 'PasswordAuthentication no\n' > /etc/ssh/sshd_config.d/00-test.conf
chmod 0700 /etc/ssh/sshd_config.d
printf 'nameserver 127.0.0.53\n' > /run/systemd/resolve/stub-resolv.conf
# run-tests.sh passes --dns=none so Podman does not bind-mount over this.
ln -sfn ../run/systemd/resolve/stub-resolv.conf /etc/resolv.conf
# Public key in root's home, to prove it cannot be listed.
mkdir -p /root/.ssh
echo 'ssh-ed25519 AAAA root@host' > /root/.ssh/root.pub

# Safe stub binaries for commands that would power off, hit network, or need host devices.
make_stub() {
  path="$1"
  name="$(basename "${path}")"
  mkdir -p "$(dirname "${path}")"
  cat >"${path}" <<EOF
#!/bin/sh
echo "STUB ${name}: \$*"
EOF
  chmod 0755 "${path}"
}

make_stub /usr/sbin/dmesg
make_stub /usr/bin/systemctl
make_stub /usr/bin/pkcon
make_stub /usr/bin/flatpak
make_stub /usr/bin/fwupdmgr
make_stub /usr/bin/journalctl
make_stub /usr/bin/dnf5
make_stub /usr/bin/getenforce
make_stub /usr/bin/sestatus
make_stub /usr/bin/ausearch
make_stub /usr/bin/smartctl
make_stub /usr/bin/lsblk
make_stub /usr/bin/ss
make_stub /usr/bin/ip
make_stub /usr/bin/resolvectl
make_stub /usr/bin/firewall-cmd
make_stub /usr/bin/dmidecode
make_stub /usr/bin/sensors

echo "==> Installing wrappers via setup-ai-allowed.sh"
sh /src/setup-ai-allowed.sh

echo ""
echo "==> 1. Installation & sudoers boundary checks"
visudo -cf /etc/sudoers.d/ai-allowed >/dev/null && pass "sudoers drop-in valid" || fail "sudoers drop-in invalid"
[ "$(stat -c '%U:%G:%a' /usr/local/sbin/ai-allowed)" = "root:root:755" ] && pass "allowed dir root:root 0755" || fail "allowed dir ownership/mode mismatch"
[ "$(stat -c '%U:%G:%a' /usr/local/sbin/ai-allowed/common.sh)" = "root:root:644" ] && pass "common.sh root:root 0644" || fail "common.sh ownership/mode mismatch"
[ "$(stat -c '%U:%G:%a' /etc/sudoers.d/ai-allowed)" = "root:root:440" ] && pass "sudoers file root:root 0440" || fail "sudoers file ownership/mode mismatch"
expect_fail "ai cannot write to allowed dir" "touch /usr/local/sbin/ai-allowed/evil"
expect_fail "ai cannot modify common.sh" "echo evil >> /usr/local/sbin/ai-allowed/common.sh"
expect_fail "common.sh is not directly executable via sudo" "sudo -n /usr/local/sbin/ai-allowed/common.sh"
expect_fail "ai cannot read root-only log directly" "cat /var/log/test-app.log"
expect_fail "ai cannot read alice ssh directly" "cat /home/alice/.ssh/authorized_keys"
expect_fail "sudo denies arbitrary command (/bin/true)" "sudo -n /bin/true"
expect_fail "sudo denies arbitrary cat /etc/shadow" "sudo -n /bin/cat /etc/shadow"

echo ""
echo "==> 2. Success flows (via sudo /usr/local/sbin/ai-allowed/*)"
expect_ok "dmesg-ro no args" "sudo -n /usr/local/sbin/ai-allowed/dmesg-ro" "STUB dmesg: --nopager"
expect_ok "dmesg-ro -H forces --nopager" "sudo -n /usr/local/sbin/ai-allowed/dmesg-ro -H" "STUB dmesg: --nopager -H"
expect_ok "dmesg-ro -T -H --nopager" "sudo -n /usr/local/sbin/ai-allowed/dmesg-ro -T -H --nopager" "STUB dmesg: --nopager -T -H --nopager"
expect_ok "read-varlog root-only file" "sudo -n /usr/local/sbin/ai-allowed/read-varlog /var/log/test-app.log" "root-only log line"
expect_ok "read-config --list" "sudo -n /usr/local/sbin/ai-allowed/read-config --list" "/etc/ssh/sshd_config"
expect_ok "read-config /etc/ssh/sshd_config" "sudo -n /usr/local/sbin/ai-allowed/read-config /etc/ssh/sshd_config" "PermitRootLogin no"
expect_ok "read-config /etc/os-release (symlink)" "sudo -n /usr/local/sbin/ai-allowed/read-config /etc/os-release" "ID="
expect_ok "read-config --list shows sshd drop-ins" "sudo -n /usr/local/sbin/ai-allowed/read-config --list" "sshd_config\.d/00-test\.conf"
expect_ok "read-config sshd drop-in" "sudo -n /usr/local/sbin/ai-allowed/read-config /etc/ssh/sshd_config.d/00-test.conf" "PasswordAuthentication no"
expect_ok "read-config resolv.conf symlinked into /run" "sudo -n /usr/local/sbin/ai-allowed/read-config /etc/resolv.conf" "127\.0\.0\.53"
expect_ok "read-ssh-pub --list alice" "sudo -n /usr/local/sbin/ai-allowed/read-ssh-pub --list alice" "id_ed25519\.pub"
expect_ok "read-ssh-pub alice id_ed25519.pub" "sudo -n /usr/local/sbin/ai-allowed/read-ssh-pub alice id_ed25519.pub" "ITestKey"
expect_ok "read-ssh-pub alice authorized_keys" "sudo -n /usr/local/sbin/ai-allowed/read-ssh-pub alice authorized_keys" "IAuthKey"
expect_ok "stage-updates invokes pkcon/flatpak/fwupdmgr" "sudo -n /usr/local/sbin/ai-allowed/stage-updates" "STUB flatpak: update --system --no-deploy --assumeyes"
expect_ok "upgrade-packages runs dnf5 upgrade" "sudo -n /usr/local/sbin/ai-allowed/upgrade-packages" "STUB dnf5: upgrade --refresh -y --no-allow-downgrade --setopt=install_weak_deps=False"
expect_ok "poweroff calls systemctl poweroff" "sudo -n /usr/local/sbin/ai-allowed/poweroff" "STUB systemctl: poweroff"
expect_ok "reboot calls systemctl reboot" "sudo -n /usr/local/sbin/ai-allowed/reboot" "STUB systemctl: reboot"
expect_ok "journalctl-ro allowed flags" "sudo -n /usr/local/sbin/ai-allowed/journalctl-ro -u sshd.service -n 10 --since yesterday -o short-iso" "STUB journalctl: --no-pager -u sshd.service -n 10 --since yesterday -o short-iso"
expect_ok "dnf-history-ro list" "sudo -n /usr/local/sbin/ai-allowed/dnf-history-ro list" "STUB dnf5: history list"
expect_ok "dnf-history-ro info 1-5" "sudo -n /usr/local/sbin/ai-allowed/dnf-history-ro info 1-5" "STUB dnf5: history info 1-5"
expect_ok "dnf-history-ro check-update" "sudo -n /usr/local/sbin/ai-allowed/dnf-history-ro check-update" "STUB dnf5: check-update"
expect_ok "dnf-history-ro offline-status" "sudo -n /usr/local/sbin/ai-allowed/dnf-history-ro offline-status" "STUB dnf5: offline status"
expect_ok "dnf-history-ro offline-log" "sudo -n /usr/local/sbin/ai-allowed/dnf-history-ro offline-log" "STUB dnf5: offline log"
expect_ok "selinux-diag status" "sudo -n /usr/local/sbin/ai-allowed/selinux-diag status" "STUB sestatus:"
expect_ok "selinux-diag avc recent" "sudo -n /usr/local/sbin/ai-allowed/selinux-diag avc recent" "STUB ausearch: -m avc -ts recent"
expect_ok "disk-health overview" "sudo -n /usr/local/sbin/ai-allowed/disk-health overview" "STUB lsblk: -f"
expect_ok "net-diag all" "sudo -n /usr/local/sbin/ai-allowed/net-diag all" "STUB firewall-cmd: --list-all"
expect_ok "net-diag sockets" "sudo -n /usr/local/sbin/ai-allowed/net-diag sockets" "STUB ss: -tulpn"
expect_ok "net-diag dns" "sudo -n /usr/local/sbin/ai-allowed/net-diag dns" "STUB resolvectl: --no-pager status"
expect_ok "hw-info all" "sudo -n /usr/local/sbin/ai-allowed/hw-info all" "STUB sensors:"
expect_ok "hw-info bios" "sudo -n /usr/local/sbin/ai-allowed/hw-info bios" "STUB dmidecode: -t bios"

echo ""
echo "==> 3. Denied / forbidden flows"
expect_fail "dmesg-ro blocks -F /etc/shadow" "sudo -n /usr/local/sbin/ai-allowed/dmesg-ro -F /etc/shadow"
expect_fail "dmesg-ro blocks -c" "sudo -n /usr/local/sbin/ai-allowed/dmesg-ro -c"
expect_fail "dmesg-ro blocks -n 1" "sudo -n /usr/local/sbin/ai-allowed/dmesg-ro -n 1"
expect_fail "read-varlog blocks /etc/shadow" "sudo -n /usr/local/sbin/ai-allowed/read-varlog /etc/shadow"
expect_fail "read-varlog blocks ../ traversal" "sudo -n /usr/local/sbin/ai-allowed/read-varlog /var/log/../etc/shadow"
expect_fail "read-varlog blocks symlink escape" "sudo -n /usr/local/sbin/ai-allowed/read-varlog /var/log/escape-shadow"
expect_fail "read-varlog blocks directory" "sudo -n /usr/local/sbin/ai-allowed/read-varlog /var/log"
expect_fail "read-varlog blocks no args" "sudo -n /usr/local/sbin/ai-allowed/read-varlog"
expect_fail "read-varlog blocks extra args" "sudo -n /usr/local/sbin/ai-allowed/read-varlog /var/log/test-app.log /etc/hosts"
expect_fail "read-config blocks /etc/shadow" "sudo -n /usr/local/sbin/ai-allowed/read-config /etc/shadow"
expect_fail "read-config blocks /etc/sudoers" "sudo -n /usr/local/sbin/ai-allowed/read-config /etc/sudoers"
expect_fail "read-config blocks ssh host key" "sudo -n /usr/local/sbin/ai-allowed/read-config /etc/ssh/ssh_host_rsa_key"
expect_fail "read-config blocks traversal" "sudo -n /usr/local/sbin/ai-allowed/read-config /etc/../etc/shadow"
expect_fail "read-config blocks newline injection" "sudo -n /usr/local/sbin/ai-allowed/read-config \"\$(printf '/etc/hosts\\n/etc/shadow')\""
expect_fail "read-ssh-pub blocks private key" "sudo -n /usr/local/sbin/ai-allowed/read-ssh-pub alice id_ed25519"
expect_fail "read-ssh-pub blocks symlink to private key" "sudo -n /usr/local/sbin/ai-allowed/read-ssh-pub alice fake.pub"
expect_fail "read-ssh-pub blocks symlink to /etc/shadow" "sudo -n /usr/local/sbin/ai-allowed/read-ssh-pub alice shadow.pub"
expect_fail "read-ssh-pub blocks traversal" "sudo -n /usr/local/sbin/ai-allowed/read-ssh-pub alice ../secret.txt"
expect_fail "read-ssh-pub blocks invalid username" "sudo -n /usr/local/sbin/ai-allowed/read-ssh-pub 'alice;id' authorized_keys"
expect_fail "read-ssh-pub blocks targeting root" "sudo -n /usr/local/sbin/ai-allowed/read-ssh-pub root authorized_keys"
expect_fail "read-ssh-pub blocks targeting invoking user (ai)" "sudo -n /usr/local/sbin/ai-allowed/read-ssh-pub ai id_ed25519.pub"
expect_fail "read-config blocks drop-in traversal" "sudo -n /usr/local/sbin/ai-allowed/read-config /etc/ssh/sshd_config.d/../ssh_host_rsa_key"
expect_fail "read-ssh-pub blocks listing root by UID" "sudo -n /usr/local/sbin/ai-allowed/read-ssh-pub --list 0"
expect_fail "read-ssh-pub blocks invoking user by UID" "sudo -n /usr/local/sbin/ai-allowed/read-ssh-pub --list \"\$(id -u)\""
expect_fail "stage-updates rejects args" "sudo -n /usr/local/sbin/ai-allowed/stage-updates --install"
expect_fail "upgrade-packages rejects a package name" "sudo -n /usr/local/sbin/ai-allowed/upgrade-packages nmap"
expect_fail "upgrade-packages rejects options" "sudo -n /usr/local/sbin/ai-allowed/upgrade-packages --enablerepo=evil"
expect_fail "poweroff rejects args" "sudo -n /usr/local/sbin/ai-allowed/poweroff --force"
expect_fail "reboot rejects args" "sudo -n /usr/local/sbin/ai-allowed/reboot now"
expect_fail "journalctl-ro blocks --vacuum-time" "sudo -n /usr/local/sbin/ai-allowed/journalctl-ro --vacuum-time=1d"
expect_fail "journalctl-ro blocks --file" "sudo -n /usr/local/sbin/ai-allowed/journalctl-ro --file=/etc/shadow"
expect_fail "journalctl-ro blocks --rotate" "sudo -n /usr/local/sbin/ai-allowed/journalctl-ro --rotate"
expect_fail "journalctl-ro blocks disallowed output" "sudo -n /usr/local/sbin/ai-allowed/journalctl-ro -o export"
expect_fail "journalctl-ro blocks -e" "sudo -n /usr/local/sbin/ai-allowed/journalctl-ro -e"
expect_fail "journalctl-ro blocks shell chars in unit" "sudo -n /usr/local/sbin/ai-allowed/journalctl-ro -u 'sshd;id'"
expect_fail "journalctl-ro blocks newline injection in unit" "sudo -n /usr/local/sbin/ai-allowed/journalctl-ro -u \"\$(printf 'sshd\\n--file=/etc/shadow')\""
expect_fail "dnf-history-ro blocks install" "sudo -n /usr/local/sbin/ai-allowed/dnf-history-ro install bash"
expect_fail "dnf-history-ro blocks bad id" "sudo -n /usr/local/sbin/ai-allowed/dnf-history-ro info '1;id'"
expect_fail "dnf-history-ro blocks newline injection in id" "sudo -n /usr/local/sbin/ai-allowed/dnf-history-ro info \"\$(printf '1\\n2')\""
expect_fail "selinux-diag blocks setenforce" "sudo -n /usr/local/sbin/ai-allowed/selinux-diag setenforce 0"
expect_fail "selinux-diag blocks bad time spec" "sudo -n /usr/local/sbin/ai-allowed/selinux-diag avc 'today;id'"
expect_fail "disk-health blocks /etc/shadow" "sudo -n /usr/local/sbin/ai-allowed/disk-health smart-health /etc/shadow"
expect_fail "disk-health blocks partition /dev/sda1" "sudo -n /usr/local/sbin/ai-allowed/disk-health smart-all /dev/sda1"
expect_fail "disk-health blocks unknown subcommand" "sudo -n /usr/local/sbin/ai-allowed/disk-health wipe"
expect_fail "net-diag blocks unknown section" "sudo -n /usr/local/sbin/ai-allowed/net-diag --add-port=80/tcp"
expect_fail "hw-info blocks unknown section" "sudo -n /usr/local/sbin/ai-allowed/hw-info --dump-bin"

echo ""
echo "==> 4. Environment sanitization checks"
# Replace dmesg stub temporarily to verify untrusted env vars are stripped and pager hardening is set.
cat >/usr/sbin/dmesg <<'EOF'
#!/bin/sh
echo "ENV_PATH=${PATH}"
echo "ENV_PWD=$(pwd)"
echo "ENV_PAGER=${PAGER:-UNSET}"
echo "ENV_LESSSECURE=${LESSSECURE:-UNSET}"
echo "ENV_SYSTEMD_PAGER=${SYSTEMD_PAGER:-UNSET}"
echo "ENV_SYSTEMD_PAGERSECURE=${SYSTEMD_PAGERSECURE:-UNSET}"
echo "ENV_EVIL=${CUSTOM_EVIL:-UNSET}"
echo "ENV_BASH_ENV=${BASH_ENV:-UNSET}"
EOF
chmod 0755 /usr/sbin/dmesg
expect_ok "sudo + wrapper locks PAGER to /bin/cat" \
  "CUSTOM_EVIL=pwned PAGER=/bin/sh BASH_ENV=/tmp/evil PATH=/tmp/evil:/usr/bin:/bin sudo -n /usr/local/sbin/ai-allowed/dmesg-ro" \
  "ENV_PAGER=/bin/cat"
expect_ok "sudo + wrapper sets LESSSECURE=1" \
  "LESSSECURE=0 sudo -n /usr/local/sbin/ai-allowed/dmesg-ro" \
  "ENV_LESSSECURE=1"
expect_ok "sudo + wrapper clears SYSTEMD_PAGER" \
  "SYSTEMD_PAGER=/bin/sh sudo -n /usr/local/sbin/ai-allowed/dmesg-ro" \
  "ENV_SYSTEMD_PAGER=UNSET"
expect_ok "wrapper strips CUSTOM_EVIL directly" \
  "CUSTOM_EVIL=pwned PAGER=/bin/sh BASH_ENV=/tmp/evil /usr/local/sbin/ai-allowed/dmesg-ro" \
  "ENV_EVIL=UNSET"
expect_ok "wrapper resets PATH directly" \
  "PATH=/tmp/evil:/usr/bin:/bin /usr/local/sbin/ai-allowed/dmesg-ro" \
  "ENV_PATH=/usr/sbin:/usr/bin:/sbin:/bin:/usr/local/sbin:/usr/local/bin"
expect_ok "wrapper resets CWD to /" \
  "cd /tmp && sudo -n /usr/local/sbin/ai-allowed/dmesg-ro" \
  "ENV_PWD=/$"

echo ""
echo "==> Summary: ${PASS} passed, ${FAIL} failed"
[ "${FAIL}" -eq 0 ]
