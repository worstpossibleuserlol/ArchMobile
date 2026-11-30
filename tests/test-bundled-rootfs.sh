#!/usr/bin/env bash
set -Eeuo pipefail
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
if bash "$script" >"$tmp/no-storage.out" 2>&1; then
  echo "Preparation unexpectedly succeeded without Termux shared storage." >&2
  exit 1
fi
grep -Fq 'termux-setup-storage' "$tmp/no-storage.out"
mv "$HOME/storage/shared.off" "$HOME/storage/shared"
if bash "$script" >"$tmp/no-archive.out" 2>&1; then
  echo "Preparation unexpectedly succeeded without the bundled rootfs." >&2
  exit 1
fi
grep -Fq 'bundled Arch Linux image is missing' "$tmp/no-archive.out"
! grep -Fq 'curl ' "$script"
printf 'mock-rootfs-archive\n' | gzip -c > "$ARCHIVE"
(cd "$(dirname "$ARCHIVE")" && sha256sum "$(basename "$ARCHIVE")" > "$(basename "$CHECKSUM")")
bash "$script" > "$tmp/success.out" 2>&1
grep -Fq 'install --name archmobile --architecture aarch64' "$MOCK_STATE/install.log"
[[ ! -e "$ARCHIVE" && ! -e "$CHECKSUM" ]]
[[ -f "$MOCK_STATE/installed" ]]
bash "$script" > "$tmp/reuse.out" 2>&1
grep -Fq 'Existing Arch Linux ARM64 container found; preserving its data.' "$tmp/reuse.out"
rm -f "$MOCK_STATE/installed"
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

workflow="$root/.github/workflows/android-ci.yml"
grep -Fq 'qemu-user-static' "$workflow"
grep -Fq 'xfce4 thunar git python base-devel cmake ninja' "$workflow"
grep -Fq 'firefox libreoffice-fresh' "$workflow"
grep -Fq 'apk_bytes < 1000000000' "$workflow"
grep -Fq 'bundled-package-count' "$workflow"
echo "Full workstation bundle build-contract tests passed."

# The build must work around Landlock being unavailable in the CI chroot,
# while the installed guest only disables the filesystem sandbox on kernels
# that do not expose Landlock. Pacman signature checking is left unchanged.
grep -Fq -- '--disable-sandbox' "$root/.github/workflows/android-ci.yml"
grep -Fq 'DisableSandboxFilesystem' "$script"
grep -Fq '/sys/kernel/security/lsm' "$script"
grep -Fq 'Package signature verification remains enabled' "$script"

grep -Fq 'sudo mount --bind "$rootfs" "$rootfs"' "$workflow"
grep -Fq 'sudo umount "$rootfs" 2>/dev/null || true' "$workflow"

verify_block="$(sed -n '/- name: Verify bundled rootfs build inputs/,/- name: Set up Java 17/p' "$root/.github/workflows/android-ci.yml")"
grep -Fq 'ArchLinuxARM-aarch64-source.tar.gz.sig' <<<"$verify_block"
! grep -Fq 'ArchLinuxARM-aarch64-latest.tar.gz.sig' <<<"$verify_block"

# Workstation payload and APK delivery contract.
grep -Fq 'pacman -Scc --noconfirm --disable-sandbox' "$workflow"
grep -Fq 'for binary in pacman xfce4-session thunar git python gcc cmake ninja' "$workflow"
grep -Fq 'apk_bytes >= 4000000000' "$workflow"
grep -Fq 'split -b 200M' "$workflow"
grep -Fq 'part_count <= 20' "$workflow"

grep -Fq 'sudo chown 0:0 "$rootfs"' "$workflow"
grep -Fq 'sudo chmod 0755 "$rootfs"' "$workflow"
