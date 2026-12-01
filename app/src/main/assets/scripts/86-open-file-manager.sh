#!/usr/bin/env bash
set -Eeuo pipefail

target="${1:-$HOME}"
[[ -e "$target" ]] || {
  echo "The requested file or directory does not exist: $target" >&2
  exit 2
}

# Prefer an installed graphical manager when the guest has an X11 display.
# Keep nnn as the no-desktop fallback; neither GUI manager is a hard dependency.
if [[ -n "${DISPLAY:-}" ]]; then
  for manager in thunar pcmanfm; do
    if command -v "$manager" >/dev/null 2>&1; then
      if "$manager" "$target"; then
        exit 0
      fi
      printf 'ArchMobile: %s could not open the requested location; trying the next manager.\n' "$manager" >&2
    fi
  done
fi

command -v nnn >/dev/null 2>&1 || {
  echo "No usable file manager is installed. Install nnn for terminal browsing, or Thunar/PCManFM for the desktop." >&2
  exit 1
}
exec nnn "$target"
