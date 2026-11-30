#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail

readonly CONTAINER_NAME="archmobile"
readonly ROOTFS_URL="https://os.archlinuxarm.org/os/ArchLinuxARM-aarch64-latest.tar.gz"

say() { printf "\n[ArchMobile] %s\n" "$*"; }

if [[ "$(uname -m)" != "aarch64" ]]; then
  echo "The initial ArchMobile profile requires an AArch64/ARM64 Android device." >&2
  exit 1
fi

# Make the launch entry point self-sufficient on a fresh Termux installation.
missing=()
for item in proot-distro curl gzip grep; do
  command -v "$item" >/dev/null 2>&1 || missing+=("$item")
done
if (( \${#missing[@]} > 0 )); then
  command -v pkg >/dev/null 2>&1 || { echo "Termux pkg is unavailable." >&2; exit 1; }
  say "Preparing the Termux runtime: \${missing[*]}"
  pkg update -y
  pkg install -y "\${missing[@]}"
fi

if ! proot-distro list --quiet | grep -Fxq "$CONTAINER_NAME"; then
  say "Downloading the official Arch Linux ARM64 root filesystem…"
  work_root="\${TMPDIR:-$PREFIX/tmp}"
  mkdir -p "$work_root"
  work_dir="$(mktemp -d "$work_root/archmobile-start.XXXXXX")"
  trap 'rm -rf "$work_dir"' EXIT
  archive="$work_dir/ArchLinuxARM-aarch64-latest.tar.gz"

  curl --proto '=https' --proto-redir '=https' --fail --location \
    --retry 3 --connect-timeout 20 --output "$archive" "$ROOTFS_URL"

  say "Checking the downloaded gzip stream…"
  gzip -t "$archive"

  say "Importing the Arch Linux ARM64 filesystem…"
  proot-distro install --name "$CONTAINER_NAME" --architecture aarch64 "$archive"
  rm -rf "$work_dir"
  trap - EXIT
else
  say "Found the existing Arch Linux ARM64 environment; keeping its data."
fi

say "Checking first-boot initialization…"
proot-distro login "$CONTAINER_NAME" -- /bin/bash -lc '
set -Eeuo pipefail
if [[ ! -f /var/lib/archmobile/.initialized ]]; then
  echo "[ArchMobile] Initializing Arch Linux ARM package-signing keys…"
  pacman-key --init
  pacman-key --populate archlinuxarm
  echo "[ArchMobile] Updating the initial Arch Linux ARM64 installation…"
  pacman -Syu --noconfirm
  install -d -m 0755 /var/lib/archmobile
  printf "%s\n" "initialized" > /var/lib/archmobile/.initialized.tmp
  mv /var/lib/archmobile/.initialized.tmp /var/lib/archmobile/.initialized
else
  echo "[ArchMobile] First boot already completed."
fi
'

# Prefer XFCE when the desktop and both Termux:X11 components are ready.
# Otherwise, enter the standard Arch Linux ARM64 terminal.
desktop_ready=0
if command -v termux-x11 >/dev/null 2>&1 \
  && /system/bin/pm path com.termux.x11 >/dev/null 2>&1 \
  && proot-distro login "$CONTAINER_NAME" -- /bin/bash -lc \
       'command -v xfce4-session >/dev/null 2>&1 && command -v dbus-run-session >/dev/null 2>&1'; then
  desktop_ready=1
fi

if [[ "$desktop_ready" -eq 1 ]]; then
  say "Starting the Arch Linux desktop…"
  termux-x11 :1 >/dev/null 2>&1 &
  x11_pid=$!
  x11_log="\${TMPDIR:-$PREFIX/tmp}/archmobile-x11.log"
  cleanup_x11() { kill "$x11_pid" >/dev/null 2>&1 || true; }
  trap cleanup_x11 EXIT

  if ! /system/bin/am start --user 0 -n com.termux.x11/com.termux.x11.MainActivity; then
    echo "Could not open Termux:X11. Falling back to the Arch Linux terminal." >&2
    cleanup_x11
    trap - EXIT
    exec proot-distro login "$CONTAINER_NAME"
  fi

  socket_path="\${TMPDIR:-$PREFIX/tmp}/.X11-unix/X1"
  ready=0
  for _ in {1..30}; do
    if [[ -S "$socket_path" ]]; then ready=1; break; fi
    if ! kill -0 "$x11_pid" >/dev/null 2>&1; then break; fi
    sleep 1
  done

  if [[ "$ready" -eq 1 ]]; then
    proot-distro login "$CONTAINER_NAME" --shared-tmp -- \
      /bin/bash -lc 'export DISPLAY=:1; exec dbus-run-session -- xfce4-session'
    exit $?
  fi

  echo "Termux:X11 did not become ready. Falling back to the Arch Linux terminal." >&2
  [[ -f "$x11_log" ]] && tail -n 20 "$x11_log" || true
  cleanup_x11
  trap - EXIT
fi

say "Starting the Arch Linux ARM64 terminal…"
exec proot-distro login "$CONTAINER_NAME"
