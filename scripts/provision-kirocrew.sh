#!/usr/bin/env bash
# Idempotent Kiro Crew gateway setup for the OCI ARM VM.
# Runs ON the VM as the ubuntu user. Re-run safe.
#
# Usage from the repo root (hub machine):
#   make kirocrew                 # normal run: only acts on what is missing
#   make kirocrew-reinstall       # force the CLI installer to run again
set -euo pipefail

export PATH="$HOME/.local/bin:$PATH"

need_install=0
command -v kirocrew >/dev/null 2>&1 || need_install=1
if [ "$need_install" -eq 0 ] && ! kirocrew --version >/dev/null 2>&1; then
  need_install=1
fi
if [ "${KIROCREW_REINSTALL:-0}" = "1" ]; then
  need_install=1
fi

if [ "$need_install" -eq 1 ]; then
  curl -fsSL https://download.crew.kiro.dev/cli.sh | sh
fi

# Keep the CLI reachable from non-interactive SSH shells (token mint path).
grep -q '\.local/bin' "$HOME/.bashrc" 2>/dev/null || \
  printf '\n%s\n' 'export PATH="$HOME/.local/bin:$PATH"' >> "$HOME/.bashrc"

# systemd unit: starts on boot, restarts on crash, installs the AppArmor
# profile Ubuntu 24.04 needs for unprivileged user namespaces.
if ! systemctl is-active --quiet kirocrew; then
  sudo -n env PATH="$PATH" "$HOME/.kiro/crew-venv/bin/kirocrew" service install
fi

systemctl is-active kirocrew >/dev/null
curl -sf -o /dev/null http://127.0.0.1:5476/
echo "kirocrew gateway healthy on 127.0.0.1:5476"
