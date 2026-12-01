#!/usr/bin/env bash
set -Eeuo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="$root/app/src/main/assets/scripts/91-runtime-center.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home" PREFIX="$tmp/prefix" MOCK_ROOT="$tmp/fakeroot"
export RESTORE_MARKER="$tmp/restored" CACHE_MARKER="$tmp/cache-cleaned"
mkdir -p "$HOME" "$PREFIX/tmp" "$PREFIX/var/lib/archmobile" \
  "$PREFIX/var/lib/proot-distro/containers/archmobile/rootfs" \
  "$PREFIX/var/log/archmobile" "$tmp/bin"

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
    if [[ "${MOCK_BACKUP_FAIL:-0}" == 1 ]]; then
      printf 'partial backup\n' > "$out"
      exit 1
    fi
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

# A successful backup is verified and published under its final filename.
ARCHMOBILE_ACTION=backup bash "$script" > "$tmp/backup.log"
backup="$(find "$HOME/ArchMobileBackups" -maxdepth 1 -type f -name 'archmobile-20*.tar.gz' | head -n1)"
[[ -s "$backup" ]]
gzip -t "$backup"
tar -tzf "$backup" | grep -q '^archmobile/rootfs/marker must remove its partial temporary file and preserve the valid latest backup.
if ARCHMOBILE_ACTION=backup MOCK_BACKUP_FAIL=1 bash "$script" > "$tmp/backup-failed.log" 2>&1; then
  echo "backup unexpectedly succeeded when PRoot-Distro was forced to fail" >&2
  exit 1
fi
grep -q 'incomplete temporary archive was removed' "$tmp/backup-failed.log"
! find "$HOME/ArchMobileBackups" -maxdepth 1 -type f -name '*.partial.tar.gz' | grep -q .
[[ "$(find "$HOME/ArchMobileBackups" -maxdepth 1 -type f -name 'archmobile-20*.tar.gz' | wc -l)" -eq 1 ]]

# Export takes maintenance locks and verifies both source and copied archive.
mkdir -p "$HOME/storage/shared"
ARCHMOBILE_ACTION=export bash "$script" > "$tmp/export.log"
exported="$HOME/storage/shared/Download/ArchMobileBackups/$(basename "$backup")"
[[ -s "$exported" ]]
gzip -t "$exported"
tar -tzf "$exported" | grep -q '^archmobile/rootfs/marker$'
grep -q 'Exported and verified backup' "$tmp/export.log"

# Restore makes a safety backup before replacing the guest.
ARCHMOBILE_ACTION=restore bash "$script" > "$tmp/restore.log"
[[ -s "$RESTORE_MARKER" ]]
grep -q 'archmobile-before-restore-' "$tmp/restore.log"
find "$HOME/ArchMobileBackups" -maxdepth 1 -type f -name 'archmobile-before-restore-*.tar.gz' | grep -q .

# Maintenance is blocked while the ArchMobile session is active.
export MOCK_ACTIVE=1
if ARCHMOBILE_ACTION=backup bash "$script" > "$tmp/blocked.log" 2>&1; then
  echo "backup unexpectedly ran during an active session" >&2
  exit 1
fi
grep -q 'session is active' "$tmp/blocked.log"
unset MOCK_ACTIVE

# Cache cleanup only uses the orphan-only PRoot-Distro operation.
ARCHMOBILE_ACTION=cleanup bash "$script" > "$tmp/cleanup.log"
[[ -s "$CACHE_MARKER" ]]
grep -q '^cleaned$' "$CACHE_MARKER"
# Backup directory symlinks must never redirect writes outside Termux HOME.
escape_home="$tmp/escape-home"
escape_target="$tmp/escape-target"
mkdir -p "$escape_home" "$escape_target"
ln -s "$escape_target" "$escape_home/ArchMobileBackups"
if HOME="$escape_home" ARCHMOBILE_ACTION=backup bash "$script" > "$tmp/backup-symlink.log" 2>&1; then
  echo "Runtime Center unexpectedly wrote backups through a symlinked backup directory" >&2
  exit 1
fi
grep -q 'symlinked ArchMobile backup directory' "$tmp/backup-symlink.log"
[[ -z "$(find "$escape_target" -mindepth 1 -print -quit)" ]]

# Symlinked backup archives are ignored when selecting the latest backup.
link_home="$tmp/link-home"
mkdir -p "$link_home/ArchMobileBackups"
printf 'outside archive must not be consumed\n' > "$tmp/outside-archive.tar.gz"
ln -s "$tmp/outside-archive.tar.gz" "$link_home/ArchMobileBackups/archmobile-2099T000000Z-1.tar.gz"
HOME="$link_home" ARCHMOBILE_ACTION=status bash "$script" > "$tmp/link-status.log"
grep -q 'Latest backup: none' "$tmp/link-status.log"

# Refuse a valid gzip tarball whose member path escapes the PRoot backup root.
bad_home="$tmp/bad-archive-home"
bad_tree="$tmp/bad-archive-tree"
mkdir -p "$bad_home/ArchMobileBackups" "$bad_tree/archmobile/rootfs"
printf 'rootfs marker\n' > "$bad_tree/archmobile/rootfs/marker"
printf 'must not escape\n' > "$bad_tree/outside"
bad_archive="$bad_home/ArchMobileBackups/archmobile-2099T000000Z-2.tar.gz"
: > "$RESTORE_MARKER"
tar -czf "$bad_archive" -C "$bad_tree" \
  --transform='s#^outside$#archmobile/../outside#' \
  outside archmobile/rootfs/marker
