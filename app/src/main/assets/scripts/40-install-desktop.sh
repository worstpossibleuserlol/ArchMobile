#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail

if ! proot-distro list --quiet | grep -Fxq archmobile; then
  echo "The ArchMobile container is not installed yet." >&2
  exit 1
fi

proot-distro login archmobile -- /bin/bash -lc '
set -Eeuo pipefail
if command -v xfce4-session >/dev/null 2>&1 && command -v thunar >/dev/null 2>&1 && command -v dbus-run-session >/dev/null 2>&1; then
  echo "The offline XFCE desktop and Thunar are already installed."
else
  pacman -Syu --needed --noconfirm xfce4 xfce4-goodies thunar dbus
fi
'
echo "XFCE is ready. Install the Termux:X11 Android companion app and relaunch ArchMobile to open the desktop."
