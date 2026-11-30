#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail
readonly CONTAINER_NAME="archmobile"
readonly ROOTFS_DIR="$HOME/storage/shared/Download/ArchMobile"
readonly ROOTFS_ARCHIVE="$ROOTFS_DIR/ArchLinuxARM-aarch64-latest.tar.gz"
readonly ROOTFS_CHECKSUM="$ROOTFS_ARCHIVE.sha256"
readonly STATE_DIR="$PREFIX/var/lib/archmobile"
readonly LOG_DIR="$PREFIX/var/log/archmobile"
readonly LOG_FILE="$LOG_DIR/launch.log"
mkdir -p "$STATE_DIR" "$LOG_DIR"
umask 077
rotate_log() {
  local size
  size="$(wc -c < "$LOG_FILE" 2>/dev/null || printf '0')"
  if [[ "$size" =~ ^[0-9]+$ ]] && (( size > 1048576 )); then
    mv -f "$LOG_FILE.2" "$LOG_FILE.3" 2>/dev/null || true
    mv -f "$LOG_FILE.1" "$LOG_FILE.2" 2>/dev/null || true
    mv -f "$LOG_FILE" "$LOG_FILE.1"
  fi
}
rotate_log
notify() {
  local stage="$1" message="$2"
  printf '[ArchMobile] %s\n' "$message"
  if [[ -n "$ARCHMOBILE_STATUS_TOKEN" && -x /system/bin/am ]]; then
    /system/bin/am broadcast --user 0 -n com.worstpossibleuserlol.archmobile/.RuntimeStatusReceiver \
      -a com.worstpossibleuserlol.archmobile.RUNTIME_STATUS \
      --es token "$ARCHMOBILE_STATUS_TOKEN" --es stage "$stage" --es message "$message" >/dev/null 2>&1 || true
  fi
}
log_event() {
  printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$LOG_FILE"
  printf '[ArchMobile] %s\n' "$*"
}
fail() {
  log_event "$*"
  notify error "$*"
  exit 1
}
if [[ "$(uname -m)" != "aarch64" ]]; then fail "ArchMobile requires an ARM64 Android device."; fi
if [[ -z "$PREFIX" ]] || ! command -v pkg >/dev/null 2>&1; then fail "This script must run from the Termux environment."; fi
missing_packages=""
missing_count=0
for pair in "proot-distro:proot-distro" "gzip:gzip" "grep:grep" "flock:util-linux" "sha256sum:coreutils"; do
  IFS=: read -r command_name package_name <<< "$pair"
  if ! command -v "$command_name" >/dev/null 2>&1; then
    missing_packages="$missing_packages $package_name"
    missing_count=$((missing_count + 1))
  fi
done
if (( missing_count > 0 )); then
  notify dependencies "Installing missing Termux runtime dependencies."
  pkg update -y 2>&1 | tee -a "$LOG_FILE"
  # Intentional word splitting: this variable contains only package names.
  pkg install -y $missing_packages 2>&1 | tee -a "$LOG_FILE"
fi
exec 8>"$STATE_DIR/prepare.lock"
if ! flock -n 8; then notify busy "Another ArchMobile preparation is already running."; exit 23; fi
for command_name in proot-distro gzip grep flock awk df sha256sum; do
  command -v "$command_name" >/dev/null 2>&1 || fail "Required Termux command is missing: $command_name."
done
if ! proot-distro ps >/dev/null 2>&1; then fail "PRoot-Distro session tracking is unavailable. Update it in Termux and retry."; fi
active_pids="$(proot-distro ps 2>/dev/null | awk -v name="$CONTAINER_NAME" \
  'NR > 1 && $2 == name && $1 ~ /^[0-9]+$/ { print $1 }' || true)"
if [[ -n "$active_pids" ]]; then
  log_event "An Arch Linux session is already active: $active_pids"
  notify already-running "An Arch Linux session is already active. Open Termux to return to it; duplicate launches are blocked."
  exit 24
