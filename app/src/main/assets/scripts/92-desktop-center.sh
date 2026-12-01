#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail
readonly NAME=archmobile CFG="$HOME/.config/archmobile/desktop.conf"
action="${ARCHMOBILE_ACTION:-install}"
require_guest(){ command -v proot-distro >/dev/null 2>&1 && proot-distro list --quiet | grep -Fxq "$NAME" || { echo "Install ArchMobile rootfs first." >&2; exit 1; }; }
install_desktop(){
  require_guest
  pkg update -y
  pkg install -y x11-repo
  pkg update -y
  pkg install -y termux-x11-nightly termux-api
  proot-distro login "$NAME" -- /bin/bash -lc 'pacman -Syu --needed xfce4 xfce4-goodies thunar dbus xorg-xrandr xorg-setxkbmap xclip'
  /system/bin/pm path com.termux.x11 >/dev/null 2>&1 && echo "Termux:X11 app found." || echo "Install the Termux:X11 Android app from official GitHub releases."
  echo "XFCE installed. Close the session and relaunch ArchMobile to open the desktop."
}
secure_desktop_config(){
  local home_real config_dir resolved_dir
  home_real="$(realpath -e -- "$HOME")" || { echo "Could not resolve Termux HOME." >&2; exit 1; }
  config_dir="$(dirname "$CFG")"
  resolved_dir="$(realpath -m -- "$config_dir")" || { echo "Could not resolve desktop settings directory." >&2; exit 1; }
  case "$resolved_dir" in
    "$home_real"/*) ;;
    *) echo "Desktop settings must remain inside Termux HOME." >&2; exit 1 ;;
  esac
  [[ ! -L "$config_dir" && ! -L "$CFG" ]] || { echo "Refusing to write through a symlinked desktop settings path." >&2; exit 1; }
  mkdir -p "$config_dir"
}
set_dpi(){
  dpi="${action#dpi-}"
  [[ "$dpi" =~ ^[0-9]{2,3}$ ]] && (( dpi >= 72 && dpi <= 200 )) || {
    echo "DPI must be a whole number between 72 and 200." >&2
    exit 2
  }
  secure_desktop_config
  temp="$(mktemp "$(dirname "$CFG")/.desktop.conf.XXXXXX")"
  if ! printf 'DPI=%s\n' "$dpi" > "$temp"; then
    rm -f -- "$temp"
    echo "Could not write desktop DPI settings." >&2
    exit 1
  fi
  chmod 600 "$temp"
  if ! mv -f -- "$temp" "$CFG"; then
    rm -f -- "$temp"
    echo "Could not publish desktop DPI settings." >&2
    exit 1
  fi
  echo "Saved Termux:X11 DPI=$dpi for the next desktop launch."
}
check_x11(){
  command -v termux-x11 >/dev/null 2>&1 || { echo "Install termux-x11-nightly." >&2; exit 1; }
  android_pm="${ARCHMOBILE_PM_BIN:-/system/bin/pm}"
  [[ -x "$android_pm" ]] && "$android_pm" path com.termux.x11 >/dev/null 2>&1 || {
    echo "Install Termux:X11 Android app." >&2
    exit 1
  }
  [[ -S "$PREFIX/tmp/.X11-unix/X1" ]] || { echo "X11 display :1 is not running." >&2; exit 1; }
}
guest_tool(){
  require_guest; check_x11
  proot-distro login "$NAME" --shared-tmp -- /bin/bash -lc 'export DISPLAY=:1; exec "$1"' archmobile-ui "$1"
}
file_manager(){
  require_guest; check_x11
  proot-distro login "$NAME" --shared-tmp -- /bin/bash -lc '
set -Eeuo pipefail
export DISPLAY=:1
target="${1:-$HOME}"
for manager in thunar pcmanfm; do
  if command -v "$manager" >/dev/null 2>&1; then
    if "$manager" "$target"; then
      exit 0
    fi
    printf "ArchMobile: %s could not open the location; trying the next manager.\\n" "$manager" >&2
  fi
done
echo "No graphical file manager is installed. Install Thunar or PCManFM from the Arch App Store." >&2
exit 1
' archmobile-file-manager
}
share_folder(){
  [[ -d "$HOME/storage/shared" ]] || { echo "Run termux-setup-storage in Termux and grant Android storage permission." >&2; exit 1; }
  mkdir -p "$HOME/storage/shared/ArchMobile"
  echo "Shared folder: $HOME/storage/shared/ArchMobile (mounted at /mnt/shared on next guest launch)."
}
clipboard(){
  require_guest
  pkg install -y termux-api
  command -v termux-clipboard-get >/dev/null 2>&1 || {
    echo "Termux:API clipboard commands are unavailable. Reopen Termux and retry." >&2
    exit 1
  }
  command -v termux-clipboard-set >/dev/null 2>&1 || {
    echo "Termux:API clipboard commands are unavailable. Reopen Termux and retry." >&2
    exit 1
  }
  android_pm="${ARCHMOBILE_PM_BIN:-/system/bin/pm}"
  [[ -x "$android_pm" ]] && "$android_pm" path com.termux.api >/dev/null 2>&1 || {
    echo "Install the matching Termux:API Android companion app before enabling clipboard helpers." >&2
    exit 1
  }
  proot-distro login "$NAME" -- /bin/bash -lc '
set -Eeuo pipefail
paste_target=/usr/local/bin/archmobile-clipboard-paste
copy_target=/usr/local/bin/archmobile-clipboard-copy
[[ ! -L /usr/local/bin ]] || {
  echo "Refusing to install clipboard helpers through a symlinked /usr/local/bin." >&2
  exit 1
}
[[ ! -L "$paste_target" && ! -L "$copy_target" ]] || {
  echo "Refusing to replace symlinked clipboard helpers." >&2
  exit 1
}
[[ ! -e "$paste_target" || -f "$paste_target" ]] || {
  echo "The clipboard-paste helper path is not a regular file." >&2
  exit 1
}
[[ ! -e "$copy_target" || -f "$copy_target" ]] || {
  echo "The clipboard-copy helper path is not a regular file." >&2
  exit 1
}
paste_temp=""
copy_temp=""
cleanup() {
  [[ -z "$paste_temp" ]] || rm -f -- "$paste_temp"
  [[ -z "$copy_temp" ]] || rm -f -- "$copy_temp"
}
trap cleanup EXIT
paste_temp="$(mktemp /usr/local/bin/.archmobile-clipboard-paste.XXXXXX)"
copy_temp="$(mktemp /usr/local/bin/.archmobile-clipboard-copy.XXXXXX)"
cat > "$paste_temp" <<'"'"'EOF'"'"'
#!/usr/bin/env bash
exec /data/data/com.termux/files/usr/bin/termux-clipboard-get "$@"
EOF
cat > "$copy_temp" <<'"'"'EOF'"'"'
#!/usr/bin/env bash
exec /data/data/com.termux/files/usr/bin/termux-clipboard-set "$@"
EOF
chmod 0755 "$paste_temp" "$copy_temp"
mv -f -- "$paste_temp" "$paste_target"
paste_temp=""
mv -f -- "$copy_temp" "$copy_target"
copy_temp=""
trap - EXIT
'
  echo "Installed explicit clipboard helpers. Continuous X11 clipboard synchronization is not provided."
}
case "$action" in
 install) install_desktop ;; dpi-*) set_dpi ;;
 keyboard) guest_tool xfce4-keyboard-settings ;; mouse) guest_tool xfce4-mouse-settings ;;
 display) guest_tool xfce4-display-settings ;; file-manager) file_manager ;;
 share) share_folder ;; clipboard) clipboard ;;
 *) echo "Unknown desktop action: $action" >&2; exit 2 ;;
esac
