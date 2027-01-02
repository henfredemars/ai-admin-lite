---
name: privileged-commands
description: >-
  Reference for the scoped, passwordless sudo wrapper commands installed under
  /usr/local/sbin/ai-allowed/ on this machine. Use this skill whenever you need
  to read dmesg or systemd journal logs, read files under /var/log or
  allowlisted system configs, inspect dnf5 history/offline status or SELinux
  AVC denials, check disk/SMART health, network/firewall state, or
  hardware/sensor info, stage/download OS, Flatpak, or firmware updates, upgrade installed packages, read
  any user's SSH public/authorized keys, or power off / reboot the machine.
---

# Privileged Commands (`/usr/local/sbin/ai-allowed/`)

This machine allows user `ai` to run specific root-owned wrapper scripts via
passwordless `sudo` (explicit per-wrapper `NOPASSWD` entries under
`/usr/local/sbin/ai-allowed/`), configured by `setup-ai-allowed.sh`
(`/etc/sudoers.d/ai-allowed` on Linux, `/usr/local/etc/sudoers.d/ai-allowed` on
FreeBSD).

All wrappers are POSIX `sh` and support **Linux (Fedora)** and **FreeBSD**
(truly Linux-specific wrappers refuse cleanly on FreeBSD).

Always invoke wrappers by their **full path** with `sudo`.

## Available Wrappers

| Command | Purpose | OS / Notes |
| --- | --- | --- |
| `sudo /usr/local/sbin/ai-allowed/dmesg-ro [flags]` | Read kernel ring buffer (`dmesg`) | Linux: `-T`/`-H`/`-t`/`-x`/`-k`/`-u`/`--nopager`/`--color=...`. FreeBSD: `-a` only. Blocks `-F`/`-c`/`-C`/`-n`, etc. |
| `sudo /usr/local/sbin/ai-allowed/journalctl-ro [flags]` | Query `systemd` journal logs (read-only) | **Linux/systemd only** (refuses on FreeBSD). Always passes `--no-pager`; blocks `--vacuum-*`, `--rotate`, `--flush`, `--file`, etc. |
| `sudo /usr/local/sbin/ai-allowed/read-varlog <path>` | Read a regular file inside `/var/log/` | Linux & FreeBSD. Canonicalized with `realpath`; rejects traversal and symlinks outside `/var/log/`. |
| `sudo /usr/local/sbin/ai-allowed/read-config [--list\|<path>]` | Read allowlisted non-secret system config files | Linux & FreeBSD. Exact per-OS allowlist (e.g., `fstab`, `hosts`, `sshd_config`, `sshd_config.d/*.conf`, `sysctl.conf`, `dnf.conf`, `rc.conf`, `loader.conf`, `pf.conf`). Never exposes `shadow`, `master.passwd`, keys, PSKs, or `sudoers`. |
| `sudo /usr/local/sbin/ai-allowed/dnf-history-ro [cmd]` | Inspect `dnf5` history & offline status | **Linux/Fedora only** (refuses on FreeBSD). Subcommands: `list`, `info <id\|start-end>`, `check-update`, `offline-status`, `offline-log`. |
| `sudo /usr/local/sbin/ai-allowed/selinux-diag [cmd]` | Read-only SELinux & AVC denial diagnostics | **Linux/SELinux only** (refuses on FreeBSD). Subcommands: `status`, `avc [since]`. |
| `sudo /usr/local/sbin/ai-allowed/disk-health [cmd]` | Read-only storage & SMART diagnostics | Linux (`lsblk -f`, `df -h`, `/dev/sd*`/`nvme*n*`/`vd*`) & FreeBSD (`gpart show`, `zpool status`, `df -h`, `/dev/ada*`/`da*`/`nvd*`/`nvme*ns*`/`vtbd*`). |
| `sudo /usr/local/sbin/ai-allowed/net-diag [section]` | Read-only network & firewall state | Linux (`ss`, `ip`, `resolvectl`, `firewall-cmd`) & FreeBSD (`sockstat -l`, `ifconfig`, `netstat -rn`, `/etc/resolv.conf`, `pfctl -sr`/`ipfw list`). |
| `sudo /usr/local/sbin/ai-allowed/hw-info [section]` | Read-only DMI & thermal sensor info | Linux (`dmidecode`, `sensors`) & FreeBSD (`dmidecode` if installed / `sysctl hw.*`, `sysctl` temperature). |
| `sudo /usr/local/sbin/ai-allowed/stage-updates` | Download/stage updates only (no install, no reboot) | No args. Linux: `pkcon` + `flatpak --no-deploy` + `fwupdmgr` check. FreeBSD: `pkg upgrade -F -y` + `freebsd-update fetch`. |
| `sudo /usr/local/sbin/ai-allowed/upgrade-packages` | Upgrade installed packages (changes the system) | No args. Linux: `dnf5 upgrade`, no weak deps or downgrades. FreeBSD: `pkg upgrade`. |
| `sudo /usr/local/sbin/ai-allowed/read-ssh-pub --list <user>` | List public/authorized SSH key files in `<user>`'s `~/.ssh/` | Linux & FreeBSD. Lists only `authorized_keys`, `authorized_keys2`, and `*.pub`. |
| `sudo /usr/local/sbin/ai-allowed/read-ssh-pub <user> <filename>` | Read a public/authorized SSH key file in `<user>`'s `~/.ssh/` | Linux & FreeBSD. Allows only `authorized_keys`, `authorized_keys2`, and `*.pub`. Verifies resolved target basename too (blocks symlinks to private keys). |
| `sudo /usr/local/sbin/ai-allowed/poweroff` | Power off the machine | No args. Linux: `systemctl poweroff`. FreeBSD: `/sbin/poweroff`. |
| `sudo /usr/local/sbin/ai-allowed/reboot` | Reboot the machine | No args. Linux: `systemctl reboot`. FreeBSD: `/sbin/reboot`. |

## Guidelines

- **Confirm destructive actions:** Never run `poweroff`, `reboot` or `upgrade-packages` unless the user explicitly asks to power off, reboot or upgrade the machine. An additional explicit yes is also required: before running one, state the command, the hostname and when it will run, and wait for that yes. The user may give it in advance (e.g. "upgrade, then power off; yes, confirmed for this host"); then do not ask again. The original request alone does not count as the yes.
- **Host, not guest:** These wrappers act on the whole host. A request to stop or shut down a container, VM, service or app never means `poweroff` or `reboot`.
- **No broad `sudo`:** Only these wrappers are allowlisted; do not assume general `sudo` commands work.
- **If a wrapper is missing or returns permission denied:** Ask the user to run `sudo sh setup-ai-allowed.sh` from the `ai-admin-lite` repo on the host.
- **Sandbox note:** Commands using `sudo`, network (`stage-updates`), or system D-Bus may need to run outside the sandbox if blocked.
