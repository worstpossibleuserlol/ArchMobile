#!/usr/bin/env bash
set -Eeuo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="$root/app/src/main/assets/scripts/104-download-arch-rootfs.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/home/storage/shared" "$tmp/prefix" "$tmp/state"
export HOME="$tmp/home" PREFIX="$tmp/prefix" PATH="$tmp/bin:$PATH"
export MOCK_STATE="$tmp/state"
cat > "$tmp/bin/uname" <<'MOCK'
#!/usr/bin/env bash
[[ "${1:-}" == "-m" ]] && { echo aarch64; exit 0; }
exec /usr/bin/uname "$@"
MOCK
cat > "$tmp/bin/df" <<'MOCK'
#!/usr/bin/env bash
echo "Filesystem 1024-blocks Used Available Capacity Mounted on"
echo "mock 10000000 1000 9000000 1% /"
MOCK
cat > "$tmp/bin/proot-distro" <<'MOCK'
#!/usr/bin/env bash
[[ "$1" == list ]] || exit 80
[[ ! -f "$MOCK_STATE/installed" ]] || echo archmobile
MOCK
cat > "$tmp/bin/curl" <<'MOCK'
#!/usr/bin/env bash
out=""
while (($#)); do
  if [[ "$1" == --output ]]; then out="$2"; shift 2; else shift; fi
done
[[ -n "$out" ]] || exit 81
if [[ "$out" == *.sig.part ]]; then printf 'mock-signature' > "$out"; else printf 'mock-rootfs-archive-content-large-enough-for-test' > "$out"; fi
MOCK
cat > "$tmp/bin/gpg" <<'MOCK'
#!/usr/bin/env bash
if [[ "$*" == *"--with-colons --fingerprint"* ]]; then
  echo "fpr:::::::::68B3537F39A313B3E574D06777193F152BDBE6A6:"
  exit 0
fi
[[ "$*" == *"--verify"* ]] && [[ "${MOCK_GPG_FAIL:-0}" == 0 ]] && exit 0
exit 0
MOCK
cat > "$tmp/bin/wc" <<'MOCK'
#!/usr/bin/env bash
[[ "${1:-}" == "-c" ]] && { echo 200000000; exit 0; }
exec /usr/bin/wc "$@"
MOCK
cat > "$tmp/bin/gzip" <<'MOCK'
#!/usr/bin/env bash
[[ "$1" == "-t" ]] && exit 0
exit 0
MOCK
chmod +x "$tmp/bin/"*
# Shared-storage denial must fail with actionable guidance before any network request.
mv "$HOME/storage/shared" "$HOME/storage/shared.disabled"
set +e
bash "$script" > "$tmp/no-storage.out" 2>&1
status=$?
set -e
[[ "$status" -eq 1 ]]
grep -Fq 'termux-setup-storage' "$tmp/no-storage.out"
mv "$HOME/storage/shared.disabled" "$HOME/storage/shared"
# A mocked signed download must be verified and staged under the path consumed by PRoot-Distro.
bash "$script" > "$tmp/success.out" 2>&1
archive="$HOME/storage/shared/Download/ArchMobile/ArchLinuxARM-aarch64-latest.tar.gz"
[[ -s "$archive" && -s "$archive.sig" && -s "$archive.sha256" ]]
grep -Fq 'Downloading the official Arch Linux ARM64' "$tmp/success.out"
grep -Fq 'signature-verified' "$tmp/success.out"
# Existing container must skip downloading.
touch "$MOCK_STATE/installed"
rm -f "$archive" "$archive.sig" "$archive.sha256"
bash "$script" > "$tmp/existing.out" 2>&1
grep -Fq 'already exists' "$tmp/existing.out"
[[ ! -e "$archive" ]]
echo "Arch Linux ARM64 in-app download and signature verification tests passed."

# The Android activity must not depend on a rootfs asset bundled in the APK.
main_activity="$root/app/src/main/java/com/worstpossibleuserlol/archmobile/MainActivity.java"
! grep -Fq 'getAssets().open("rootfs/' "$main_activity"
grep -Fq 'dispatchScript("104-download-arch-rootfs.sh", "rootfs-download", true)' "$main_activity"
