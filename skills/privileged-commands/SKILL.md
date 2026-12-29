---
name: privileged-commands
description: >-
  Reference for the scoped, passwordless sudo wrapper commands installed under
  /usr/local/sbin/ai-allowed/ on this machine. Use this skill whenever you need
  to read dmesg, read files under /var/log, stage/download OS, Flatpak, or
  firmware updates, read or list another user's ~/git directory, or power off /
  reboot the machine.
---

# Privileged Commands (`/usr/local/sbin/ai-allowed/`)

This machine allows user `ai` to run specific root-owned wrapper scripts via
passwordless `sudo` (`NOPASSWD: /usr/local/sbin/ai-allowed/*`), configured by
`setup-ai-allowed.sh` and `/etc/sudoers.d/ai-allowed`.

Always invoke wrappers by their **full path** with `sudo`.

## Available Wrappers

| Command | Purpose | Arguments / Notes |
| --- | --- | --- |
| `sudo /usr/local/sbin/ai-allowed/dmesg-ro [flags]` | Read kernel ring buffer (`dmesg`) | Read-only flag allowlist only: `-T`/`--ctime`, `-H`/`--human`, `-t`/`--notime`, `-x`/`--decode`, `-k`/`--kernel`, `-u`/`--userspace`, `--nopager`, `--color=never\|always\|auto`. Rejects `-F`/`--file`, `-c`/`-C`, `-n`, etc. |
| `sudo /usr/local/sbin/ai-allowed/read-varlog <path>` | Read a regular file inside `/var/log/` | Single path under `/var/log/`. Canonicalized with `realpath -e`; rejects traversal and symlinks outside `/var/log/`. |
| `sudo /usr/local/sbin/ai-allowed/stage-updates` | Download/stage updates only (no install, no reboot) | No arguments allowed. Runs PackageKit `pkcon` (`refresh` + `--only-download update`), system `flatpak update --system --no-deploy --assumeyes`, and `fwupdmgr refresh` + `get-updates` (check-only). |
| `sudo /usr/local/sbin/ai-allowed/read-git --list <user> [relative-dir]` | List a directory inside `<user>`'s `~/git/` | Uses `getent passwd` + `realpath -e`; rejects traversal and symlinks outside `<home>/git/`. |
| `sudo /usr/local/sbin/ai-allowed/read-git <user> <relative-path>` | Read a regular file inside `<user>`'s `~/git/` | Uses `getent passwd` + `realpath -e`; rejects traversal and symlinks outside `<home>/git/`. |
| `sudo /usr/local/sbin/ai-allowed/poweroff` | Power off the machine | No arguments allowed. Runs `systemctl poweroff`. |
| `sudo /usr/local/sbin/ai-allowed/reboot` | Reboot the machine | No arguments allowed. Runs `systemctl reboot`. |

## Guidelines

- **Confirm destructive actions:** Never run `poweroff` or `reboot` unless the user explicitly asks to power off or reboot the machine.
- **No broad `sudo`:** Only these wrappers are allowlisted; do not assume general `sudo` commands work.
- **If a wrapper is missing or returns permission denied:** Ask the user to run `sudo bash setup-ai-allowed.sh` from the `ai-privileged-commands` repo on the host.
- **Sandbox note:** Commands using `sudo`, network (`stage-updates`), or system D-Bus may need to run outside the sandbox if blocked.
