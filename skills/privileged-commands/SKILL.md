---
name: privileged-commands
description: >-
  Reference for the scoped, passwordless sudo wrapper commands installed under
  /usr/local/sbin/ai-allowed/ on this machine. Use this skill whenever you need
  to read dmesg or systemd journal logs, read files under /var/log, inspect
  dnf5 history/offline status or SELinux AVC denials, check disk/SMART health,
  network/firewall state, or hardware/sensor info, stage/download OS, Flatpak,
  or firmware updates, read or list another user's ~/git directory, or power off
  / reboot the machine.
---

# Privileged Commands (`/usr/local/sbin/ai-allowed/`)

This machine allows user `ai` to run specific root-owned wrapper scripts via
passwordless `sudo` (`NOPASSWD: /usr/local/sbin/ai-allowed/*`), configured by
`setup-ai-allowed.sh` (`/etc/sudoers.d/ai-allowed` on Linux,
`/usr/local/etc/sudoers.d/ai-allowed` on FreeBSD).

All wrappers are POSIX `sh` and support **Linux (Fedora)** and **FreeBSD**
(truly Linux-specific wrappers refuse cleanly on FreeBSD).

Always invoke wrappers by their **full path** with `sudo`.

## Available Wrappers

| Command | Purpose | OS / Notes |
| --- | --- | --- |
| `sudo /usr/local/sbin/ai-allowed/dmesg-ro [flags]` | Read kernel ring buffer (`dmesg`) | Linux: `-T`/`-H`/`-t`/`-x`/`-k`/`-u`/`--nopager`/`--color=...`. FreeBSD: `-a` only. Blocks `-F`/`-c`/`-C`/`-n`, etc. |
| `sudo /usr/local/sbin/ai-allowed/journalctl-ro [flags]` | Query `systemd` journal logs (read-only) | **Linux/systemd only** (refuses on FreeBSD). Always passes `--no-pager`; blocks `--vacuum-*`, `--rotate`, `--flush`, `--file`, etc. |
| `sudo /usr/local/sbin/ai-allowed/read-varlog <path>` | Read a regular file inside `/var/log/` | Linux & FreeBSD. Canonicalized with `realpath`; rejects traversal and symlinks outside `/var/log/`. |
| `sudo /usr/local/sbin/ai-allowed/read-config [--list\|<path>]` | Read allowlisted non-secret system config files | Linux & FreeBSD. Exact per-OS allowlist (e.g., `fstab`, `hosts`, `sshd_config`, `sysctl.conf`, `dnf.conf`, `rc.conf`, `loader.conf`, `pf.conf`). Never exposes `shadow`, `master.passwd`, keys, PSKs, or `sudoers`. |
| `sudo /usr/local/sbin/ai-allowed/dnf-history-ro [cmd]` | Inspect `dnf5` history & offline status | **Linux/Fedora only** (refuses on FreeBSD). Subcommands: `list`, `info <id\|start-end>`, `check-update`, `offline-status`, `offline-log`. |
| `sudo /usr/local/sbin/ai-allowed/selinux-diag [cmd]` | Read-only SELinux & AVC denial diagnostics | **Linux/SELinux only** (refuses on FreeBSD). Subcommands: `status`, `avc [since]`. |
| `sudo /usr/local/sbin/ai-allowed/disk-health [cmd]` | Read-only storage & SMART diagnostics | Linux (`lsblk -f`, `df -h`, `/dev/sd*`/`nvme*n*`/`vd*`) & FreeBSD (`gpart show`, `zpool status`, `df -h`, `/dev/ada*`/`da*`/`nvd*`/`nvme*ns*`/`vtbd*`). |
| `sudo /usr/local/sbin/ai-allowed/net-diag [section]` | Read-only network & firewall state | Linux (`ss`, `ip`, `resolvectl`, `firewall-cmd`) & FreeBSD (`sockstat -l`, `ifconfig`, `netstat -rn`, `/etc/resolv.conf`, `pfctl -sr`/`ipfw list`). |
| `sudo /usr/local/sbin/ai-allowed/hw-info [section]` | Read-only DMI & thermal sensor info | Linux (`dmidecode`, `sensors`) & FreeBSD (`dmidecode` if installed / `sysctl hw.*`, `sysctl` temperature). |
| `sudo /usr/local/sbin/ai-allowed/stage-updates` | Download/stage updates only (no install, no reboot) | No args. Linux: `pkcon` + `flatpak --no-deploy` + `fwupdmgr` check. FreeBSD: `pkg upgrade -F -y` + `freebsd-update fetch`. |
| `sudo /usr/local/sbin/ai-allowed/read-git --list <user> [relative-dir]` | List a directory inside `<user>`'s `~/git/` | Linux & FreeBSD. Uses `getent passwd` + `realpath`; rejects traversal and symlinks outside `<home>/git/`. |
| `sudo /usr/local/sbin/ai-allowed/read-git <user> <relative-path>` | Read a regular file inside `<user>`'s `~/git/` | Linux & FreeBSD. Uses `getent passwd` + `realpath`; rejects traversal, symlinks outside `<home>/git/`, and common secret files (`.env`, private keys, `*.pem`/`*.key`, `*.tfstate`/`*.tfvars`, `secrets.{yml,yaml,json}`, `.git/config`, etc.). Allows templates like `.env.example` and `*.pub`. |
| `sudo /usr/local/sbin/ai-allowed/read-ssh-pub --list <user>` | List public/authorized SSH key files in `<user>`'s `~/.ssh/` | Linux & FreeBSD. Lists only `authorized_keys`, `authorized_keys2`, and `*.pub`. |
| `sudo /usr/local/sbin/ai-allowed/read-ssh-pub <user> <filename>` | Read a public/authorized SSH key file in `<user>`'s `~/.ssh/` | Linux & FreeBSD. Allows only `authorized_keys`, `authorized_keys2`, and `*.pub`. Verifies resolved target basename too (blocks symlinks to private keys). |
| `sudo /usr/local/sbin/ai-allowed/poweroff` | Power off the machine | No args. Linux: `systemctl poweroff`. FreeBSD: `/sbin/poweroff`. |
| `sudo /usr/local/sbin/ai-allowed/reboot` | Reboot the machine | No args. Linux: `systemctl reboot`. FreeBSD: `/sbin/reboot`. |

## Guidelines

- **Confirm destructive actions:** Never run `poweroff` or `reboot` unless the user explicitly asks to power off or reboot the machine.
- **No broad `sudo`:** Only these wrappers are allowlisted; do not assume general `sudo` commands work.
- **If a wrapper is missing or returns permission denied:** Ask the user to run `sudo sh setup-ai-allowed.sh` from the `ai-admin-lite` repo on the host.
- **Sandbox note:** Commands using `sudo`, network (`stage-updates`), or system D-Bus may need to run outside the sandbox if blocked.
