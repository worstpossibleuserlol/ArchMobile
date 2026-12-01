#!/usr/bin/env bash
set -Eeuo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="$root/app/src/main/assets/scripts/91-runtime-center.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home" PREFIX="$tmp/prefix" MOCK_ROOT="$tmp/fakeroot"
export RESTORE_MARKER="$tmp/restored" CACHE_MARKER="$tmp/cache-cleaned"
mkdir -p "$HOME" "$PREFIX/tmp" "$PREFIX/var/lib/archmobile" "$PREFIX/var/lib/proot-distro/containers/archmobile/rootfs" "$PREFIX/var/log/archmobile" "$tmp/bin"
cat > "$tmp/bin/proot-distro" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
case "$1" in
  --version) echo "PRoot-Distro test version" ;;
  list) [[ "$2" == "--quiet" ]] && echo archmobile ;;
  ps)
    echo "PID NAME"
    if [[ "${MOCK_ACTIVE:-0}" == 1 ]]; then echo "4242 archmobile"; fi
    ;;
  login) echo "mock guest command completed" ;;
  backup)
    out=""
    while (($#)); do
      if [[ "$1" == "--output" ]]; then out="$2"; shift 2; else shift; fi
    done
    [[ -n "$out" ]]
    mkdir -p "$MOCK_ROOT/archmobile/rootfs"
    printf 'mock rootfs\n' > "$MOCK_ROOT/archmobile/rootfs/marker"
    tar -czf "$out" -C "$MOCK_ROOT" archmobile
    ;;
  restore)
    [[ -f "$2" ]]
    printf '%s\n' "$2" > "$RESTORE_MARKER"
    ;;
  clear-cache)
    if [[ "${2:-}" == "--help" ]]; then echo "--orphan"
    elif [[ "${2:-}" == "--orphan" ]]; then echo cleaned >> "$CACHE_MARKER"
    else echo "unsafe whole-cache clear rejected by test double" >&2; exit 9
    fi
    ;;
  *) echo "unexpected proot-distro arguments: $*" >&2; exit 8 ;;
esac
MOCK
chmod +x "$tmp/bin/proot-distro"
export PATH="$tmp/bin:$PATH"
printf 'rootfs marker\n' > "$PREFIX/var/lib/proot-distro/containers/archmobile/rootfs/marker"
ARCHMOBILE_ACTION=backup bash "$script" > "$tmp/backup.log"
backup="$(find "$HOME/ArchMobileBackups" -maxdepth 1 -type f -name 'archmobile-20*.tar.gz' | head -n1)"
[[ -s "$backup" ]]
gzip -t "$backup"
tar -tzf "$backup" | grep -q '^archmobile/rootfs/markerARCHMOBILE_ACTION=restore bash "$script" > "$tmp/restore.log"
[[ -s "$RESTORE_MARKER" ]]
grep -q 'archmobile-before-restore-' "$tmp/restore.log"
find "$HOME/ArchMobileBackups" -maxdepth 1 -type f -name 'archmobile-before-restore-*.tar.gz' | grep -q .
export MOCK_ACTIVE=1
if ARCHMOBILE_ACTION=backup bash "$script" > "$tmp/blocked.log" 2>&1; then
  echo "backup unexpectedly ran during an active session" >&2
  exit 1
fi
grep -q 'session is active' "$tmp/blocked.log"
unset MOCK_ACTIVE
ARCHMOBILE_ACTION=cleanup bash "$script" > "$tmp/cleanup.log"
[[ -s "$CACHE_MARKER" ]]
grep -q '^cleaned$' "$CACHE_MARKER"
echo "ArchMobile Runtime Center safety tests passed."


mkdir -p "$HOME/storage/shared"
ARCHMOBILE_ACTION=export bash "$script" > "$tmp/export.log"
exported="$HOME/storage/shared/Download/ArchMobileBackups/$(basename "$backup")"
[[ -s "$exported" ]]
gzip -t "$exported"
tar -tzf "$exported" | grep -q '^archmobile/rootfs/markerARCHMOBILE_ACTION=restore bash "$script" > "$tmp/restore.log"
[[ -s "$RESTORE_MARKER" ]]
grep -q 'archmobile-before-restore-' "$tmp/restore.log"
find "$HOME/ArchMobileBackups" -maxdepth 1 -type f -name 'archmobile-before-restore-*.tar.gz' | grep -q .
export MOCK_ACTIVE=1
if ARCHMOBILE_ACTION=backup bash "$script" > "$tmp/blocked.log" 2>&1; then
  echo "backup unexpectedly ran during an active session" >&2
  exit 1
fi
grep -q 'session is active' "$tmp/blocked.log"
unset MOCK_ACTIVE
ARCHMOBILE_ACTION=cleanup bash "$script" > "$tmp/cleanup.log"
[[ -s "$CACHE_MARKER" ]]
grep -q '^cleaned$' "$CACHE_MARKER"
echo "ArchMobile Runtime Center safety tests passed."

grep -q 'Exported and verified backup' "$tmp/export.log"
ARCHMOBILE_ACTION=restore bash "$script" > "$tmp/restore.log"
[[ -s "$RESTORE_MARKER" ]]
grep -q 'archmobile-before-restore-' "$tmp/restore.log"
find "$HOME/ArchMobileBackups" -maxdepth 1 -type f -name 'archmobile-before-restore-*.tar.gz' | grep -q .
export MOCK_ACTIVE=1
if ARCHMOBILE_ACTION=backup bash "$script" > "$tmp/blocked.log" 2>&1; then
  echo "backup unexpectedly ran during an active session" >&2
  exit 1
fi
grep -q 'session is active' "$tmp/blocked.log"
unset MOCK_ACTIVE
ARCHMOBILE_ACTION=cleanup bash "$script" > "$tmp/cleanup.log"
[[ -s "$CACHE_MARKER" ]]
grep -q '^cleaned$' "$CACHE_MARKER"
echo "ArchMobile Runtime Center safety tests passed."
