#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail
readonly CONTAINER_NAME="archmobile"
readonly STATE_DIR="$PREFIX/var/lib/archmobile"
readonly LOG_DIR="$PREFIX/var/log/archmobile"
readonly LOG_FILE="$LOG_DIR/launch.log"
mkdir -p "$STATE_DIR" "$LOG_DIR"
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

say() {
  printf '%s\n' "$*"
  printf '[%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$LOG_FILE"
}
say "=== ArchMobile runtime diagnostics ==="
say "Host architecture: $(uname -m)"
say "Android SDK level: $(/system/bin/getprop ro.build.version.sdk 2>/dev/null || printf unknown)"
say "Termux PREFIX: $PREFIX"
say "Storage:"
df -h "$PREFIX" 2>&1 | tee -a "$LOG_FILE"

say "Required Termux commands:"
for command_name in proot-distro curl gzip flock; do
  if command -v "$command_name" >/dev/null 2>&1; then
    say "  $command_name: available"
  else
    say "  $command_name: MISSING"
  fi
done
say "PRoot-Distro version:"
if command -v proot-distro >/dev/null 2>&1; then
  proot-distro --version 2>&1 | tee -a "$LOG_FILE" || true
else
  say "  proot-distro is not installed"
fi

say "Container status:"
if command -v proot-distro >/dev/null 2>&1 && proot-distro list --quiet | grep -Fxq "$CONTAINER_NAME"; then
  say "  ArchMobile container: installed"
  if proot-distro login "$CONTAINER_NAME" -- /bin/bash -lc \
    'test -x /bin/bash && test -x /usr/bin/pacman && pacman --version >/dev/null'; then
    say "  Root filesystem integrity: basic checks passed"
  else
    say "  Root filesystem integrity: FAILED"
  fi
else
  say "  ArchMobile container: not installed"
fi

say "Active PRoot sessions:"
if command -v proot-distro >/dev/null 2>&1 && proot-distro ps >/dev/null 2>&1; then
  proot-distro ps 2>&1 | tee -a "$LOG_FILE"
else
  say "  PRoot-Distro session registry unavailable; update proot-distro."
fi
say "Recent ArchMobile launch log:"
if [[ -s "$LOG_FILE" ]]; then tail -n 40 "$LOG_FILE"; else say "  No log entries yet."; fi
say "=== End diagnostics ==="
