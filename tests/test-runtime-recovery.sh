#!/usr/bin/env bash
set -Eeuo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="$root/app/src/main/assets/scripts/96-runtime-recovery.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export PREFIX="$tmp/prefix" HOME="$tmp/home"
export ARCHMOBILE_STATE_DIR="$tmp/state" ARCHMOBILE_LOG_DIR="$tmp/logs"
export ARCHMOBILE_ROOTFS="$tmp/rootfs" ARCHMOBILE_STAGING_ROOT="$tmp/staging" MOCK_GUEST_MARKER="$tmp/guest-marker"
export ARCHMOBILE_DOWNLOAD_DIR="$tmp/downloads/ArchMobile"
mkdir -p "$PREFIX/bin" "$HOME" "$ARCHMOBILE_STATE_DIR" "$ARCHMOBILE_LOG_DIR" "$ARCHMOBILE_ROOTFS" "$ARCHMOBILE_STAGING_ROOT" "$ARCHMOBILE_DOWNLOAD_DIR"
printf "keep user data\n" > "$ARCHMOBILE_ROOTFS/user-data"
cat > "$PREFIX/bin/proot-distro" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
case "$1" in
  --version) echo "PRoot-Distro mock" ;;
  ps)
    echo "PID NAME"
    if [[ "${MOCK_ACTIVE:-0}" == 1 ]]; then echo "4242 archmobile"; fi
    ;;
  list) echo archmobile ;;
  login)
    [[ "${MOCK_CORE_BROKEN:-0}" != 1 ]] || exit 1
    if [[ "$*" == *"test -f /var/lib/archmobile/.initialized"* ]]; then
      [[ "${MOCK_MARKER:-0}" == 1 ]] && exit 0 || exit 1
    fi
    if [[ "$*" == *"pacman-key --init"* ]]; then
      printf "repaired\n" > "$MOCK_GUEST_MARKER"
    fi
    echo "mock guest operation"
    ;;
  *) echo "unexpected PRoot-Distro call: $*" >&2; exit 9 ;;
esac
MOCK
chmod +x "$PREFIX/bin/proot-distro"
cat > "$PREFIX/bin/flock" <<'MOCK'
#!/usr/bin/env bash
exit 0
MOCK
chmod +x "$PREFIX/bin/flock"
export PATH="$PREFIX/bin:$PATH"
mkdir -p "$ARCHMOBILE_STAGING_ROOT/archmobile-rootfs.recent" "$ARCHMOBILE_STAGING_ROOT/archmobile-rootfs.old"
touch -d '2 days ago' "$ARCHMOBILE_STAGING_ROOT/archmobile-rootfs.old"
ARCHMOBILE_ACTION=inspect bash "$script" > "$tmp/inspect.log"
grep -q 'Container registration: present' "$tmp/inspect.log"
grep -q 'First-boot marker: missing' "$tmp/inspect.log"
ARCHMOBILE_ACTION=repair-first-boot MOCK_MARKER=0 bash "$script" > "$tmp/repair.log"
grep -q 'without replacing the rootfs' "$tmp/repair.log"
[[ -s "$MOCK_GUEST_MARKER" ]]
archive="$ARCHMOBILE_DOWNLOAD_DIR/ArchLinuxARM-aarch64-latest.tar.gz"
checksum="$archive.sha256"
printf 'stale rootfs archive\n' > "$archive"
printf 'stale checksum\n' > "$checksum"
touch -d '2 days ago' "$archive" "$checksum"
ARCHMOBILE_ACTION=clean-stale-downloads bash "$script" > "$tmp/clean.log"
[[ -d "$ARCHMOBILE_STAGING_ROOT/archmobile-rootfs.recent" ]]
[[ ! -e "$ARCHMOBILE_STAGING_ROOT/archmobile-rootfs.old" ]]
[[ ! -e "$archive" && ! -e "$checksum" ]]
grep -q 'Removing abandoned rootfs download older than 24 hours' "$tmp/clean.log"
printf 'recent rootfs archive\n' > "$archive"
printf 'recent checksum\n' > "$checksum"
ARCHMOBILE_ACTION=clean-stale-downloads bash "$script" > "$tmp/clean-recent.log"
[[ -s "$archive" && -s "$checksum" ]]
grep -q 'Keeping recent rootfs download' "$tmp/clean-recent.log"
[[ -d "$ARCHMOBILE_ROOTFS" ]]
grep -q 'keep user data' "$ARCHMOBILE_ROOTFS/user-data"
if ARCHMOBILE_ACTION=repair-first-boot MOCK_CORE_BROKEN=1 bash "$script" > "$tmp/broken.log" 2>&1; then
  echo "repair unexpectedly accepted a broken guest core" >&2
  exit 1
fi
grep -q 'Automatic repair stopped' "$tmp/broken.log"
if ARCHMOBILE_ACTION=inspect MOCK_ACTIVE=1 bash "$script" > "$tmp/active.log" 2>&1; then
  echo "recovery unexpectedly ran during an active session" >&2
  exit 1
fi
grep -q 'session is active' "$tmp/active.log"
echo "ArchMobile Runtime Recovery tests passed."
