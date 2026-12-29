# ai-admin-lite

A suite of tools that allow an AI agent to perform limited administrative tasks while limiting potential system impact.

Scoped, root-owned `sudo` wrappers for user `ai` under `/usr/local/sbin/ai-allowed/`, along with the companion agent skill. Written in POSIX `sh` for **Linux (Fedora)** and **FreeBSD** compatibility.

## Layout

- `setup-ai-allowed.sh` — installs `lib/common.sh` into `/usr/local/lib/ai-admin-lite/common.sh` (`0644`), all wrappers from `wrappers/` into `/usr/local/sbin/ai-allowed/` (`0755`), and writes the sudoers drop-in (`0440`) to `/etc/sudoers.d/ai-allowed` (Linux, `root:root`) or `/usr/local/etc/sudoers.d/ai-allowed` (FreeBSD, `root:wheel`).
- `lib/common.sh` — shared POSIX `sh` helpers (`env -i` sanitization, OS detection, `realpath`, username/home lookup, regex validation, safe `cat`/`ls` exec).
- `wrappers/` — individual wrapper scripts:
  - `dmesg-ro` — read-only `dmesg` with a strict flag allowlist
  - `journalctl-ro` — read-only `journalctl` with a strict flag allowlist
  - `read-varlog` — read regular files strictly under `/var/log/`
  - `read-config` — read allowlisted non-secret system config files (`--list` to show allowed paths)
  - `dnf-history-ro` — read-only `dnf5` history, `check-update`, and offline transaction status/log
  - `selinux-diag` — read-only `getenforce`/`sestatus` and `ausearch -m avc`
  - `disk-health` — read-only `lsblk -f`/`df -h` and validated `smartctl` checks
  - `net-diag` — read-only `ss`, `ip`, `resolvectl`, and `firewall-cmd --list-all`
  - `hw-info` — read-only `dmidecode` (`bios`/`memory`/`system`) and `sensors`
  - `stage-updates` — download-only staging for PackageKit and system Flatpaks, plus check-only `fwupdmgr`
  - `read-git` — list or read regular files strictly under any user's `~/git/` (blocks common secret files like `.env`, private keys, `*.tfstate`, `secrets.yaml`, `.git/config`)
  - `read-ssh-pub` — list or read `authorized_keys`, `authorized_keys2`, and `*.pub` in any user's `~/.ssh/` (blocks private keys and symlink escapes)
  - `poweroff` — no-arg `systemctl poweroff`
  - `reboot` — no-arg `systemctl reboot`
- `skills/privileged-commands/SKILL.md` — skill file documenting these commands for agents.

## Install wrappers

```bash
sudo bash ./setup-ai-allowed.sh
```

## Single source of truth for the skill

To keep OpenCode pointing directly at this repo instead of maintaining a separate copy:

```bash
rm -rf ~/.config/opencode/skills/privileged-commands
ln -s ~/ai-admin-lite/skills/privileged-commands ~/.config/opencode/skills/privileged-commands
```

Antigravity references `~/.config/opencode/skills` via `~/.agents/skills.json`.

## Testing (Podman)

Run the containerized test suite (installs wrappers with real `sudo` inside an isolated container, stubs destructive/network binaries, and verifies both success and denial flows):

```sh
sh ./tests/run-tests.sh
```

## License

[MIT](LICENSE)

