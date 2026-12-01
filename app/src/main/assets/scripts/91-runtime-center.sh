#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail
readonly NAME=archmobile STATE="$PREFIX/var/lib/archmobile" LOG="$PREFIX/var/log/archmobile/launch.log" BACKUPS="$HOME/ArchMobileBackups"
action="${ARCHMOBILE_ACTION:-status}"
mkdir -p "$STATE" "$PREFIX/tmp" "$(dirname "$LOG")"; umask 077
say(){ printf '[%s] %s\n' "$(date '+%F %T')" "$*" | tee -a "$LOG"; }
fail(){ say "ERROR: $*"; exit 1; }
present(){ proot-distro list --quiet 2>/dev/null | grep -Fxq "$NAME"; }
sessions(){ proot-distro ps 2>/dev/null | awk -v n="$NAME" 'NR>1 && $2==n && $1~/^[0-9]+$/ {print $1}'; }
lock(){
  exec 8>"$STATE/prepare.lock"; flock -n 8 || fail "Runtime preparation is active."
  exec 9>"$STATE/session.lock"; flock -n 9 || fail "A Linux session is starting or running."
  [[ -z "$(sessions || true)" ]] || fail "A Linux session is active. Close it before maintenance."
}
guest(){ proot-distro login "$NAME" -- /bin/bash -lc "$1"; }
secure_backup_dir(){
  local home_real backup_real
  home_real="$(realpath -e -- "$HOME")" || fail "Could not resolve Termux HOME."
  [[ ! -L "$BACKUPS" ]] || fail "Refusing to use a symlinked ArchMobile backup directory."
  [[ ! -e "$BACKUPS" || -d "$BACKUPS" ]] || fail "ArchMobile backup path exists but is not a directory."
  backup_real="$(realpath -m -- "$BACKUPS")" || fail "Could not resolve the ArchMobile backup directory."
  case "$backup_real" in
    "$home_real"/*) ;;
    *) fail "ArchMobile backups must remain inside Termux HOME." ;;
  esac
}
latest(){
  secure_backup_dir
  local file newest="" newest_time=0 mtime
  shopt -s nullglob
  for file in "$BACKUPS"/archmobile-20*.tar.gz; do
    [[ -f "$file" && ! -L "$file" ]] || continue
    mtime="$(stat -c %Y -- "$file" 2>/dev/null || echo 0)"
    [[ "$mtime" =~ ^[0-9]+$ ]] || continue
    if (( mtime >= newest_time )); then
      newest_time="$mtime"
      newest="$file"
    fi
  done
  shopt -u nullglob
  [[ -n "$newest" ]] || return 1
  printf '%s' "$newest"
}
verify_archive(){
  local archive="$1" list
  [[ -f "$archive" && ! -L "$archive" && -s "$archive" ]] || fail "Backup file is missing, not a regular file, or is a symlink."
  gzip -t "$archive" || fail "Backup gzip integrity check failed."
  list="$(mktemp "$PREFIX/tmp/am-list.XXXXXX")"
  if ! tar -tzf "$archive" > "$list"; then
    rm -f -- "$list"
    fail "Backup archive cannot be read."
  fi
  if ! awk '
    {
      count++
      if ($0 != "archmobile" && $0 != "archmobile/" && $0 !~ /^archmobile\//) bad=1
      parts_count=split($0, parts, "/")
      for (i=1; i<=parts_count; i++) if (parts[i] == "..") bad=1
      if (substr($0, 1, 1) == "/") bad=1
    }
    END { exit (count == 0 || bad) }
  ' "$list"; then
    rm -f -- "$list"
    fail "Backup archive contains paths outside the ArchMobile backup root."
  fi
  grep -Eq '^archmobile/(manifest\.json|rootfs/)' "$list" || {
    rm -f -- "$list"
    fail "Not a PRoot-Distro ArchMobile backup."
  }
  rm -f -- "$list"
}
status(){
  echo "=== ArchMobile Runtime Center ==="
  echo "Host: $(uname -m)"; echo "Android API: $(/system/bin/getprop ro.build.version.sdk 2>/dev/null || echo unknown)"
  proot-distro --version 2>&1 | head -n1 || true
  df -h "$PREFIX"; awk '/MemTotal:|MemAvailable:/ {printf "%s: %.0f MiB\n",$1,$2/1024}' /proc/meminfo 2>/dev/null || true
  if present; then
    guest '. /etc/os-release; grep "^PRETTY_NAME=" /etc/os-release || true; pacman --version | head -n1; test -f /var/lib/archmobile/.initialized'
    echo "Arch Linux ARM64: installed"; echo "Active session PIDs: $(sessions || true)"
    [[ ! -d "$PREFIX/var/lib/proot-distro/containers/archmobile/rootfs" ]] || du -sh "$PREFIX/var/lib/proot-distro/containers/archmobile/rootfs" 2>/dev/null || true
  else echo "Arch Linux ARM64: not installed"; fi
  command -v qemu-x86_64 >/dev/null 2>&1 && echo "QEMU x86_64: installed" || echo "QEMU x86_64: not installed"
  if present && guest 'command -v box64' >/dev/null 2>&1; then echo "Box64: installed"; else echo "Box64: not detected"; fi
  echo "Latest backup: $(latest || echo none)"
}
integrity(){
  present || fail "ArchMobile rootfs is not installed."; lock
  guest 'set -Eeuo pipefail; test -x /bin/bash; test -x /usr/bin/pacman; test -f /var/lib/archmobile/.initialized; pacman --version >/dev/null; pacman -Dk'
  say "Rootfs and Pacman local database checks passed."
}
update_arch(){
  present || fail "ArchMobile rootfs is not installed."; lock
  guest 'set -Eeuo pipefail; pacman -Syu --noconfirm; pacman -Dk'
  say "Arch Linux package update completed."
}
repair(){
  present || fail "ArchMobile rootfs is not installed."; lock
  say "Refreshing package databases, upgrading packages, and checking Pacman metadata..."
  guest 'set -Eeuo pipefail; pacman -Syyu --noconfirm; pacman -Dk; test -x /bin/bash; test -x /usr/bin/pacman'
  say "Repair pass completed. Review Pacman warnings above."
}
backup(){
  present || fail "ArchMobile rootfs is not installed."; lock; secure_backup_dir; mkdir -p "$BACKUPS"
  rootfs="$PREFIX/var/lib/proot-distro/containers/$NAME/rootfs"
  [[ -d "$rootfs" ]] || fail "PRoot-Distro rootfs directory is missing; run Runtime integrity checks."
  size_kb="$(du -sk "$rootfs" | awk '{print $1}')"
  free_kb="$(df -Pk "$HOME" | awk 'NR==2{print $4}')"
  [[ "$size_kb" =~ ^[0-9]+$ && "$free_kb" =~ ^[0-9]+$ ]] || fail "Could not estimate backup storage requirements."
  required_kb=$((size_kb + 262144))
  (( free_kb >= required_kb )) || fail "Not enough free storage for a full backup: need at least the rootfs size plus 256 MiB of headroom."
  stamp="$(date -u +%Y%m%dT%H%M%SZ)-$BASHPID"
  dest="$BACKUPS/archmobile-$stamp.tar.gz"
  temp="$BACKUPS/.archmobile-$stamp.partial.tar.gz"
  say "Creating full rootfs backup in a temporary file..."
  if ! proot-distro backup "$NAME" --output "$temp"; then
    rm -f -- "$temp"
    fail "PRoot-Distro backup failed. The incomplete temporary archive was removed."
  fi
  if ! (verify_archive "$temp"); then
    rm -f -- "$temp"
    fail "Backup verification failed. The incomplete temporary archive was removed."
  fi
  if ! mv -f -- "$temp" "$dest"; then
    rm -f -- "$temp"
    fail "Could not publish the verified backup archive."
  fi
  say "Backup verified and published: $dest"
}
restore(){
  lock; archive="$(latest)"; [[ -n "$archive" ]] || fail "No backup found in $BACKUPS."
  verify_archive "$archive"; mkdir -p "$BACKUPS"
  if present; then
    stamp="$(date -u +%Y%m%dT%H%M%SZ)-$BASHPID"
    safety="$BACKUPS/archmobile-before-restore-$stamp.tar.gz"
    say "Creating a safety backup before replacing the rootfs..."
    proot-distro backup "$NAME" --output "$safety"; verify_archive "$safety"
    say "Safety backup: $safety"
  fi
  say "Restoring $archive. This replaces the matching container rootfs..."
  proot-distro restore "$archive"
  guest 'set -Eeuo pipefail; test -x /bin/bash; test -x /usr/bin/pacman; test -f /var/lib/archmobile/.initialized; pacman --version >/dev/null'
  say "Restore and essential rootfs validation completed."
}
list_backups(){
  secure_backup_dir
  echo "=== ArchMobile Linux backups ==="
  local file mtime size count=0
  shopt -s nullglob
  local files=("$BACKUPS"/archmobile-20*.tar.gz "$BACKUPS"/archmobile-before-restore-*.tar.gz)
  shopt -u nullglob
  for file in "${files[@]}"; do
    [[ -f "$file" && ! -L "$file" ]] || continue
    mtime="$(stat -c %Y -- "$file" 2>/dev/null || echo 0)"
    size="$(du -h -- "$file" 2>/dev/null | awk 'NR==1 {print $1}')"
    [[ "$mtime" =~ ^[0-9]+$ ]] || continue
    printf '%s\t%s\t%s\n' "$mtime" "${size:-unknown}" "$file"
    count=$((count + 1))
  done | sort -rn | while IFS=  lock
  archive="$(latest)"; [[ -n "$archive" ]] || fail "No backup is available."
  verify_archive "$archive"
  [[ -d "$HOME/storage/shared" ]] || fail "Run termux-setup-storage in Termux and grant Android storage permission first."
  [[ ! -L "$HOME/storage/shared/Download" ]] || fail "Refusing to export through a symlinked Downloads directory."
  dest="$HOME/storage/shared/Download/ArchMobileBackups"
  [[ ! -L "$dest" ]] || fail "Refusing to export through a symlinked backup export directory."
  mkdir -p "$dest"
  target="$dest/$(basename "$archive")"
  [[ ! -L "$target" ]] || fail "Refusing to overwrite a symlinked exported backup."
  cp -p "$archive" "$target"
  verify_archive "$target"
  say "Exported and verified backup: $target"
}
cleanup(){
  present || fail "ArchMobile rootfs is not installed."; lock
  say "Cleaning cached packages while preserving installed apps and user files..."
  guest 'pacman -Sc --noconfirm'
  if proot-distro clear-cache --help 2>&1 | grep -q -- '--orphan'; then proot-distro clear-cache --orphan
  else say "PRoot-Distro lacks orphan-only cleanup; host image cache left untouched."; fi
  find "$PREFIX/tmp" -maxdepth 1 -type d -name 'archmobile-rootfs.*' -mmin +2880 -exec rm -rf -- {} + 2>/dev/null || true
  say "Safe cache cleanup completed."
}
upgrade_host(){ lock; pkg update -y; pkg install -y proot proot-distro; say "Termux PRoot host packages updated."; }
command -v proot-distro >/dev/null 2>&1 || fail "PRoot-Distro is missing."
command -v flock >/dev/null 2>&1 || fail "Install util-linux in Termux."
case "$action" in
 status) status ;; integrity) integrity ;; update) update_arch ;; repair) repair ;;
 backup) backup ;; restore) restore ;; export) export_backup ;; cleanup) cleanup ;;
 upgrade-host) upgrade_host ;; *) fail "Unknown Runtime Center action: $action" ;;
esac
\t' read -r mtime size file; do
    [[ -n "$file" ]] || continue
    printf '%s  %s  %s\n' "$(date -d "@$mtime" '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo unknown-time)" "$size" "$(basename "$file")"
  done
  echo "Backup files found: $count"
  [[ "$count" -gt 0 ]] || echo "Create a full Linux backup from Backup & storage."
}

verify_latest_backup(){
  local archive
  archive="$(latest)" || fail "No verified backup candidate was found in $BACKUPS."
  verify_archive "$archive"
  say "Latest backup archive passed gzip and member-path validation: $(basename "$archive")"
}

export_backup(){
  lock
  archive="$(latest)"; [[ -n "$archive" ]] || fail "No backup is available."
  verify_archive "$archive"
  [[ -d "$HOME/storage/shared" ]] || fail "Run termux-setup-storage in Termux and grant Android storage permission first."
  [[ ! -L "$HOME/storage/shared/Download" ]] || fail "Refusing to export through a symlinked Downloads directory."
  dest="$HOME/storage/shared/Download/ArchMobileBackups"
  [[ ! -L "$dest" ]] || fail "Refusing to export through a symlinked backup export directory."
  mkdir -p "$dest"
  target="$dest/$(basename "$archive")"
  [[ ! -L "$target" ]] || fail "Refusing to overwrite a symlinked exported backup."
  cp -p "$archive" "$target"
  verify_archive "$target"
  say "Exported and verified backup: $target"
}
cleanup(){
  present || fail "ArchMobile rootfs is not installed."; lock
  say "Cleaning cached packages while preserving installed apps and user files..."
  guest 'pacman -Sc --noconfirm'
  if proot-distro clear-cache --help 2>&1 | grep -q -- '--orphan'; then proot-distro clear-cache --orphan
  else say "PRoot-Distro lacks orphan-only cleanup; host image cache left untouched."; fi
  find "$PREFIX/tmp" -maxdepth 1 -type d -name 'archmobile-rootfs.*' -mmin +2880 -exec rm -rf -- {} + 2>/dev/null || true
  say "Safe cache cleanup completed."
}
upgrade_host(){ lock; pkg update -y; pkg install -y proot proot-distro; say "Termux PRoot host packages updated."; }
command -v proot-distro >/dev/null 2>&1 || fail "PRoot-Distro is missing."
command -v flock >/dev/null 2>&1 || fail "Install util-linux in Termux."
case "$action" in
 status) status ;; integrity) integrity ;; update) update_arch ;; repair) repair ;;
 backup) backup ;; restore) restore ;; export) export_backup ;; cleanup) cleanup ;;
 upgrade-host) upgrade_host ;; *) fail "Unknown Runtime Center action: $action" ;;
esac
