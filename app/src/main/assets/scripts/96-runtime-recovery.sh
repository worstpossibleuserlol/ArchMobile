#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail
readonly NAME="archmobile"
readonly STATE_DIR="${ARCHMOBILE_STATE_DIR:-$PREFIX/var/lib/archmobile}"
readonly LOG_DIR="${ARCHMOBILE_LOG_DIR:-$PREFIX/var/log/archmobile}"
readonly ROOTFS="${ARCHMOBILE_ROOTFS:-$PREFIX/var/lib/proot-distro/containers/$NAME/rootfs}"
readonly STAGING_ROOT="${ARCHMOBILE_STAGING_ROOT:-$PREFIX/tmp}"
readonly DOWNLOAD_DIR="${ARCHMOBILE_DOWNLOAD_DIR:-$HOME/storage/shared/Download/ArchMobile}"
readonly ROOTFS_ARCHIVE="ArchLinuxARM-aarch64-latest.tar.gz"
readonly ROOTFS_CHECKSUM="$ROOTFS_ARCHIVE.sha256"
readonly ACTION="${ARCHMOBILE_ACTION:-inspect}"
readonly LOG_FILE="$LOG_DIR/recovery.log"
mkdir -p "$STATE_DIR" "$LOG_DIR" "$STAGING_ROOT"
umask 077
log() { printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" | tee -a "$LOG_FILE"; }
fail() { log "ERROR: $*"; exit 1; }
require_host() {
  [[ -n "${PREFIX:-}" ]] || fail "Run this recovery tool from Termux."
  command -v proot-distro >/dev/null 2>&1 || fail "PRoot-Distro is missing. Install it with: pkg install proot-distro"
  command -v flock >/dev/null 2>&1 || fail "flock is missing. Install util-linux in Termux."
  command -v find >/dev/null 2>&1 || fail "find is missing."
}
acquire_maintenance_locks() {
  exec 8>"$STATE_DIR/prepare.lock"
  flock -n 8 || fail "ArchMobile is preparing or installing Linux. Wait for it to finish."
  exec 9>"$STATE_DIR/session.lock"
  flock -n 9 || fail "An ArchMobile session is active. Close Linux before recovery."
  proot-distro ps >/dev/null 2>&1 || fail "PRoot-Distro session tracking is unavailable. Update PRoot-Distro before recovery."
  local active
  active="$(proot-distro ps 2>/dev/null | awk -v name="$NAME" 'NR > 1 && $2 == name && $1 ~ /^[0-9]+$/ { print $1 }' || true)"
  [[ -z "$active" ]] || fail "An Arch Linux session is active (PID: $active). Recovery is blocked."
}
container_registered() { proot-distro list --quiet 2>/dev/null | grep -Fxq "$NAME"; }
check_guest_core() {
  proot-distro login "$NAME" -- /bin/bash -lc 'test -x /bin/bash && test -x /usr/bin/pacman && pacman --version >/dev/null'
}
inspect_runtime() {
  log "ArchMobile recovery inspection"
  log "Host architecture: $(uname -m)"
  log "PRoot-Distro: $(proot-distro --version 2>&1 | head -n1)"
  if container_registered; then
    log "Container registration: present"
    if check_guest_core; then log "Guest core: healthy"; else log "Guest core: FAILED; automatic repair will not replace this rootfs."; fi
    if proot-distro login "$NAME" -- /bin/bash -lc 'test -f /var/lib/archmobile/.initialized'; then
      log "First-boot marker: present"
    else
      log "First-boot marker: missing; use Repair first boot."
    fi
  else
    log "Container registration: missing"
    log "Retry launch to download and install a fresh rootfs. Existing unregistered files are left untouched."
  fi
  local staging
  staging="$(find "$STAGING_ROOT" -maxdepth 1 -mindepth 1 -type d -name 'archmobile-rootfs.*' -print 2>/dev/null | wc -l | tr -d ' ')"
  log "Legacy rootfs staging directories: ${staging:-0}"
  [[ ! -d "$DOWNLOAD_DIR" ]] || {
    [[ ! -L "$DOWNLOAD_DIR" ]] || fail "Refusing to inspect a symlinked rootfs download directory."
    [[ ! -e "$DOWNLOAD_DIR/$ROOTFS_ARCHIVE" ]] || log "Bundled rootfs download archive: present"
    [[ ! -e "$DOWNLOAD_DIR/$ROOTFS_CHECKSUM" ]] || log "Bundled rootfs checksum: present"
  }
  if [[ -d "$ROOTFS" ]]; then log "Rootfs directory: present ($(du -sh "$ROOTFS" 2>/dev/null | awk '{print $1}'))"; else log "Rootfs directory: missing"; fi
}
repair_first_boot() {
  container_registered || fail "No registered ArchMobile container exists. Retry launch to install Arch Linux ARM64."
  check_guest_core || fail "The guest is missing essential files. Automatic repair stopped to avoid deleting or replacing user data. Run diagnostics."
  if proot-distro login "$NAME" -- /bin/bash -lc 'test -f /var/lib/archmobile/.initialized'; then
    log "First boot is already complete. No repair was needed."
    return 0
  fi
  log "Repairing interrupted first-boot initialization without replacing the rootfs."
  proot-distro login "$NAME" -- /bin/bash -lc '
set -Eeuo pipefail
pacman-key --init
pacman-key --populate archlinuxarm
pacman -Syu --noconfirm
install -d -m 0755 /var/lib/archmobile
printf "%s\n" initialized > /var/lib/archmobile/.initialized.tmp
mv -f /var/lib/archmobile/.initialized.tmp /var/lib/archmobile/.initialized
test -x /bin/bash
test -x /usr/bin/pacman
pacman --version >/dev/null
'
  log "First-boot recovery completed. Existing user files were not removed."
}
clean_stale_downloads() {
  local dir file now mtime age
  now="$(date +%s)"
  [[ "$now" =~ ^[0-9]+$ ]] || fail "Could not read system time; refusing to clean staging files."
  shopt -s nullglob
  local dirs=("$STAGING_ROOT"/archmobile-rootfs.*)
  shopt -u nullglob
  for dir in "${dirs[@]}"; do
    [[ -d "$dir" && ! -L "$dir" ]] || continue
    [[ "$(dirname "$dir")" == "$STAGING_ROOT" ]] || continue
    mtime="$(stat -c %Y "$dir" 2>/dev/null || true)"
    [[ "$mtime" =~ ^[0-9]+$ ]] || { log "Skipping staging directory with unreadable timestamp: $dir"; continue; }
    age=$((now - mtime))
    if (( age >= 86400 )); then
      log "Removing abandoned legacy staging directory older than 24 hours: $(basename "$dir")"
      rm -rf -- "$dir"
    else
      log "Keeping recent legacy staging directory: $(basename "$dir")"
    fi
  done
  if [[ -d "$DOWNLOAD_DIR" ]]; then
    [[ ! -L "$DOWNLOAD_DIR" ]] || fail "Refusing to clean a symlinked rootfs download directory."
    for file in "$DOWNLOAD_DIR/$ROOTFS_ARCHIVE" "$DOWNLOAD_DIR/$ROOTFS_CHECKSUM"; do
      [[ -f "$file" && ! -L "$file" ]] || continue
      mtime="$(stat -c %Y "$file" 2>/dev/null || true)"
      [[ "$mtime" =~ ^[0-9]+$ ]] || { log "Skipping rootfs download with unreadable timestamp: $(basename "$file")"; continue; }
      age=$((now - mtime))
      if (( age >= 86400 )); then
        log "Removing abandoned rootfs download older than 24 hours: $(basename "$file")"
        rm -f -- "$file"
      else
        log "Keeping recent rootfs download: $(basename "$file")"
      fi
    done
  fi
  log "Stale download cleanup finished. Installed rootfs and user data were not touched."
}
require_host
acquire_maintenance_locks
case "$ACTION" in
  inspect) inspect_runtime ;;
  repair-first-boot) repair_first_boot ;;
  clean-stale-downloads) clean_stale_downloads ;;
  *) fail "Unknown recovery action: $ACTION" ;;
esac
