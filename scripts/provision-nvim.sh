#!/usr/bin/env bash
set -euo pipefail

# Idempotent Neovim + junsu-a/nvim (LazyVim) setup for Ubuntu 24.04 ARM64.
# Run directly on the VM or via `make nvim`.

# 1. Install apt dependencies (build-essential for treesitter/fzf-native, ripgrep, fd-find, fzf)
sudo apt-get update -y
sudo apt-get install -y build-essential ripgrep fd-find fzf

# Symlink fdfind -> fd
sudo ln -sf "$(which fdfind)" /usr/local/bin/fd

# 2. Install latest Neovim (official linux-arm64 release)
curl -fsSL "https://github.com/neovim/neovim/releases/latest/download/nvim-linux-arm64.tar.gz" -o /tmp/nvim-linux-arm64.tar.gz
sudo rm -rf /opt/nvim-linux-arm64
sudo tar -C /opt -xzf /tmp/nvim-linux-arm64.tar.gz
sudo ln -sf /opt/nvim-linux-arm64/bin/nvim /usr/local/bin/nvim
rm -f /tmp/nvim-linux-arm64.tar.gz

# 3. Install latest lazygit (official linux_arm64 release)
LG_VER="$(curl -fsSL https://api.github.com/repos/jesseduffield/lazygit/releases/latest | jq -r '.tag_name | ltrimstr("v")')"
curl -fsSL "https://github.com/jesseduffield/lazygit/releases/download/v${LG_VER}/lazygit_${LG_VER}_linux_arm64.tar.gz" -o /tmp/lazygit.tar.gz
sudo tar -C /usr/local/bin -xzf /tmp/lazygit.tar.gz lazygit
rm -f /tmp/lazygit.tar.gz

# 4. Install latest tree-sitter-cli (official linux-arm64 release)
curl -fsSL "https://github.com/tree-sitter/tree-sitter/releases/latest/download/tree-sitter-linux-arm64.gz" -o /tmp/tree-sitter.gz
gunzip -f /tmp/tree-sitter.gz
sudo install -m 0755 /tmp/tree-sitter /usr/local/bin/tree-sitter
rm -f /tmp/tree-sitter

# 5. Clone or update junsu-a/nvim config into ~/.config/nvim
mkdir -p ~/.config
if [ -d ~/.config/nvim/.git ]; then
  git -C ~/.config/nvim pull --ff-only
else
  rm -rf ~/.config/nvim
  git clone https://github.com/junsu-a/nvim.git ~/.config/nvim
fi

# 6. Add alias vim=nvim and EDITOR=nvim to ~/.bashrc
if ! grep -q "alias vim='nvim'" ~/.bashrc; then
  printf "\n# Neovim setup\nalias vim='nvim'\nexport EDITOR='nvim'\nexport VISUAL='nvim'\n" >> ~/.bashrc
fi

# 7. Headless plugin sync
nvim --headless "+Lazy! sync" +qa
