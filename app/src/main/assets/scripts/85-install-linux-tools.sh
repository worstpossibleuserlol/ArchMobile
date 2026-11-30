#!/usr/bin/env bash
set -Eeuo pipefail

if [[ "$(uname -m)" != "aarch64" ]]; then
  echo "Install this toolkit from the native Arch Linux ARM64 guest." >&2
  exit 1
fi
command -v pacman >/dev/null 2>&1 || {
  echo "This script must run inside Arch Linux, not directly in Termux." >&2
  exit 1
}

packages=(nnn btop fastfetch fzf bat)
echo "[ArchMobile] Installing terminal file and productivity tools…"
pacman -Syu --needed --noconfirm "${packages[@]}"

for binary in nnn btop fastfetch fzf bat; do
  command -v "$binary" >/dev/null 2>&1 || {
    echo "Package installation finished but '$binary' is not on PATH." >&2
    exit 1
  }
done

cat <<'INFO'
Linux toolkit installed:
  nnn       terminal file manager
  btop      process and resource monitor
  fastfetch system and environment summary
  fzf       interactive fuzzy finder
  bat       syntax-highlighted file viewer

Start nnn or btop from the Arch terminal. Examples:
  nnn
  btop
  fastfetch
  find . -type f | fzf
  bat /etc/os-release
INFO
