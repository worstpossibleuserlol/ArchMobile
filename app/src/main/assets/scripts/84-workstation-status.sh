#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail

readonly CONTAINER_NAME=archmobile

command -v proot-distro >/dev/null 2>&1 || {
  echo "Run this command from Termux." >&2
  exit 1
}

proot-distro login "$CONTAINER_NAME" -- /bin/bash -lc '
set -Eeuo pipefail
echo "ArchMobile · bundled workstation profile"
echo
if [[ -r /var/lib/archmobile/bundled-package-count ]]; then
  printf "Packages in the bundled image: "
  cat /var/lib/archmobile/bundled-package-count
else
  echo "Package inventory: not recorded (older or manually upgraded image)"
fi
echo
echo "Core workstation commands:"
for command_name in bash pacman git python3 gcc make cmake ninja curl wget rsync tmux btop fastfetch fzf bat nnn; do
  if command -v "$command_name" >/dev/null 2>&1; then
    printf "  [ok] %s\n" "$command_name"
  else
    printf "  [--] %s\n" "$command_name"
  fi
done
echo
echo "Desktop applications:"
for command_name in xfce4-session thunar mousepad ristretto parole firefox soffice gimp inkscape vlc; do
  if command -v "$command_name" >/dev/null 2>&1; then
    printf "  [ok] %s\n" "$command_name"
  else
    printf "  [--] %s (not included in this repository snapshot)\n" "$command_name"
  fi
done
echo
echo "The optional desktop launches automatically when Termux:X11 is installed."
echo "Use the Arch App Store to install or update additional ARM64 applications."
'
