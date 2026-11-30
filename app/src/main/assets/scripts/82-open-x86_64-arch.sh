#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail

readonly CONTAINER_NAME="archmobile-x86_64"

command -v proot-distro >/dev/null 2>&1 || {
  echo "PRoot-Distro is missing. Run Prepare Termux first." >&2
  exit 1
}
command -v qemu-x86_64 >/dev/null 2>&1 || {
  echo "QEMU x86_64 user-mode is missing. Run Install x86_64 Arch first." >&2
  exit 1
}
proot-distro list --quiet | grep -Fxq "$CONTAINER_NAME" || {
  echo "The optional x86_64 Arch Linux profile is not installed." >&2
  exit 1
}

exec proot-distro login "$CONTAINER_NAME"
