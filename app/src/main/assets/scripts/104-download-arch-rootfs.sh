#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail
readonly CONTAINER_NAME="archmobile"
readonly ROOTFS_DIR="$HOME/storage/shared/Download/ArchMobile"
readonly ROOTFS_ARCHIVE="$ROOTFS_DIR/ArchLinuxARM-aarch64-latest.tar.gz"
readonly ROOTFS_SIGNATURE="$ROOTFS_ARCHIVE.sig"
readonly SIGNING_KEY="68B3537F39A313B3E574D06777193F152BDBE6A6"
readonly BASE_URL="https://mirror.ufscar.br/archlinux-arm/os"
readonly STATE_DIR="$PREFIX/var/lib/archmobile"
readonly LOG_DIR="$PREFIX/var/log/archmobile"
readonly LOG_FILE="$LOG_DIR/launch.log"
readonly GPG_HOME="$STATE_DIR/archlinuxarm-gnupg"
mkdir -p "$STATE_DIR" "$LOG_DIR" "$GPG_HOME"
chmod 700 "$GPG_HOME"
umask 077
notify() {
  local stage="$1" message="$2"
  printf '[ArchMobile] %s\n' "$message"
  if [[ -n "${ARCHMOBILE_STATUS_TOKEN:-}" && -x /system/bin/am ]]; then
    /system/bin/am broadcast --user 0 -n com.worstpossibleuserlol.archmobile/.RuntimeStatusReceiver \
      -a com.worstpossibleuserlol.archmobile.RUNTIME_STATUS \
      --es token "$ARCHMOBILE_STATUS_TOKEN" --es stage "$stage" --es message "$message" >/dev/null 2>&1 || true
  fi
}
fail() {
  printf '[ArchMobile] ERROR: %s\n' "$*" | tee -a "$LOG_FILE" >&2
  notify error "$*"
  exit 1
}
[[ -n "${PREFIX:-}" && -d "$PREFIX" ]] || fail "Run this downloader inside Termux."
[[ "$(uname -m)" == aarch64 ]] || fail "ArchMobile requires an ARM64 Android device."
[[ -d "$HOME/storage/shared" && -r "$HOME/storage/shared" ]] || fail "Termux shared-storage access is required. Run termux-setup-storage and allow Android's permission."
mkdir -p "$ROOTFS_DIR"
for cmd in curl gpg gzip sha256sum df flock; do
  command -v "$cmd" >/dev/null 2>&1 || {
    notify dependencies "Installing secure download tools in Termux."
    pkg install -y curl gnupg gzip coreutils util-linux 2>&1 | tee -a "$LOG_FILE"
    break
  }
done
for cmd in curl gpg gzip sha256sum df flock; do command -v "$cmd" >/dev/null 2>&1 || fail "Required Termux command is missing: $cmd."; done
exec 8>"$STATE_DIR/prepare.lock"
flock -n 8 || fail "Another ArchMobile setup task is already running."
free_kb="$(df -Pk "$PREFIX" | awk 'NR == 2 {print $4}')"
[[ "$free_kb" =~ ^[0-9]+$ ]] && (( free_kb >= 6000000 )) \
  || fail "At least 6 GB of free internal storage is required before downloading and importing Arch Linux."
if proot-distro list --quiet 2>/dev/null | grep -Fxq "$CONTAINER_NAME"; then
  notify ready "Your Arch Linux container already exists. No root filesystem download is needed."
  exit 0
fi
tmp_archive="$ROOTFS_ARCHIVE.part"
tmp_signature="$ROOTFS_SIGNATURE.part"
rm -f "$tmp_archive" "$tmp_signature"
notify downloading "Downloading the official Arch Linux ARM64 base filesystem. This is a large download; keep Termux available."
curl --proto '=https' --proto-redir '=https' --fail --location --retry 4 --connect-timeout 25 \
  --output "$tmp_archive" "$BASE_URL/ArchLinuxARM-aarch64-latest.tar.gz" 2>&1 | tee -a "$LOG_FILE" \
  || fail "The Arch Linux ARM64 archive download failed. Check your internet connection and retry."
curl --proto '=https' --proto-redir '=https' --fail --location --retry 4 --connect-timeout 25 \
  --output "$tmp_signature" "$BASE_URL/ArchLinuxARM-aarch64-latest.tar.gz.sig" 2>&1 | tee -a "$LOG_FILE" \
  || fail "The Arch Linux ARM64 signature download failed. The incomplete archive was not installed."
notify verifying "Checking the official Arch Linux ARM signing key and archive signature."
gpg --homedir "$GPG_HOME" --batch --keyserver hkps://keyserver.ubuntu.com --recv-keys "$SIGNING_KEY" \
  2>&1 | tee -a "$LOG_FILE" || fail "Could not retrieve the official Arch Linux ARM signing key."
actual_fingerprint="$(gpg --homedir "$GPG_HOME" --batch --with-colons --fingerprint "$SIGNING_KEY" \
  | awk -F: '$1 == "fpr" {print $10; exit}')"
[[ "$actual_fingerprint" == "$SIGNING_KEY" ]] || fail "The Arch Linux ARM signing-key fingerprint did not match the pinned official key."
gpg --homedir "$GPG_HOME" --batch --verify "$tmp_signature" "$tmp_archive" \
  2>&1 | tee -a "$LOG_FILE" || fail "The downloaded Arch Linux ARM archive failed its official signature check."
gzip -t "$tmp_archive" || fail "The downloaded root filesystem is not a valid gzip archive."
archive_bytes="$(wc -c < "$tmp_archive")"
(( archive_bytes > 100000000 )) || fail "The downloaded Arch Linux ARM archive is unexpectedly small."
mv -f "$tmp_archive" "$ROOTFS_ARCHIVE"
mv -f "$tmp_signature" "$ROOTFS_SIGNATURE"
(cd "$ROOTFS_DIR" && sha256sum "$(basename "$ROOTFS_ARCHIVE")" > "$(basename "$ROOTFS_ARCHIVE").sha256")
chmod 600 "$ROOTFS_ARCHIVE" "$ROOTFS_SIGNATURE" "$ROOTFS_ARCHIVE.sha256"
notify ready "Arch Linux ARM64 downloaded and signature-verified. Starting the local installation."
