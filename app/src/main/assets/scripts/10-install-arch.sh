#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail

readonly CONTAINER_NAME="archmobile"
readonly ROOTFS_URL="https://os.archlinuxarm.org/os/ArchLinuxARM-aarch64-latest.tar.gz"

for command_name in proot-distro curl gzip grep; do
  command -v "$command_name" >/dev/null 2>&1 || { echo "Missing $command_name. Run Prepare Termux first." >&2; exit 1; }
done

if proot-distro list --quiet | grep -Fxq "$CONTAINER_NAME"; then
  echo "ArchMobile is already installed. Existing container data was left untouched."
  exit 0
fi

work_root="${TMPDIR:-$PREFIX/tmp}"
mkdir -p "$work_root"
work_dir="$(mktemp -d "$work_root/archmobile-rootfs.XXXXXX")"
trap 'rm -rf "$work_dir"' EXIT
archive="$work_dir/ArchLinuxARM-aarch64-latest.tar.gz"

printf '%s\n' "Downloading the official Arch Linux ARM64 generic root filesystem over HTTPS…"
curl --fail --location --retry 3 --output "$archive" "$ROOTFS_URL"

printf '%s\n' "Checking the downloaded gzip stream…"
gzip -t "$archive"

printf '%s\n' "Importing the ARM64 root filesystem into PRoot-Distro…"
proot-distro install --name "$CONTAINER_NAME" --architecture aarch64 "$archive"

printf '\n%s\n' "Arch Linux ARM64 is installed as '$CONTAINER_NAME'. Next: Initialize Arch Linux."
printf '%s\n' "Note: the upstream generic rootfs page does not publish a detached archive signature. This download is protected by HTTPS; Arch Linux ARM package signatures are initialized in the next step."
