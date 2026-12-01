#!/usr/bin/env bash
set -Eeuo pipefail
trap 'status=$?; printf "Bundled rootfs test failed at line %s (exit %s)\\n" "$LINENO" "$status" >&2' ERR
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="$root/app/src/main/assets/scripts/79-prepare-archmobile.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/home/storage/shared/Download/ArchMobile" "$tmp/termux" "$tmp/state"
export HOME="$tmp/home" PREFIX="$tmp/termux" MOCK_STATE="$tmp/state"
export ARCHMOBILE_STATUS_TOKEN=mock-token
export PATH="$tmp/bin:$PATH"
cat > "$tmp/bin/uname" <<'MOCK'
#!/usr/bin/env bash
[[ "${1:-}" == "-m" ]] && { echo aarch64; exit 0; }
exec /usr/bin/uname "$@"
MOCK
cat > "$tmp/bin/pkg" <<'MOCK'
#!/usr/bin/env bash
echo "unexpected pkg call: $*" >&2
exit 90
MOCK
cat > "$tmp/bin/proot-distro" <<'MOCK'
#!/usr/bin/env bash
case "$1" in
  ps) echo "PID CONTAINER" ;;
  list) [[ ! -f "$MOCK_STATE/installed" ]] || echo archmobile ;;
  install)
    [[ "$2" == "--name" && "$3" == "archmobile" ]] || exit 91
    [[ "$4" == "--architecture" && "$5" == "aarch64" ]] || exit 92
    [[ -r "$6" ]] || exit 93
    echo "$*" >> "$MOCK_STATE/install.log"
    touch "$MOCK_STATE/installed"
    ;;
  login) [[ "$2" == "archmobile" ]] || exit 94 ;;
  *) echo "unexpected proot-distro action: $*" >&2; exit 95 ;;
esac
MOCK
chmod +x "$tmp/bin/"*
ARCHIVE="$HOME/storage/shared/Download/ArchMobile/ArchLinuxARM-aarch64-latest.tar.gz"
CHECKSUM="$ARCHIVE.sha256"
mv "$HOME/storage/shared" "$HOME/storage/shared.off"
set +e
bash "$script" >"$tmp/no-storage.out" 2>&1
no_storage_status=$?
set -e
[[ "$no_storage_status" -eq 26 ]] || {
  echo "Expected storage-required status 26; received $no_storage_status" >&2
  cat "$tmp/no-storage.out" >&2
  exit 1
}
grep -Fq 'termux-setup-storage' "$tmp/no-storage.out"
mv "$HOME/storage/shared.off" "$HOME/storage/shared"
# Existing-but-unreadable staged files are a storage-permission problem, not a missing-rootfs case.
printf 'mock-rootfs-archive\n' | gzip -c > "$ARCHIVE"
printf 'mock-checksum\n' > "$CHECKSUM"
chmod 000 "$ARCHIVE" "$CHECKSUM"
set +e
bash "$script" > "$tmp/unreadable.out" 2>&1
unreadable_status=$?
set -e
chmod 600 "$ARCHIVE" "$CHECKSUM"
[[ "$unreadable_status" -eq 26 ]] || {
  echo "Expected unreadable archive status 26; received $unreadable_status" >&2
  cat "$tmp/unreadable.out" >&2
  exit 1
}
grep -Fq 'cannot read the staged Linux archive' "$tmp/unreadable.out"
rm -f "$ARCHIVE" "$CHECKSUM"

set +e
bash "$script" >"$tmp/no-archive.out" 2>&1
no_archive_status=$?
set -e
[[ "$no_archive_status" -eq 25 ]] || {
  echo "Expected rootfs-required status 25; received $no_archive_status" >&2
  cat "$tmp/no-archive.out" >&2
  exit 1
}
grep -Fq 'filesystem needs to be staged again' "$tmp/no-archive.out"
! grep -Fq 'curl ' "$script"
printf 'mock-rootfs-archive\n' | gzip -c > "$ARCHIVE"
(cd "$(dirname "$ARCHIVE")" && sha256sum "$(basename "$ARCHIVE")" > "$(basename "$CHECKSUM")")
bash "$script" > "$tmp/success.out" 2>&1
grep -Fq 'install --name archmobile --architecture aarch64' "$MOCK_STATE/install.log"
[[ ! -e "$ARCHIVE" && ! -e "$CHECKSUM" ]]
[[ -f "$MOCK_STATE/installed" ]]
mv "$HOME/storage/shared" "$HOME/storage/shared.off"
bash "$script" > "$tmp/reuse.out" 2>&1
grep -Fq 'Existing Arch Linux ARM64 container found; preserving its data.' "$tmp/reuse.out"
mv "$HOME/storage/shared.off" "$HOME/storage/shared"
rm -f "$MOCK_STATE/installed" "$ARCHIVE" "$CHECKSUM"
set +e
bash "$script" > "$tmp/stale-container.out" 2>&1
stale_status=$?
set -e
[[ "$stale_status" -eq 25 ]] || {
  echo "A missing container with a stale imported flag should request rootfs staging (25), not fail generically." >&2
  cat "$tmp/stale-container.out" >&2
  exit 1
}
grep -Fq 'rootfs-required' "$tmp/stale-container.out"
printf 'valid gzip content\n' | gzip -c > "$ARCHIVE"
printf '%064d  %s\n' 0 "$(basename "$ARCHIVE")" > "$CHECKSUM"
if bash "$script" > "$tmp/bad-checksum.out" 2>&1; then
  echo "Preparation unexpectedly accepted a rootfs checksum mismatch." >&2
  exit 1
fi
grep -Fq 'failed SHA-256 verification' "$tmp/bad-checksum.out"
[[ -s "$ARCHIVE" ]]

main_activity="$root/app/src/main/java/com/worstpossibleuserlol/archmobile/MainActivity.java"
grep -Fq 'ROOTFS_ASSET = "ArchLinuxARM-aarch64-latest.rootfs";' "$main_activity"
grep -Fq 'getAssets().open("rootfs/" + ROOTFS_ASSET)' "$main_activity"
grep -Fq '!ROOTFS_ASSET.equals(matcher.group(2))' "$main_activity"

echo "Bundled Arch Linux rootfs import and integrity tests passed."
