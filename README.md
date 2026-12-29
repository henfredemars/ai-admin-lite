# ai-privileged-commands

Scoped, root-owned `sudo` wrappers for user `ai` under `/usr/local/sbin/ai-allowed/`, along with the companion agent skill.

## Layout

- `setup-ai-allowed.sh` — installs all wrappers from `wrappers/` into `/usr/local/sbin/ai-allowed/` (`root:root`, `0755`) and writes `/etc/sudoers.d/ai-allowed` (`root:root`, `0440`).
- `wrappers/` — individual wrapper scripts:
  - `dmesg-ro` — read-only `dmesg` with a strict flag allowlist
  - `journalctl-ro` — read-only `journalctl` with a strict flag allowlist
  - `read-varlog` — read regular files strictly under `/var/log/`
  - `dnf-history-ro` — read-only `dnf5` history, `check-update`, and offline transaction status/log
  - `selinux-diag` — read-only `getenforce`/`sestatus` and `ausearch -m avc`
  - `disk-health` — read-only `lsblk -f`/`df -h` and validated `smartctl` checks
  - `net-diag` — read-only `ss`, `ip`, `resolvectl`, and `firewall-cmd --list-all`
  - `hw-info` — read-only `dmidecode` (`bios`/`memory`/`system`) and `sensors`
  - `stage-updates` — download-only staging for PackageKit and system Flatpaks, plus check-only `fwupdmgr`
  - `read-git` — list or read regular files strictly under any user's `~/git/`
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
ln -s ~/ai-privileged-commands/skills/privileged-commands ~/.config/opencode/skills/privileged-commands
```

Antigravity references `~/.config/opencode/skills` via `~/.agents/skills.json`.
