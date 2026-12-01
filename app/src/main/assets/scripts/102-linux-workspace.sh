#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail

readonly NAME=archmobile
readonly STATE_DIR="$PREFIX/var/lib/archmobile"
readonly ACTION="${ARCHMOBILE_ACTION:-status}"

fail() { printf 'ArchMobile: %s\n' "$*" >&2; exit 1; }
note() { printf '%s\n' "$*"; }

[[ -n "${PREFIX:-}" && -d "$PREFIX" ]] || fail "Run this action from Termux."
command -v proot-distro >/dev/null 2>&1 || fail "PRoot-Distro is not installed."
proot-distro list --quiet 2>/dev/null | grep -Fxq "$NAME" || fail "Install the ArchMobile Linux filesystem first."

shared_args=()
shared_available=0
shared_root="$HOME/storage/shared"
shared_dir="$shared_root/ArchMobile"
if [[ -d "$shared_root" && -w "$shared_root" ]]; then
  [[ ! -L "$shared_dir" ]] || fail "The Android shared folder is a symlink. Resolve it before continuing."
  mkdir -p -- "$shared_dir" || fail "Could not prepare the Android shared folder."
  [[ -d "$shared_dir" && ! -L "$shared_dir" ]] || fail "The Android shared folder is not a regular directory."
  shared_args+=(--bind "$shared_dir:/mnt/shared")
  shared_available=1
fi

