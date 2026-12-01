#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail
readonly CONTAINER_NAME="archmobile"
readonly STATE_DIR="$PREFIX/var/lib/archmobile"
readonly LOG_DIR="$PREFIX/var/log/archmobile"
readonly LOG_FILE="$LOG_DIR/launch.log"
readonly PID_FILE="$STATE_DIR/session.pid"
session_pid=""
session_start=""
x11_pid=""
mkdir -p "$STATE_DIR" "$LOG_DIR"
umask 077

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
log_event() {
  printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$LOG_FILE"
  printf '[ArchMobile] %s\n' "$*"
}
process_starttime() {
  [[ -r "/proc/$1/stat" ]] || return 1
  sed 's/^.*) //' "/proc/$1/stat" | awk '{ print $20 }'
}
is_archmobile_session() {
  proot-distro ps 2>/dev/null | awk -v pid="$1" -v name="$CONTAINER_NAME" \
    'NR > 1 && $1 == pid && $2 == name { found = 1 } END { exit !found }'
}
remove_owned_pidfile() {
  if [[ -n "$session_pid" && -s "$PID_FILE" ]]; then
    read -r saved_pid saved_start < "$PID_FILE" || true
    if [[ "$saved_pid" == "$session_pid" ]]; then rm -f "$PID_FILE"; fi
  fi
}
cleanup() {
  code="$?"
  if [[ -n "$session_pid" && -n "$session_start" ]]; then
    current_start="$(process_starttime "$session_pid" 2>/dev/null || true)"
    if [[ "$current_start" == "$session_start" ]] && is_archmobile_session "$session_pid"; then
      log_event "Stopping the verified PRoot session after launcher interruption."
      proot-distro kill "$session_pid" >> "$LOG_FILE" 2>&1 || true
    fi
    remove_owned_pidfile
  fi
  if [[ -n "$x11_pid" ]]; then kill "$x11_pid" >/dev/null 2>&1 || true; fi
  exit "$code"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

if [[ "$(uname -m)" != "aarch64" ]]; then
  notify error "ArchMobile requires an ARM64 Android device."
  exit 1
fi
for command_name in proot-distro flock awk; do
  command -v "$command_name" >/dev/null 2>&1 || {
    notify error "The Termux command $command_name is missing. Retry runtime preparation."
    exit 1
  }
done
if ! proot-distro list --quiet | grep -Fxq "$CONTAINER_NAME"; then
  notify error "The Arch Linux container is missing. Retry runtime preparation."
  exit 1
fi
if ! proot-distro ps >/dev/null 2>&1; then
  notify error "Update PRoot-Distro with pkg upgrade proot-distro to enable safe session tracking."
  exit 1
fi

exec 9>"$STATE_DIR/session.lock"
if ! flock -n 9; then
  notify busy "ArchMobile is already launching or running a Linux session."
  exit 23
fi
existing_pids="$(proot-distro ps 2>/dev/null | awk -v name="$CONTAINER_NAME" 'NR > 1 && $2 == name && $1 ~ /^[0-9]+$/ { print $1 }' || true)"
if [[ -n "$existing_pids" ]]; then
  notify already-running "An Arch Linux session is already active. Duplicate launches are blocked."
  exit 24
fi
if ! proot-distro login "$CONTAINER_NAME" -- /bin/bash -lc \
  'test -x /bin/bash && test -x /usr/bin/pacman && test -f /var/lib/archmobile/.initialized'; then
  notify error "The Arch Linux filesystem failed its startup integrity check. Run diagnostics."
  exit 1
fi

run_proot_session() {
  "$@" < /dev/tty &
  session_pid="$!"
  session_start="$(process_starttime "$session_pid" 2>/dev/null || true)"
  if [[ -n "$session_start" ]]; then
    temp_pidfile="$(mktemp "$STATE_DIR/session.XXXXXX")"
    printf '%s %s\n' "$session_pid" "$session_start" > "$temp_pidfile"
    chmod 600 "$temp_pidfile"
    mv -f "$temp_pidfile" "$PID_FILE"
  fi
  session_registered=0
  for attempt in {1..15}; do
    if is_archmobile_session "$session_pid"; then
      session_registered=1
      break
    fi
    if ! kill -0 "$session_pid" >/dev/null 2>&1; then break; fi
    sleep 1
  done
  if [[ "$session_registered" -ne 1 ]]; then
    log_event "PRoot-Distro did not register the launched session. Waiting for its command to exit without marking it active."
    notify error "The Arch Linux session did not register with PRoot-Distro. Check diagnostics."
  else
    notify session-active "Arch Linux is running in Termux. Switch to Termux to use your Linux session."
  fi
  result=0
  if wait "$session_pid"; then result=0; else result="$?"; fi
  remove_owned_pidfile
  session_pid=""
  session_start=""
  return "$result"
}

desktop_dpi=120
if [[ -r "$HOME/.config/archmobile/desktop.conf" ]]; then
  configured_dpi="$(awk -F= '$1 == "DPI" { print $2; exit }' "$HOME/.config/archmobile/desktop.conf")"
  case "$configured_dpi" in 96|120|144) desktop_dpi="$configured_dpi" ;; esac
