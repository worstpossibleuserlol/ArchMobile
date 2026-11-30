#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail

command -v termux-x11 >/dev/null 2>&1 || { echo "Termux:X11 companion package is missing. Run Prepare Termux:X11 first." >&2; exit 1; }
command -v proot-distro >/dev/null 2>&1 || { echo "PRoot-Distro is missing. Run Prepare Termux first." >&2; exit 1; }
/system/bin/pm path com.termux.x11 >/dev/null 2>&1 || { echo "Install the Termux:X11 Android app before launching the desktop." >&2; exit 1; }
proot-distro list --quiet | grep -Fxq archmobile || { echo "The ArchMobile container is not installed." >&2; exit 1; }

termux-x11 :1 >/dev/null 2>&1 &
x11_pid=$!
cleanup() { kill "$x11_pid" >/dev/null 2>&1 || true; }
trap cleanup EXIT

# Bring the Android X11 activity to the foreground as well as starting its server.
if ! /system/bin/am start --user 0 -n com.termux.x11/com.termux.x11.MainActivity; then
  echo "Could not open the Termux:X11 Android activity." >&2
  exit 1
fi

socket_path="\${TMPDIR:-$PREFIX/tmp}/.X11-unix/X1"
ready=0
for _ in {1..30}; do
  if [[ -S "$socket_path" ]]; then ready=1; break; fi
  if ! kill -0 "$x11_pid" >/dev/null 2>&1; then
    echo "Termux:X11 stopped before its display socket became ready." >&2
    exit 1
  fi
  sleep 1
done
if [[ "$ready" -ne 1 ]]; then
  echo "Timed out waiting for the Termux:X11 display socket at $socket_path." >&2
  exit 1
fi

# --shared-tmp is required by Termux:X11; it exposes the Termux X socket at /tmp.
proot-distro login archmobile --shared-tmp -- /bin/bash -lc 'export DISPLAY=:1; exec dbus-run-session -- xfce4-session'
