#!/usr/bin/env bash
set -Eeuo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="$root/app/src/main/assets/scripts/92-desktop-center.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

export HOME="$tmp/home"
mkdir -p "$HOME"
ARCHMOBILE_ACTION=dpi-120 bash "$script" > "$tmp/dpi.log"
cfg="$HOME/.config/archmobile/desktop.conf"
[[ -s "$cfg" ]]
grep -q '^DPI=120$' "$cfg"
[[ "$(stat -c %a "$cfg")" == 600 ]]

# A predictable legacy .tmp symlink must not be followed by the atomic writer.
outside_target="$tmp/outside-dpi-target"
ln -s "$outside_target" "$cfg.tmp"
ARCHMOBILE_ACTION=dpi-144 bash "$script" > "$tmp/dpi-144.log"
[[ ! -e "$outside_target" ]]
grep -q '^DPI=144$' "$cfg"

# A settings parent that escapes HOME must be rejected before any writes.
escape_home="$tmp/escape-home"
outside_home="$tmp/outside-home"
mkdir -p "$escape_home" "$outside_home"
ln -s "$outside_home" "$escape_home/.config"
if HOME="$escape_home" ARCHMOBILE_ACTION=dpi-96 bash "$script" > "$tmp/escape.log" 2>&1; then
  echo "Desktop Center unexpectedly wrote through a symlinked settings parent" >&2
  exit 1
fi
[[ ! -e "$outside_home/archmobile/desktop.conf" ]]
grep -q 'must remain inside Termux HOME' "$tmp/escape.log"

echo "ArchMobile Desktop Center settings safety tests passed."