fi
shared_args=()
shared_dir="$HOME/storage/shared/ArchMobile"
if [[ -d "$shared_dir" && -r "$shared_dir" && -w "$shared_dir" ]]; then
  shared_args+=(--bind "$shared_dir:/mnt/shared")
fi


# This wrapper runs inside the same long-lived PRoot login as the terminal or desktop.
# PRoot-Distro uses --kill-on-exit by default, so spawning tmux from a short-lived
# separate login would terminate the detached scheduler as soon as that login exits.
readonly GUEST_SESSION_WRAPPER='
set -Eeuo pipefail
if [[ -f "$HOME/.config/archmobile/project-vault/auto-enabled" ]]; then
  export TMUX_TMPDIR="$HOME/.cache/archmobile/tmux-sockets"
  mkdir -p "$TMUX_TMPDIR"
  chmod 700 "$TMUX_TMPDIR"
  if command -v tmux >/dev/null 2>&1 \
      && [[ -x "$HOME/.local/bin/archmobile-project-vault-scheduler" ]]; then
    if ! tmux -L archmobile-vault has-session -t archmobile-project-vault-scheduler 2>/dev/null; then
      if tmux -L archmobile-vault new-session -d -s archmobile-project-vault-scheduler \
          "$HOME/.local/bin/archmobile-project-vault-scheduler"; then
        echo "[ArchMobile] Project Vault automatic snapshots are active."
      else
        echo "[ArchMobile] Project Vault scheduler could not start; the Linux session will continue." >&2
      fi
    fi
  else
    echo "[ArchMobile] Project Vault is enabled, but tmux or its scheduler is missing." >&2
  fi
fi
exec /bin/bash -lc "$1"
'


desktop_ready=0
if command -v termux-x11 >/dev/null 2>&1 \
  && /system/bin/pm path com.termux.x11 >/dev/null 2>&1 \
  && proot-distro login "$CONTAINER_NAME" -- /bin/bash -lc \
       'command -v xfce4-session >/dev/null 2>&1 && command -v dbus-run-session >/dev/null 2>&1'; then
  desktop_ready=1
fi

if [[ "$desktop_ready" -eq 1 ]]; then
  notify starting-desktop "Starting the optional XFCE desktop."
  termux-x11 :1 -dpi "$desktop_dpi" >> "$LOG_FILE" 2>&1 &
  x11_pid="$!"
  if /system/bin/am start --user 0 -n com.termux.x11/com.termux.x11.MainActivity; then
    socket_path="$PREFIX/tmp/.X11-unix/X1"
    ready=0
    for attempt in {1..30}; do
      if [[ -S "$socket_path" ]]; then ready=1; break; fi
      if ! kill -0 "$x11_pid" >/dev/null 2>&1; then break; fi
      sleep 1
    done
    if [[ "$ready" -eq 1 ]]; then
      notify starting-session "Opening the Arch Linux desktop."
      run_proot_session proot-distro login "$CONTAINER_NAME" --shared-tmp "${shared_args[@]}" -- \
        /bin/bash -lc "$GUEST_SESSION_WRAPPER" archmobile-session \
        'export DISPLAY=:1; exec dbus-run-session -- xfce4-session'
      exit $?
    fi
    log_event "Termux:X11 did not become ready; falling back to the Arch terminal."
    tail -n 30 "$LOG_FILE" || true
  else
    log_event "Could not open Termux:X11; falling back to the Arch terminal."
  fi
  kill "$x11_pid" >/dev/null 2>&1 || true
  x11_pid=""
fi

notify starting-session "Opening the Arch Linux ARM64 terminal."
if proot-distro login "$CONTAINER_NAME" -- /bin/bash -lc 'test -x "$HOME/.local/bin/archmobile-workspace-launch"'; then
  run_proot_session proot-distro login "$CONTAINER_NAME" "${shared_args[@]}" -- \
    /bin/bash -lc "$GUEST_SESSION_WRAPPER" archmobile-session \
    'exec "$HOME/.local/bin/archmobile-workspace-launch"'
else
  run_proot_session proot-distro login "$CONTAINER_NAME" "${shared_args[@]}" -- \
    /bin/bash -lc "$GUEST_SESSION_WRAPPER" archmobile-session 'exec /bin/bash -l'
fi
