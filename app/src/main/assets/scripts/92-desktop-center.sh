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
  if proot-distro login "$NAME" -- /bin/bash -lc 'command -v xfce4-session >/dev/null 2>&1 && command -v thunar >/dev/null 2>&1 && command -v dbus-run-session >/dev/null 2>&1'; then
    echo "The bundled offline XFCE desktop is already installed."
  else
    proot-distro login "$NAME" -- /bin/bash -lc 'pacman -Syu --needed --noconfirm xfce4 xfce4-goodies thunar dbus xorg-xrandr xorg-setxkbmap xclip'
  fi
  /system/bin/pm path com.termux.x11 >/dev/null 2>&1 && echo "Termux:X11 app found." || echo "Install the Termux:X11 Android app from official GitHub releases."
  echo "XFCE is ready. Close the session and relaunch ArchMobile to open the desktop."
}
set_dpi(){
  dpi="${action#dpi-}"
  case "$dpi" in 96|120|144) ;; *) echo "DPI must be 96, 120, or 144." >&2; exit 2 ;; esac
  mkdir -p "$(dirname "$CFG")"
  printf 'DPI=%s\n' "$dpi" > "$CFG.tmp"
  chmod 600 "$CFG.tmp"; mv -f "$CFG.tmp" "$CFG"
  echo "Saved Termux:X11 DPI=$dpi for the next desktop launch."
}
check_x11(){
  command -v termux-x11 >/dev/null 2>&1 || { echo "Install termux-x11-nightly." >&2; exit 1; }
  /system/bin/pm path com.termux.x11 >/dev/null 2>&1 || { echo "Install Termux:X11 Android app." >&2; exit 1; }
  [[ -S "$PREFIX/tmp/.X11-unix/X1" ]] || { echo "X11 display :1 is not running." >&2; exit 1; }
}
guest_tool(){
  require_guest; check_x11
  proot-distro login "$NAME" --shared-tmp -- /bin/bash -lc 'export DISPLAY=:1; exec "$1"' archmobile-ui "$1"
}
share_folder(){
  [[ -d "$HOME/storage/shared" ]] || { echo "Run termux-setup-storage in Termux and grant Android storage permission." >&2; exit 1; }
  mkdir -p "$HOME/storage/shared/ArchMobile"
  echo "Shared folder: $HOME/storage/shared/ArchMobile (mounted at /mnt/shared on next guest launch)."
}
clipboard(){
  require_guest; pkg install -y termux-api
  /system/bin/pm path com.termux.api >/dev/null 2>&1 || echo "Install matching Termux:API Android companion app to enable clipboard commands."
  proot-distro login "$NAME" -- /bin/bash -lc '
set -Eeuo pipefail
cat > /usr/local/bin/archmobile-clipboard-paste <<'"'"'EOF'"'"'
#!/usr/bin/env bash
exec /data/data/com.termux/files/usr/bin/termux-clipboard-get "$@"
EOF
cat > /usr/local/bin/archmobile-clipboard-copy <<'"'"'EOF'"'"'
#!/usr/bin/env bash
exec /data/data/com.termux/files/usr/bin/termux-clipboard-set "$@"
EOF
chmod 0755 /usr/local/bin/archmobile-clipboard-paste /usr/local/bin/archmobile-clipboard-copy
'
  echo "Installed explicit clipboard helpers. Continuous X11 clipboard synchronization is not provided."
}
case "$action" in
 install) install_desktop ;; dpi-96|dpi-120|dpi-144) set_dpi ;;
 keyboard) guest_tool xfce4-keyboard-settings ;; mouse) guest_tool xfce4-mouse-settings ;;
 display) guest_tool xfce4-display-settings ;; file-manager) guest_tool thunar ;;
 share) share_folder ;; clipboard) clipboard ;;
 *) echo "Unknown desktop action: $action" >&2; exit 2 ;;
esac
