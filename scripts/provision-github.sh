#!/usr/bin/env bash
set -euo pipefail

# Idempotent Git & GitHub CLI (gh) setup for Ubuntu 24.04 ARM64.
# Run directly on the VM or via `make github`.
# Optional env vars: GIT_USER_NAME, GIT_USER_EMAIL, SSH_KEY_COMMENT

SSH_KEY_COMMENT="${SSH_KEY_COMMENT:-oci-arm}"

# 1. Install GitHub CLI (gh) from official apt repository
if ! command -v gh >/dev/null 2>&1; then
  sudo mkdir -p -m 755 /etc/apt/keyrings
  curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
    | sudo tee /etc/apt/keyrings/githubcli-archive-keyring.gpg >/dev/null
  sudo chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
    | sudo tee /etc/apt/sources.list.d/github-cli.list >/dev/null
  sudo apt-get update -y
  sudo apt-get install -y gh
fi

# 2. Configure Git defaults and optional user identity
git config --global init.defaultBranch main
if [ -n "${GIT_USER_NAME:-}" ]; then
  git config --global user.name "${GIT_USER_NAME}"
fi
if [ -n "${GIT_USER_EMAIL:-}" ]; then
  git config --global user.email "${GIT_USER_EMAIL}"
fi

# 3. Generate a dedicated ED25519 SSH key for GitHub on this VM
mkdir -p ~/.ssh
chmod 700 ~/.ssh
if [ ! -f ~/.ssh/id_ed25519 ]; then
  ssh-keygen -t ed25519 -C "${SSH_KEY_COMMENT}" -f ~/.ssh/id_ed25519 -N ""
fi
chmod 600 ~/.ssh/id_ed25519
chmod 644 ~/.ssh/id_ed25519.pub

# 4. Pre-populate GitHub's SSH host key to avoid interactive prompts
touch ~/.ssh/known_hosts
chmod 600 ~/.ssh/known_hosts
if ! ssh-keygen -F github.com >/dev/null 2>&1; then
  ssh-keyscan -t ed25519 github.com >> ~/.ssh/known_hosts 2>/dev/null
fi

# 5. Summary
echo "=== Git & GitHub CLI ==="
gh --version | head -n 1
echo "git user.name:  $(git config --global user.name || echo '<unset>')"
echo "git user.email: $(git config --global user.email || echo '<unset>')"
echo "=== VM SSH Public Key (add to GitHub -> Settings -> SSH keys) ==="
cat ~/.ssh/id_ed25519.pub
echo "=== gh auth status ==="
gh auth status || true
