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
binaries=(nnn btop fastfetch fzf bat)

# Query the live repository metadata before changing the guest. This prevents
# an x86_64-only or unavailable package from reaching an ARM64 transaction.
for package in "${packages[@]}"; do
  info="$(pacman -Si "$package" 2>/dev/null)" || {
    echo "Package '$package' is not available in the current Arch repositories. Update the package databases and retry." >&2
    exit 1
  }
  architecture="$(awk -F':[[:space:]]*' '/^Architecture[[:space:]]*:/ { print $2; exit }' <<<"$info")"
  case "$architecture" in
    aarch64|any) ;;
    *)
      echo "Refusing to install '$package': repository architecture is '${architecture:-unknown}', not ARM64-compatible." >&2
      exit 1
      ;;
  esac
done

echo "[ArchMobile] Installing terminal file and productivity tools…"
echo "Pacman will display the full upgrade and dependency transaction for review."
pacman -Syu --needed "${packages[@]}"

for binary in "${binaries[@]}"; do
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
