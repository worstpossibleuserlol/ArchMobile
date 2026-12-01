#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail
readonly CONTAINER_NAME="archmobile"
readonly STATE_DIR="$PREFIX/var/lib/archmobile"
readonly LOG_DIR="$PREFIX/var/log/archmobile"
readonly LOG_FILE="$LOG_DIR/launch.log"
readonly PID_FILE="$STATE_DIR/session.pid"
mkdir -p "$STATE_DIR" "$LOG_DIR"
rotate_log() {
  local size
  if [[ -f "$LOG_FILE" ]]; then
    size="$(wc -c < "$LOG_FILE")"
  else
    size=0
  fi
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
process_starttime() {
  [[ -r "/proc/$1/stat" ]] || return 1
  sed 's/^.*) //' "/proc/$1/stat" | awk '{ print $20 }'
}
if [[ ! -s "$PID_FILE" ]]; then
  notify stopped "No ArchMobile-managed session is recorded. No process was stopped."
  exit 0
fi
read -r session_pid saved_start < "$PID_FILE" || true
if [[ ! "$session_pid" =~ ^[0-9]+$ || -z "$saved_start" ]]; then
  rm -f "$PID_FILE"
  notify stopped "The session record was invalid and has been cleared. No process was stopped."
  exit 0
fi
current_start="$(process_starttime "$session_pid" 2>/dev/null || true)"
if [[ -z "$current_start" || "$current_start" != "$saved_start" ]]; then
  rm -f "$PID_FILE"
  notify stopped "The recorded session is no longer running. A stale session record was cleared."
  exit 0
fi
if ! proot-distro ps 2>/dev/null | awk -v pid="$session_pid" -v name="$CONTAINER_NAME" \
  'NR > 1 && $1 == pid && $2 == name { found = 1 } END { exit !found }'; then
  rm -f "$PID_FILE"
  notify stopped "The recorded process is not an active ArchMobile PRoot session. Nothing was killed."
  exit 0
fi

notify stopping "Stopping the verified ArchMobile PRoot session and its guest process tree."
if ! proot-distro kill "$session_pid" 2>&1 | tee -a "$LOG_FILE"; then
  notify error "PRoot-Distro could not stop the verified session. Check runtime diagnostics."
  exit 1
fi
for attempt in {1..15}; do
  if ! proot-distro ps 2>/dev/null | awk -v pid="$session_pid" -v name="$CONTAINER_NAME" \
    'NR > 1 && $1 == pid && $2 == name { found = 1 } END { exit !found }'; then
    rm -f "$PID_FILE"
    notify stopped "The ArchMobile Linux session and its tracked guest process tree were stopped."
    exit 0
  fi
  sleep 1
done
notify error "The session still appears in PRoot-Distro after the stop request. Run diagnostics."
exit 1