fi
container_present=0
if proot-distro list --quiet | grep -Fxq "$CONTAINER_NAME"; then container_present=1; fi
if [[ "$container_present" -eq 0 ]]; then
  notify checking-storage "Checking the bundled Arch Linux ARM64 archive."
  if [[ ! -d "$HOME/storage/shared" ]]; then fail "Termux shared storage is not configured. Open Termux, run termux-setup-storage, grant access, then retry ArchMobile."; fi
  if [[ ! -r "$ROOTFS_ARCHIVE" || ! -r "$ROOTFS_CHECKSUM" ]]; then
    fail "The bundled Arch Linux image is missing from Downloads/ArchMobile. Reopen ArchMobile and retry the bundled image export."
  fi
  notify verifying "Verifying the bundled Arch Linux ARM64 archive."
  if ! (cd "$ROOTFS_DIR" && sha256sum -c "$(basename "$ROOTFS_CHECKSUM")") 2>&1 | tee -a "$LOG_FILE"; then
    fail "The bundled Arch Linux archive failed SHA-256 verification. Reinstall the ArchMobile APK and retry."
  fi
  if ! gzip -t "$ROOTFS_ARCHIVE"; then fail "The bundled Arch Linux archive is not a valid gzip file."; fi
  free_kb="$(df -Pk "$PREFIX" | awk 'NR == 2 { print $4 }')"
  if [[ ! "$free_kb" =~ ^[0-9]+$ ]] || (( free_kb < 10000000 )); then
    fail "At least 10 GB of free internal storage is required to import and initialize the bundled workstation image safely."
  fi
  notify installing "Importing the complete bundled Arch Linux ARM64 base filesystem into PRoot-Distro."
  proot-distro install --name "$CONTAINER_NAME" --architecture aarch64 "$ROOTFS_ARCHIVE" 2>&1 | tee -a "$LOG_FILE"
else
  log_event "Existing Arch Linux ARM64 container found; preserving its data."
  if ! proot-distro login "$CONTAINER_NAME" -- /bin/bash -lc 'test -x /bin/bash && test -x /usr/bin/pacman'; then
    fail "An ArchMobile container exists but failed its basic integrity check. Existing data was not replaced."
  fi
fi
notify initializing "Initializing Arch Linux ARM package-signing keys."
proot-distro login "$CONTAINER_NAME" -- /bin/bash -lc '
set -Eeuo pipefail
if [[ ! -f /var/lib/archmobile/.initialized ]]; then
  pacman-key --init
  pacman-key --populate archlinuxarm
  install -d -m 0755 /var/lib/archmobile
  printf "%s\n" initialized > /var/lib/archmobile/.initialized.tmp
  mv /var/lib/archmobile/.initialized.tmp /var/lib/archmobile/.initialized
fi
' 2>&1 | tee -a "$LOG_FILE"
notify checking-kernel "Checking whether the Android kernel provides Landlock for pacman downloads."
landlock_status="$(proot-distro login "$CONTAINER_NAME" -- /bin/bash -lc '
if [[ -r /sys/kernel/security/lsm ]] && grep -qw landlock /sys/kernel/security/lsm; then
  printf yes
else
  printf no
fi
' 2>>"$LOG_FILE" || printf no)"
if [[ "$landlock_status" != "yes" ]]; then
  proot-distro login "$CONTAINER_NAME" -- /bin/bash -lc '
set -Eeuo pipefail
if ! grep -Eq "^[[:space:]]*DisableSandboxFilesystem([[:space:]]*(#.*)?)?$" /etc/pacman.conf; then
  sed -i "/^\\[options\\]/a DisableSandboxFilesystem" /etc/pacman.conf
fi
' 2>&1 | tee -a "$LOG_FILE"
  log_event "Landlock is unavailable to the Arch guest; disabled only pacman's download filesystem sandbox. Package signature verification remains enabled."
else
  log_event "The Android kernel exposes Landlock; pacman's download filesystem sandbox remains enabled."
fi

notify validating "Verifying the imported Arch Linux ARM64 userspace."
proot-distro login "$CONTAINER_NAME" -- /bin/bash -lc '
set -Eeuo pipefail
test -x /bin/bash
test -x /usr/bin/pacman
pacman --version >/dev/null
test -f /var/lib/archmobile/.initialized
' 2>&1 | tee -a "$LOG_FILE"
rm -f "$ROOTFS_ARCHIVE" "$ROOTFS_CHECKSUM" 2>/dev/null || true
log_event "Bundled Arch Linux ARM64 filesystem imported and initialized successfully."
notify ready "Arch Linux is installed. Launching your Linux environment."