guest() {
  proot-distro login "$NAME" --shared-tmp "${shared_args[@]}" -- \
    env "ARCHMOBILE_SHARED_AVAILABLE=$shared_available" /bin/bash -lc "$1"
}
ensure_guest() {
  [[ "$(guest 'uname -m' 2>/dev/null || true)" == aarch64 ]] \
    || fail "ArchMobile did not find a working ARM64 Linux guest. Open Runtime Recovery & Repair."
}
lock_package_changes() {
  [[ ! -L "$STATE_DIR" ]] || fail "The runtime lock directory is a symlink."
  mkdir -p -- "$STATE_DIR"
  [[ -d "$STATE_DIR" && ! -L "$STATE_DIR" ]] || fail "The runtime lock directory is unsafe."
  [[ ! -L "$STATE_DIR/prepare.lock" && ! -L "$STATE_DIR/session.lock" ]] \
    || fail "A runtime lock file is a symlink."
  exec 8>"$STATE_DIR/prepare.lock"
  flock -n 8 || fail "Another setup or maintenance task is running. Try again when it finishes."
  exec 9>"$STATE_DIR/session.lock"
  flock -n 9 || fail "Close your Linux terminal or desktop before changing packages."
  local active
  active="$(proot-distro ps 2>/dev/null | awk -v name="$NAME" 'NR > 1 && $2 == name && $1 ~ /^[0-9]+$/ { print $1 }' || true)"
  [[ -z "$active" ]] || fail "A Linux session is still open. Exit it before changing packages."
}
install_packages() {
  local label="$1"; shift
  local -a packages=("$@")
  local package metadata architecture
  lock_package_changes
  note "Checking $label packages against the live ARM64 repository metadata."
  for package in "${packages[@]}"; do
    metadata="$(guest "pacman -Si '$package'" 2>/dev/null)" \
      || fail "'$package' is not available in the configured Arch repositories."
    architecture="$(awk -F':[[:space:]]*' '/^Architecture[[:space:]]*:/ { print $2; exit }' <<<"$metadata")"
    case "$architecture" in
      aarch64|any) ;;
      *) fail "Refusing '$package': repository architecture is '${architecture:-unknown}', not ARM64-compatible." ;;
    esac
  done
  note "All packages are compatible. Review Pacman's complete package and disk-space transaction before accepting."
  guest "pacman -Syu --needed ${packages[*]}"
  guest "pacman -Q ${packages[*]}" >/dev/null || fail "The post-install package check did not pass."
  note "Finished installing $label."
}
setup_workspace() {
  ensure_guest
  guest '
set -Eeuo pipefail
folders=(Desktop Documents Downloads Music Pictures Public Templates Videos Projects)
for folder in "${folders[@]}"; do mkdir -p -- "$HOME/$folder"; done
mkdir -p -- "$HOME/.local/share"

make_shortcut() {
  local id="$1" name="$2" executable="$3" icon="$4" category="$5"
  local file="$HOME/Desktop/ArchMobile-$id.desktop" temp
  if [[ -e "$file" || -L "$file" ]]; then
    if [[ -L "$file" || ! -f "$file" ]] || ! grep -Fxq "X-ArchMobile-Managed=true" "$file"; then
      printf "Keeping your existing %s shortcut.\n" "$name"
      return 0
    fi
  fi
  temp="$(mktemp "$HOME/Desktop/.archmobile-shortcut.XXXXXX")"
  cat > "$temp" <<DESKTOP
[Desktop Entry]
Version=1.0
Type=Application
Name=$name
Exec=$executable
Icon=$icon
Terminal=false
Categories=$category
X-ArchMobile-Managed=true
DESKTOP
  chmod 0755 "$temp"
  mv -f -- "$temp" "$file"
}
if [[ "${ARCHMOBILE_SHARED_AVAILABLE:-0}" == 1 ]]; then
  link="$HOME/Shared files"
  if [[ -L "$link" ]]; then
    [[ "$(readlink "$link")" == /mnt/shared ]] || printf "Keeping your existing Shared files link.\n"
  elif [[ -e "$link" ]]; then
    printf "Keeping your existing Shared files item.\n"
  else
    ln -s /mnt/shared "$link"
  fi
fi
command -v thunar >/dev/null 2>&1 && make_shortcut files "Files" thunar system-file-manager "System;FileTools;"
command -v mousepad >/dev/null 2>&1 && make_shortcut editor "Text Editor" mousepad accessories-text-editor "Utility;TextEditor;"
command -v firefox >/dev/null 2>&1 && make_shortcut browser "Web Browser" firefox internet-web-browser "Network;WebBrowser;"
command -v xarchiver >/dev/null 2>&1 && make_shortcut archive "Archive Manager" xarchiver package-x-generic "Utility;Archiving;"
command -v xfce4-taskmanager >/dev/null 2>&1 && make_shortcut monitor "Task Manager" xfce4-taskmanager utilities-system-monitor "System;Monitor;"
if [[ "${ARCHMOBILE_SHARED_AVAILABLE:-0}" == 1 ]] && command -v thunar >/dev/null 2>&1; then
  make_shortcut shared "Shared Android Files" "thunar /mnt/shared" folder-public "System;FileTools;"
fi
printf "Your Linux folders are ready.\n"
if [[ "${ARCHMOBILE_SHARED_AVAILABLE:-0}" == 1 ]]; then
  printf "Android files are available at /mnt/shared and ~/Shared files.\n"
else
  printf "To connect Android files, run termux-setup-storage in Termux, grant access, and run setup again.\n"
fi
'
  note "Workspace setup finished. Personal files and unmanaged shortcuts were left alone."
}
workspace_status() {
  ensure_guest
  guest '
set -Eeuo pipefail
printf "Your ArchMobile Linux workspace\n"
printf "Home folder: %s\n" "$HOME"
for folder in Desktop Documents Downloads Music Pictures Videos Projects; do
  [[ -d "$HOME/$folder" ]] && printf "  ready  %s\n" "$folder" || printf "  missing %s\n" "$folder"
done
if [[ "${ARCHMOBILE_SHARED_AVAILABLE:-0}" == 1 ]]; then
  printf "Android shared files: connected at /mnt/shared\n"
else
  printf "Android shared files: not connected (run termux-setup-storage in Termux)\n"
fi
for app in thunar mousepad firefox xarchiver xfce4-taskmanager; do
  command -v "$app" >/dev/null 2>&1 && printf "  ready  %s\n" "$app" || printf "  optional %s\n" "$app"
done
'
}
reset_workspace() {
  ensure_guest
  guest '
set -Eeuo pipefail
removed=0
for file in "$HOME"/Desktop/ArchMobile-*.desktop; do
  [[ -f "$file" && ! -L "$file" ]] || continue
  if grep -Fxq "X-ArchMobile-Managed=true" "$file"; then
    rm -f -- "$file"
    removed=$((removed + 1))
  fi
done
link="$HOME/Shared files"
if [[ -L "$link" && "$(readlink "$link")" == /mnt/shared ]]; then rm -f -- "$link"; fi
printf "Removed %s ArchMobile-managed shortcuts. Your personal files were kept.\n" "$removed"
'
  note "ArchMobile shortcuts have been reset. Your files were not deleted."
}
case "$ACTION" in
  setup) setup_workspace ;;
  status) workspace_status ;;
  reset) reset_workspace ;;
  install-cli)
    ensure_guest
    install_packages "command-line essentials" git man-db man-pages bash-completion less tree zip unzip rsync jq ripgrep fd htop
    ;;
  install-desktop)
    ensure_guest
    install_packages "desktop essentials" mousepad ristretto xarchiver thunar thunar-archive-plugin xfce4-taskmanager gvfs gvfs-mtp gvfs-smb
    ;;
  *) fail "Unknown Linux Workspace action: $ACTION" ;;
esac
