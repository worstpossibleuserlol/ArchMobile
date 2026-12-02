#!/usr/bin/env bash
set -Eeuo pipefail
root="$(cd "$(dirname "\${BASH_SOURCE[0]}")/.." && pwd)"
script="$root/app/src/main/assets/scripts/79-prepare-archmobile.sh"
activity="$root/app/src/main/java/com/worstpossibleuserlol/archmobile/MainActivity.java"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/home/storage/shared/Download/ArchMobile" "$tmp/termux" "$tmp/state"
export HOME="$tmp/home" PREFIX="$tmp/termux" MOCK_STATE="$tmp/state"
export ARCHMOBILE_STATUS_TOKEN=mock-token
export PATH="$tmp/bin:$PATH"
cat > "$tmp/bin/uname" <<'MOCK'
#!/usr/bin/env bash
[[ "\${1:-}" == "-m" ]] && { echo aarch64; exit 0; }
exec /usr/bin/uname "$@"
MOCK
cat > "$tmp/bin/pkg" <<'MOCK'
#!/usr/bin/env bash
echo "unexpected pkg call: $*" >&2
exit 90
MOCK
cat > "$tmp/bin/gpg" <<'MOCK'
#!/usr/bin/env bash
case "$*" in
  *--recv-keys*) exit 0 ;;
  *--with-colons*--fingerprint*)
    echo 'pub:-:3072:1:77193F152BDBE6A6:0:0:::::scESC::::::23:'
    echo 'fpr:::::::::68B3537F39A313B3E574D06777193F152BDBE6A6:'
    exit 0
    ;;
  *--verify*)
    [[ "\${MOCK_BAD_SIGNATURE:-0}" != 1 ]] || exit 1
    [[ -s "$2" && -s "$3" ]] || exit 2
    exit 0
    ;;
  *) echo "unexpected gpg arguments: $*" >&2; exit 91 ;;
esac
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
SIGNATURE="$ARCHIVE.sig"
mv "$HOME/storage/shared" "$HOME/storage/shared.off"
if bash "$script" >"$tmp/no-storage.out" 2>&1; then
  echo "Preparation unexpectedly succeeded without Termux shared storage." >&2
  exit 1
fi
grep -Fq 'termux-setup-storage' "$tmp/no-storage.out"
mv "$HOME/storage/shared.off" "$HOME/storage/shared"
if bash "$script" >"$tmp/no-archive.out" 2>&1; then
  echo "Preparation unexpectedly succeeded without a downloaded rootfs." >&2
  exit 1
fi
grep -Fq 'downloaded Arch Linux image is missing' "$tmp/no-archive.out"
! grep -Fq 'curl ' "$script"
printf 'mock-rootfs-archive\n' | gzip -c > "$ARCHIVE"
printf 'mock detached signature\n' > "$SIGNATURE"
(cd "$(dirname "$ARCHIVE")" && sha256sum "$(basename "$ARCHIVE")" > "$(basename "$CHECKSUM")")
bash "$script" > "$tmp/success.out" 2>&1
grep -Fq 'install --name archmobile --architecture aarch64' "$MOCK_STATE/install.log"
grep -Fq 'signature' "$tmp/success.out"
[[ ! -e "$ARCHIVE" && ! -e "$CHECKSUM" && ! -e "$SIGNATURE" ]]
[[ -f "$MOCK_STATE/installed" ]]
bash "$script" > "$tmp/reuse.out" 2>&1
grep -Fq 'Existing Arch Linux ARM64 container found; preserving its data.' "$tmp/reuse.out"
rm -f "$MOCK_STATE/installed"
printf 'valid gzip content\n' | gzip -c > "$ARCHIVE"
printf 'mock detached signature\n' > "$SIGNATURE"
printf '%064d  %s\n' 0 "$(basename "$ARCHIVE")" > "$CHECKSUM"
if bash "$script" > "$tmp/bad-checksum.out" 2>&1; then
  echo "Preparation unexpectedly accepted a rootfs checksum mismatch." >&2
  exit 1
fi
grep -Fq 'failed SHA-256 verification' "$tmp/bad-checksum.out"
[[ -s "$ARCHIVE" ]]
printf 'valid gzip content\n' | gzip -c > "$ARCHIVE"
(cd "$(dirname "$ARCHIVE")" && sha256sum "$(basename "$ARCHIVE")" > "$(basename "$CHECKSUM")")
export MOCK_BAD_SIGNATURE=1
if bash "$script" > "$tmp/bad-signature.out" 2>&1; then
  echo "Preparation unexpectedly accepted an invalid rootfs signature." >&2
  exit 1
fi
grep -Fq 'signature is invalid' "$tmp/bad-signature.out"
[[ -s "$ARCHIVE" ]]
unset MOCK_BAD_SIGNATURE

grep -Fq 'ROOTFS_URL' "$activity"
grep -Fq 'ROOTFS_SIGNATURE_URL' "$activity"
grep -Fq 'downloadHttpsFile(ROOTFS_URL' "$activity"
grep -Fq 'ROOTFS_SIGNING_KEY' "$activity"
grep -Fq 'downloadArchLinux' "$activity"
! grep -Eq 'ROOTFS_ASSET|prepareBundledRootfs|readRootfsAsset' "$activity"
grep -Fq 'gpg --batch --verify "$ROOTFS_SIGNATURE" "$ROOTFS_ARCHIVE"' "$script"

echo "Downloaded Arch Linux rootfs integrity and signature tests passed."
