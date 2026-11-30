#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail

if ! proot-distro list --quiet | grep -Fxq archmobile; then
  echo "The ArchMobile container is not installed yet." >&2
  exit 1
fi

exec proot-distro login archmobile -- /bin/bash -lc 'pacman -Syu'
