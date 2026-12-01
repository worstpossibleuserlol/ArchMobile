#!/usr/bin/env bash
set -Eeuo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="$root/app/src/main/assets/scripts/86-open-file-manager.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin"
target="$tmp/project"
mkdir -p "$target"
export MANAGER_LOG="$tmp/manager.log"

cat > "$tmp/bin/thunar" <<'MOCK'
#!/usr/bin/env bash
if [[ "${MOCK_THUNAR_FAIL:-0}" == 1 ]]; then
  exit 1
fi
printf 'thunar %s\n' "$*" >> "$MANAGER_LOG"
MOCK
cat > "$tmp/bin/pcmanfm" <<'MOCK'
#!/usr/bin/env bash
printf 'pcmanfm %s\n' "$*" >> "$MANAGER_LOG"
MOCK
cat > "$tmp/bin/nnn" <<'MOCK'
#!/usr/bin/env bash
printf 'nnn %s\n' "$*" >> "$MANAGER_LOG"
MOCK
chmod +x "$tmp/bin/"*
export PATH="$tmp/bin:/usr/bin:/bin"

DISPLAY=:1 bash "$script" "$target"
grep -Fq "thunar $target" "$MANAGER_LOG"

: > "$MANAGER_LOG"
DISPLAY=:1 MOCK_THUNAR_FAIL=1 bash "$script" "$target" 2> "$tmp/fallback.log"
grep -Fq "pcmanfm $target" "$MANAGER_LOG"

: > "$MANAGER_LOG"
env -u DISPLAY bash "$script" "$target"
grep -Fq "nnn $target" "$MANAGER_LOG"

if bash "$script" "$tmp/missing" > "$tmp/missing.log" 2>&1; then
  echo "The file manager unexpectedly accepted a missing target." >&2
  exit 1
fi
grep -Fq 'does not exist' "$tmp/missing.log"

echo "ArchMobile graphical and terminal file-manager selection tests passed."
