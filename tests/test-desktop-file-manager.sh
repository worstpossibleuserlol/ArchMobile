#!/usr/bin/env bash
set -Eeuo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="$root/app/src/main/assets/scripts/92-desktop-center.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/home" "$tmp/prefix/tmp/.X11-unix" "$tmp/host-bin" "$tmp/guest-bin"
export HOME="$tmp/home" PREFIX="$tmp/prefix"
export GUEST_HOME="$tmp/guest-home" GUEST_BIN="$tmp/guest-bin"
mkdir -p "$GUEST_HOME"

python3 - "$PREFIX/tmp/.X11-unix/X1" <<'PY'
import socket, sys
sock = socket.socket(socket.AF_UNIX)
sock.bind(sys.argv[1])
sock.close()
PY

cat > "$tmp/host-bin/proot-distro" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
case "$1" in
  list) echo archmobile ;;
  login)
    shift
    while [[ "${1:-}" != "--" && $# -gt 0 ]]; do shift; done
    [[ "${1:-}" == "--" ]] || exit 80
    shift
    [[ "${1:-}" == "/bin/bash" ]] || exit 81
    shift
    [[ "${1:-}" == "-lc" ]] || exit 82
    shift
    command_text="${1:-}"
    shift || true
    argv0="${1:-archmobile-file-manager}"
    shift || true
    env HOME="$GUEST_HOME" PATH="$GUEST_BIN:/usr/bin:/bin" \
      /bin/bash -c "$command_text" "$argv0" "$@"
    ;;
  *) echo "unexpected proot-distro call: $*" >&2; exit 90 ;;
esac
MOCK
cat > "$tmp/host-bin/termux-x11" <<'MOCK'
#!/usr/bin/env bash
exit 0
MOCK
cat > "$tmp/host-bin/pm" <<'MOCK'
#!/usr/bin/env bash
[[ "$1" == path && "$2" == com.termux.x11 ]]
MOCK
cat > "$tmp/guest-bin/thunar" <<'MOCK'
#!/usr/bin/env bash
if [[ "${MOCK_THUNAR_FAIL:-0}" == 1 ]]; then exit 1; fi
printf 'thunar %s\n' "$*" >> "$MANAGER_LOG"
MOCK
cat > "$tmp/guest-bin/pcmanfm" <<'MOCK'
#!/usr/bin/env bash
printf 'pcmanfm %s\n' "$*" >> "$MANAGER_LOG"
MOCK
chmod +x "$tmp/host-bin/"* "$tmp/guest-bin/"*
export MANAGER_LOG="$tmp/manager.log"
export PATH="$tmp/host-bin:/usr/bin:/bin" ARCHMOBILE_PM_BIN="$tmp/host-bin/pm"

ARCHMOBILE_ACTION=file-manager bash "$script" > "$tmp/thunar.log"
grep -Fq "thunar $GUEST_HOME" "$MANAGER_LOG"

: > "$MANAGER_LOG"
MOCK_THUNAR_FAIL=1 ARCHMOBILE_ACTION=file-manager bash "$script" > "$tmp/pcmanfm.log"
grep -Fq "pcmanfm $GUEST_HOME" "$MANAGER_LOG"

rm "$tmp/guest-bin/thunar" "$tmp/guest-bin/pcmanfm"
if ARCHMOBILE_ACTION=file-manager bash "$script" > "$tmp/missing.log" 2>&1; then
  echo "Desktop Center unexpectedly succeeded without a graphical file manager." >&2
  exit 1
fi
grep -Fq 'No graphical file manager is installed' "$tmp/missing.log"

echo "ArchMobile Desktop Center Thunar/PCManFM fallback tests passed."
