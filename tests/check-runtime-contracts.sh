#!/usr/bin/env bash
set -Eeuo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
scripts="$root/app/src/main/assets/scripts"

required_files=(
  "20-first-boot.sh"
  "60-launch-xfce.sh"
  "80-start-archmobile.sh"
  "81-install-x86_64-arch.sh"
  "82-open-x86_64-arch.sh"
  "85-install-linux-tools.sh"
  "86-open-file-manager.sh"
  "90-build-box64.sh"
)
for file in "${required_files[@]}"; do
  [[ -s "$scripts/$file" ]] || { echo "Missing or empty runtime script: $file" >&2; exit 1; }
done

grep -Fq 'ArchLinuxARM-aarch64-latest.tar.gz' "$scripts/80-start-archmobile.sh"
grep -Fq 'gzip -t "$archive"' "$scripts/80-start-archmobile.sh"
grep -Fq 'proot-distro install --name "$CONTAINER_NAME" --architecture aarch64' "$scripts/80-start-archmobile.sh"
grep -Fq '/var/lib/archmobile/.initialized' "$scripts/80-start-archmobile.sh"
grep -Fq 'exec proot-distro login "$CONTAINER_NAME"' "$scripts/80-start-archmobile.sh"

grep -Fq 'com.termux.x11/com.termux.x11.MainActivity' "$scripts/60-launch-xfce.sh"
grep -Fq 'login archmobile --shared-tmp' "$scripts/60-launch-xfce.sh"

grep -Fq 'qemu-user-x86-64' "$scripts/81-install-x86_64-arch.sh"
grep -Fq 'qemu-x86_64' "$scripts/81-install-x86_64-arch.sh"
grep -Fq 'archlinux:base' "$scripts/81-install-x86_64-arch.sh"
grep -Fq -- '--architecture x86_64' "$scripts/81-install-x86_64-arch.sh"

grep -Fq 'ptitSeb/box64.git' "$scripts/90-build-box64.sh"
grep -Fq '691a8304aeee112e3038828939a55b8af534073b' "$scripts/90-build-box64.sh"
grep -Fq -- '-DBAD_SIGNAL=ON' "$scripts/90-build-box64.sh"
grep -Fq 'box64 ./program' "$scripts/90-build-box64.sh"

grep -Fq 'nnn btop fastfetch fzf bat' "$scripts/85-install-linux-tools.sh"
grep -Fq 'exec nnn' "$scripts/86-open-file-manager.sh"

# Runtime-only integration CI must not produce an APK while the Android frontend is deferred.
if grep -Eq 'assemble(Debug|Release)|upload-artifact' "$root/.github/workflows/android-ci.yml"; then
  echo "Runtime-only CI must not build or upload an APK." >&2
  exit 1
fi

echo "ArchMobile runtime integration contracts passed."
