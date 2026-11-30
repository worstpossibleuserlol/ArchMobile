#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail
readonly CONTAINER_NAME="archmobile"
readonly ROOTFS_URL="https://os.archlinuxarm.org/os/ArchLinuxARM-aarch64-latest.tar.gz"
readonly STATE_DIR="$PREFIX/var/lib/archmobile"
readonly LOG_DIR="$PREFIX/var/log/archmobile"
readonly LOG_FILE="$LOG_DIR/launch.log"
work_dir=""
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
finish() {
  code="$?"
  if [[ -n "$work_dir" && -d "$work_dir" ]]; then rm -rf "$work_dir"; fi
  if (( code != 0 && code != 23 && code != 24 )); then
    log_event "Preparation failed with exit code $code."
    notify error "Runtime preparation failed (exit code $code). Run ArchMobile diagnostics."
  fi
}
trap finish EXIT

if [[ "$(uname -m)" != "aarch64" ]]; then
  log_event "Unsupported host architecture: $(uname -m)"
  exit 1
fi
if [[ -z "$PREFIX" ]] || ! command -v pkg >/dev/null 2>&1; then
  log_event "This script must run from the Termux environment."
  exit 1
fi

missing_packages=""
missing_count=0
for pair in "proot-distro:proot-distro" "curl:curl" "gzip:gzip" "grep:grep" "flock:util-linux"; do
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
if ! flock -n 8; then
  notify busy "Another ArchMobile preparation is already running."
  exit 23
fi
for command_name in proot-distro curl gzip grep flock awk df mktemp; do
  command -v "$command_name" >/dev/null 2>&1 || {
    log_event "Required command is missing: $command_name"
    exit 1
  }
done
if ! proot-distro ps >/dev/null 2>&1; then
  log_event "PRoot-Distro session registry is missing. Run: pkg upgrade proot-distro"
  exit 1
fi

active_pids="$(proot-distro ps 2>/dev/null | awk -v name="$CONTAINER_NAME" 'NR > 1 && $2 == name && $1 ~ /^[0-9]+$/ { print $1 }' || true)"
if [[ -n "$active_pids" ]]; then
  log_event "An Arch Linux session is already active: $active_pids"
  notify already-running "An Arch Linux session is already active. Open Termux to return to it; duplicate launches are blocked."
  exit 24
fi

free_kb="$(df -Pk "$PREFIX" | awk 'NR == 2 { print $4 }')"
if [[ "$free_kb" =~ ^[0-9]+$ ]] && (( free_kb < 1200000 )); then
  log_event "Warning: only $free_kb KB is free; rootfs installation may need more storage."
fi

if ! proot-distro list --quiet | grep -Fxq "$CONTAINER_NAME"; then
  notify downloading "Downloading the official Arch Linux ARM64 filesystem."
  work_root="$PREFIX/tmp"
  mkdir -p "$work_root"
  work_dir="$(mktemp -d "$work_root/archmobile-rootfs.XXXXXX")"
  archive="$work_dir/ArchLinuxARM-aarch64-latest.tar.gz"
  curl --proto '=https' --proto-redir '=https' --fail --location --retry 3 --connect-timeout 20 \
    --output "$archive" "$ROOTFS_URL" 2>&1 | tee -a "$LOG_FILE"
  notify verifying "Checking the root filesystem archive."
  gzip -t "$archive"
  notify installing "Importing Arch Linux ARM64 into PRoot-Distro."
  proot-distro install --name "$CONTAINER_NAME" --architecture aarch64 "$archive" 2>&1 | tee -a "$LOG_FILE"
  rm -rf "$work_dir"
  work_dir=""
else
  log_event "Existing Arch Linux ARM64 container found; preserving its files."
fi

notify initializing "Checking first-boot initialization and Arch Linux package signing."
proot-distro login "$CONTAINER_NAME" -- /bin/bash -lc '
set -Eeuo pipefail
if [[ ! -f /var/lib/archmobile/.initialized ]]; then
  pacman-key --init
  pacman-key --populate archlinuxarm
  pacman -Syu --noconfirm
  install -d -m 0755 /var/lib/archmobile
  printf "%s\n" initialized > /var/lib/archmobile/.initialized.tmp
  mv /var/lib/archmobile/.initialized.tmp /var/lib/archmobile/.initialized
fi
' 2>&1 | tee -a "$LOG_FILE"

notify validating "Verifying Arch Linux root filesystem and package manager."
proot-distro login "$CONTAINER_NAME" -- /bin/bash -lc '
set -Eeuo pipefail
test -x /bin/bash
test -x /usr/bin/pacman
pacman --version >/dev/null
test -f /var/lib/archmobile/.initialized
' 2>&1 | tee -a "$LOG_FILE"

log_event "Runtime preparation completed successfully."
notify ready "Runtime checks passed. Launching Arch Linux."
