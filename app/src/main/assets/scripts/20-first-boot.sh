#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail

readonly CONTAINER_NAME="archmobile"

if ! proot-distro list --quiet | grep -Fxq "$CONTAINER_NAME"; then
  echo "The ArchMobile container is not installed yet." >&2
  exit 1
fi

proot-distro login "$CONTAINER_NAME" -- /bin/bash -lc '
set -Eeuo pipefail
if [[ -f /var/lib/archmobile/.initialized ]]; then
  echo "Arch Linux ARM64 was already initialized. Leaving the installed system unchanged."
  exit 0
fi

echo "[ArchMobile] Initializing Arch Linux ARM package-signing keys…"
pacman-key --init
pacman-key --populate archlinuxarm

echo "[ArchMobile] Updating the new Arch Linux ARM64 installation…"
pacman -Syu --noconfirm

install -d -m 0755 /var/lib/archmobile
printf "%s\n" "initialized" > /var/lib/archmobile/.initialized.tmp
mv /var/lib/archmobile/.initialized.tmp /var/lib/archmobile/.initialized
'

echo "Arch Linux ARM64 initialization completed."