if HOME="$bad_home" ARCHMOBILE_ACTION=restore bash "$script" > "$tmp/bad-archive.log" 2>&1; then
  echo "Runtime Center unexpectedly accepted a backup containing a parent traversal path" >&2
  exit 1
fi
grep -q 'paths outside the ArchMobile backup root' "$tmp/bad-archive.log"
[[ ! -s "$RESTORE_MARKER" ]]

echo "ArchMobile Runtime Center safety tests passed."

ARCHMOBILE_ACTION=list-backups bash "$script" > "$tmp/backup-list.log"
grep -q 'Backup files found: 1' "$tmp/backup-list.log"
grep -q "$(basename "$backup")" "$tmp/backup-list.log"
ARCHMOBILE_ACTION=verify-latest bash "$script" > "$tmp/verify-latest.log"
grep -q 'Latest backup archive passed gzip and member-path validation' "$tmp/verify-latest.log"

# A failed backup must remove its partial temporary file and preserve the valid latest backup.
if ARCHMOBILE_ACTION=backup MOCK_BACKUP_FAIL=1 bash "$script" > "$tmp/backup-failed.log" 2>&1; then
  echo "backup unexpectedly succeeded when PRoot-Distro was forced to fail" >&2
  exit 1
fi
grep -q 'incomplete temporary archive was removed' "$tmp/backup-failed.log"
! find "$HOME/ArchMobileBackups" -maxdepth 1 -type f -name '*.partial.tar.gz' | grep -q .
[[ "$(find "$HOME/ArchMobileBackups" -maxdepth 1 -type f -name 'archmobile-20*.tar.gz' | wc -l)" -eq 1 ]]

# Export takes maintenance locks and verifies both source and copied archive.
mkdir -p "$HOME/storage/shared"
ARCHMOBILE_ACTION=export bash "$script" > "$tmp/export.log"
exported="$HOME/storage/shared/Download/ArchMobileBackups/$(basename "$backup")"
[[ -s "$exported" ]]
gzip -t "$exported"
tar -tzf "$exported" | grep -q '^archmobile/rootfs/marker$'
grep -q 'Exported and verified backup' "$tmp/export.log"

# Restore makes a safety backup before replacing the guest.
ARCHMOBILE_ACTION=restore bash "$script" > "$tmp/restore.log"
[[ -s "$RESTORE_MARKER" ]]
grep -q 'archmobile-before-restore-' "$tmp/restore.log"
find "$HOME/ArchMobileBackups" -maxdepth 1 -type f -name 'archmobile-before-restore-*.tar.gz' | grep -q .

# Maintenance is blocked while the ArchMobile session is active.
export MOCK_ACTIVE=1
if ARCHMOBILE_ACTION=backup bash "$script" > "$tmp/blocked.log" 2>&1; then
  echo "backup unexpectedly ran during an active session" >&2
  exit 1
fi
grep -q 'session is active' "$tmp/blocked.log"
unset MOCK_ACTIVE

# Cache cleanup only uses the orphan-only PRoot-Distro operation.
ARCHMOBILE_ACTION=cleanup bash "$script" > "$tmp/cleanup.log"
[[ -s "$CACHE_MARKER" ]]
grep -q '^cleaned$' "$CACHE_MARKER"
# Backup directory symlinks must never redirect writes outside Termux HOME.
escape_home="$tmp/escape-home"
escape_target="$tmp/escape-target"
mkdir -p "$escape_home" "$escape_target"
ln -s "$escape_target" "$escape_home/ArchMobileBackups"
if HOME="$escape_home" ARCHMOBILE_ACTION=backup bash "$script" > "$tmp/backup-symlink.log" 2>&1; then
  echo "Runtime Center unexpectedly wrote backups through a symlinked backup directory" >&2
  exit 1
fi
grep -q 'symlinked ArchMobile backup directory' "$tmp/backup-symlink.log"
[[ -z "$(find "$escape_target" -mindepth 1 -print -quit)" ]]

# Symlinked backup archives are ignored when selecting the latest backup.
link_home="$tmp/link-home"
mkdir -p "$link_home/ArchMobileBackups"
printf 'outside archive must not be consumed\n' > "$tmp/outside-archive.tar.gz"
ln -s "$tmp/outside-archive.tar.gz" "$link_home/ArchMobileBackups/archmobile-2099T000000Z-1.tar.gz"
HOME="$link_home" ARCHMOBILE_ACTION=status bash "$script" > "$tmp/link-status.log"
grep -q 'Latest backup: none' "$tmp/link-status.log"

# Refuse a valid gzip tarball whose member path escapes the PRoot backup root.
bad_home="$tmp/bad-archive-home"
bad_tree="$tmp/bad-archive-tree"
mkdir -p "$bad_home/ArchMobileBackups" "$bad_tree/archmobile/rootfs"
printf 'rootfs marker\n' > "$bad_tree/archmobile/rootfs/marker"
printf 'must not escape\n' > "$bad_tree/outside"
bad_archive="$bad_home/ArchMobileBackups/archmobile-2099T000000Z-2.tar.gz"
: > "$RESTORE_MARKER"
tar -czf "$bad_archive" -C "$bad_tree" \
  --transform='s#^outside$#archmobile/../outside#' \
  outside archmobile/rootfs/marker
if HOME="$bad_home" ARCHMOBILE_ACTION=restore bash "$script" > "$tmp/bad-archive.log" 2>&1; then
  echo "Runtime Center unexpectedly accepted a backup containing a parent traversal path" >&2
  exit 1
fi
grep -q 'paths outside the ArchMobile backup root' "$tmp/bad-archive.log"
[[ ! -s "$RESTORE_MARKER" ]]

echo "ArchMobile Runtime Center safety tests passed."
