#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail

readonly CONTAINER_NAME="archmobile-x86_64"
readonly IMAGE="archlinux:base"

if [[ "$(uname -m)" != "aarch64" ]]; then
  echo "This optional profile is intended for ARM64 Android hosts." >&2
  exit 1
fi

command -v pkg >/dev/null 2>&1 || { echo "Run this from Termux." >&2; exit 1; }

if ! command -v proot-distro >/dev/null 2>&1; then
  pkg install -y proot-distro
fi

if ! command -v qemu-x86_64 >/dev/null 2>&1; then
  echo "Installing Termux QEMU x86_64 user-mode emulator…"
  pkg update -y
  pkg install -y qemu-user-x86-64
fi
command -v qemu-x86_64 >/dev/null 2>&1 || {
  echo "The qemu-x86_64 executable is still unavailable after package installation." >&2
  exit 1
}

if proot-distro list --quiet | grep -Fxq "$CONTAINER_NAME"; then
  echo "The x86_64 Arch Linux container already exists; leaving it untouched."
else
  echo "Importing the official Arch Linux x86_64 base OCI image through PRoot-Distro…"
  proot-distro install "$IMAGE" --name "$CONTAINER_NAME" --architecture x86_64
fi

echo "Initializing the x86_64 Arch Linux userspace…"
proot-distro login "$CONTAINER_NAME" -- /bin/bash -lc '
set -Eeuo pipefail
if [[ ! -f /var/lib/archmobile/.initialized ]]; then
  pacman-key --init
  pacman-key --populate archlinux
  pacman -Syu --noconfirm
  install -d -m 0755 /var/lib/archmobile
  printf "%s\n" "initialized" > /var/lib/archmobile/.initialized.tmp
  mv /var/lib/archmobile/.initialized.tmp /var/lib/archmobile/.initialized
fi
'

# Confirm that the separate guest really starts under the x86_64 user emulator.
guest_arch="$(proot-distro login "$CONTAINER_NAME" -- /usr/bin/uname -m)"
if [[ "$guest_arch" != "x86_64" ]]; then
  echo "The optional guest reported '$guest_arch' instead of x86_64." >&2
  exit 1
fi

echo "Optional Arch Linux x86_64 profile installed and its guest architecture check passed."
echo "Launch it with: proot-distro login $CONTAINER_NAME"
echo "This is QEMU user-mode emulation, not a virtual machine or native execution."
