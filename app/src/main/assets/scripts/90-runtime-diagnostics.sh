#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail
readonly CONTAINER_NAME="archmobile"
readonly STATE_DIR="$PREFIX/var/lib/archmobile"
readonly LOG_DIR="$PREFIX/var/log/archmobile"
readonly LOG_FILE="$LOG_DIR/launch.log"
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

# The detailed scan below is deliberately read-only: it inspects state and
# configuration but never installs packages, repairs files, or starts services.
CHECK_COUNT=0
PASS_COUNT=0
WARN_COUNT=0
FAIL_COUNT=0

record_check() {
  local status="$1" label="$2" detail="$3"
  CHECK_COUNT=$((CHECK_COUNT + 1))
  case "$status" in
    PASS) PASS_COUNT=$((PASS_COUNT + 1)) ;;
    WARN) WARN_COUNT=$((WARN_COUNT + 1)) ;;
    FAIL) FAIL_COUNT=$((FAIL_COUNT + 1)) ;;
  esac
  say "$(printf '%02d/50' "$CHECK_COUNT") [$status] $label — $detail"
}

check_test() {
  local label="$1" success="$2" warning="$3"
  shift 3
  if "$@" >/dev/null 2>&1; then
    record_check PASS "$label" "$success"
  else
    record_check WARN "$label" "$warning"
  fi
}

guest_report=""
container_present=0
if command -v proot-distro >/dev/null 2>&1 \
    && proot-distro list --quiet 2>/dev/null | grep -Fxq "$CONTAINER_NAME"; then
  container_present=1
  guest_report="$(proot-distro login "$CONTAINER_NAME" -- /bin/bash -lc '
set +e
probe() {
  local key="$1"
  shift
  if "$@" >/dev/null 2>&1; then printf "%s=1\n" "$key"; else printf "%s=0\n" "$key"; fi
}
probe guest_bash test -x /bin/bash
probe pacman command -v pacman
probe initialized test -f /var/lib/archmobile/.initialized
probe pacman_db pacman -Dk
probe home_writable test -w "$HOME"
probe sync_db test -d /var/lib/pacman/sync
probe tmux command -v tmux
probe workspace_launcher test -x "$HOME/.local/bin/archmobile-workspace-launch"
probe resurrect bash -c "compgen -G \"$HOME/.local/share/archmobile/workspace-plugins/tmux-resurrect-*/resurrect.tmux\" >/dev/null"
probe continuum bash -c "compgen -G \"$HOME/.local/share/archmobile/workspace-plugins/tmux-continuum-*/continuum.tmux\" >/dev/null"
probe restic test -x /usr/local/bin/restic
probe vault_repo test -s "$HOME/ArchMobileProjectVault/repository/config"
probe vault_password test -s "$HOME/.config/archmobile/project-vault/password"
probe vault_sources test -s "$HOME/.config/archmobile/project-vault/sources.list"
probe scheduler test -x "$HOME/.local/bin/archmobile-project-vault-scheduler"
probe xfce command -v xfce4-session
probe dbus command -v dbus-run-session
probe box64 command -v box64
probe qemu command -v qemu-x86_64
printf "password_mode=%s\n" "$(stat -c %a "$HOME/.config/archmobile/project-vault/password" 2>/dev/null || echo missing)"
' 2>/dev/null || true)"
fi
guest_has() {
  grep -Fxq "$1=1" <<< "$guest_report"
}

say "=== 50-point health scan ==="
if [[ "$(uname -m)" == "aarch64" ]]; then
  record_check PASS "ARM64 host architecture" "aarch64 detected."
else
  record_check FAIL "ARM64 host architecture" "Expected aarch64; got $(uname -m)."
fi
check_test "Termux prefix" "PREFIX exists." "PREFIX is missing." test -d "$PREFIX"
check_test "Termux package manager" "pkg is available." "pkg is missing." command -v pkg
check_test "Bash shell" "bash is available." "bash is missing." command -v bash
check_test "curl downloader" "curl is available." "curl is missing." command -v curl
check_test "gzip archive support" "gzip is available." "gzip is missing." command -v gzip
check_test "SHA-256 verifier" "sha256sum is available." "sha256sum is missing." command -v sha256sum
check_test "File-lock utility" "flock is available." "flock is missing." command -v flock
check_test "PRoot executable" "proot is available." "proot is missing." command -v proot
check_test "PRoot-Distro manager" "proot-distro is available." "proot-distro is missing." command -v proot-distro
if command -v proot-distro >/dev/null 2>&1; then
  version="$(proot-distro --version 2>&1 | head -n1 || true)"
  record_check PASS "PRoot-Distro version query" "\${version:-version output unavailable}"
else
  record_check WARN "PRoot-Distro version query" "Install PRoot-Distro in Termux."
fi
check_test "PRoot session registry" "proot-distro ps responded." "Session registry unavailable." proot-distro ps
check_test "Android property bridge" "getprop is executable." "Android getprop unavailable." test -x /system/bin/getprop
sdk_level="$(/system/bin/getprop ro.build.version.sdk 2>/dev/null || true)"
if [[ "$sdk_level" =~ ^[0-9]+$ ]]; then
  record_check PASS "Android SDK level" "API $sdk_level."
else
  record_check WARN "Android SDK level" "Could not read the Android API level."
fi
check_test "Shared storage mapping" "Termux shared storage exists." "Run termux-setup-storage and grant Android access." test -d "$HOME/storage/shared"
check_test "Shared storage write access" "Shared storage is writable." "Shared storage is not writable." test -w "$HOME/storage/shared"
check_test "Downloads directory" "Downloads exists." "Downloads is unavailable." test -d "$HOME/storage/shared/Download"
check_test "Rootfs staging directory" "Downloads/ArchMobile exists." "No staged folder; successful import removes it." test -d "$HOME/storage/shared/Download/ArchMobile"
free_kb="$(df -Pk "$PREFIX" 2>/dev/null | awk 'NR==2 {print $4}' || true)"
if [[ "$free_kb" =~ ^[0-9]+$ ]] && (( free_kb >= 6000000 )); then
  record_check PASS "Internal storage headroom" "$((free_kb / 1024 / 1024)) GiB free."
else
  record_check WARN "Internal storage headroom" "Could not confirm the 6 GB free-space target for a fresh import."
fi
available_kb="$(awk '/MemAvailable:/ {print $2; exit}' /proc/meminfo 2>/dev/null || true)"
if [[ "$available_kb" =~ ^[0-9]+$ ]] && (( available_kb >= 1048576 )); then
  record_check PASS "Available memory" "$((available_kb / 1024)) MiB available."
else
  record_check WARN "Available memory" "Less than 1 GiB or memory details unavailable."
fi
cores="$(getconf _NPROCESSORS_ONLN 2>/dev/null || nproc 2>/dev/null || echo 0)"
if [[ "$cores" =~ ^[0-9]+$ ]] && (( cores > 0 )); then
  record_check PASS "CPU core detection" "$cores online core(s)."
else
  record_check WARN "CPU core detection" "Could not determine online core count."
fi
if (( container_present == 1 )); then
  record_check PASS "Container registration" "PRoot-Distro lists $CONTAINER_NAME."
else
  record_check WARN "Container registration" "ArchMobile container is not registered."
fi
check_test "Rootfs directory" "Container rootfs exists." "Container rootfs is missing." test -d "$PREFIX/var/lib/proot-distro/containers/$CONTAINER_NAME/rootfs"
check_guest() {
  local key="$1" label="$2" success="$3" warning="$4"
  if guest_has "$key"; then record_check PASS "$label" "$success"; else record_check WARN "$label" "$warning"; fi
}
check_guest guest_bash "Guest Bash" "/bin/bash exists." "Guest is not installed or Bash is missing."
check_guest pacman "Guest Pacman" "Pacman is available." "Guest package manager is unavailable."
check_guest initialized "First-boot marker" "Initialization marker exists." "First boot may be incomplete; use Runtime Recovery."
check_guest pacman_db "Pacman database integrity" "pacman -Dk passed." "Database check failed or guest is unavailable."
check_guest home_writable "Guest home write access" "Guest home is writable." "Guest home could not be verified as writable."
check_guest sync_db "Pacman sync databases" "Sync database directory exists." "Refresh package databases before searching."
check_guest tmux "tmux" "Terminal multiplexer is installed." "Optional workspace checkpoints require tmux."
check_guest workspace_launcher "Workspace launcher" "ArchMobile workspace launcher is installed." "Workspace launcher is not installed."
check_guest resurrect "tmux-resurrect plugin" "Pinned restore plugin is present." "Workspace restore plugin is not installed."
check_guest continuum "tmux-continuum plugin" "Pinned auto-save plugin is present." "Workspace auto-save plugin is not installed."
check_guest restic "Restic binary" "Project Vault Restic is executable." "Optional Restic backup engine is not installed."
check_guest vault_repo "Project Vault repository" "Encrypted repository config exists." "Encrypted repository is not initialized."
if guest_has vault_password; then
  password_mode="$(sed -n 's/^password_mode=//p' <<< "$guest_report" | head -n1)"
  if [[ "$password_mode" == "600" ]]; then
    record_check PASS "Vault password permissions" "Mode 600."
  else
    record_check WARN "Vault password permissions" "Mode is \${password_mode:-unknown}; expected 600."
  fi
else
  record_check WARN "Vault password permissions" "No local Vault password file."
fi
check_guest vault_sources "Project Vault sources" "At least one source folder is configured." "No project folder source is configured."
check_guest scheduler "Project Vault scheduler" "Automatic snapshot scheduler is executable." "Optional scheduler is not installed."
latest_backup="$(ls -1t "$HOME"/ArchMobileBackups/archmobile-20*.tar.gz 2>/dev/null | head -n1 || true)"
if [[ -n "$latest_backup" && -s "$latest_backup" ]]; then
  record_check PASS "Runtime backup present" "$(basename "$latest_backup")."
  if gzip -t "$latest_backup" >/dev/null 2>&1; then
    record_check PASS "Latest backup integrity" "gzip validation passed."
  else
    record_check WARN "Latest backup integrity" "Latest backup failed gzip validation."
  fi
else
  record_check WARN "Runtime backup present" "No Runtime Center backup exists yet."
  record_check WARN "Latest backup integrity" "No backup is available to verify."
fi
check_test "Runtime launch log" "Launch log contains entries." "No runtime log entries yet." test -s "$LOG_FILE"
if [[ -s "$STATE_DIR/session.pid" ]]; then
  read -r saved_pid saved_start < "$STATE_DIR/session.pid" || true
  if [[ "$saved_pid" =~ ^[0-9]+$ && "$saved_start" =~ ^[0-9]+$ ]]; then
    record_check PASS "Managed session record" "PID and process start time are numeric."
  else
    record_check WARN "Managed session record" "PID record is malformed."
  fi
else
  record_check PASS "Managed session record" "No managed session is recorded."
fi
check_test "Preparation lock file" "Preparation lock is writable." "Created when setup or maintenance first runs." test -w "$STATE_DIR/prepare.lock"
check_test "Session lock file" "Session lock is writable." "Created when Linux first starts." test -w "$STATE_DIR/session.lock"
check_test "Termux:X11 command" "termux-x11 is available." "Optional X11 server is not installed." command -v termux-x11
if [[ -x /system/bin/pm ]] && /system/bin/pm path com.termux.x11 >/dev/null 2>&1; then
  record_check PASS "Termux:X11 Android app" "Companion app is installed."
else
  record_check WARN "Termux:X11 Android app" "Optional companion app unavailable."
fi
check_test "X11 display socket" "Display :1 socket is present." "X11 display :1 is not active." test -S "$PREFIX/tmp/.X11-unix/X1"
check_guest xfce "XFCE desktop session" "xfce4-session is installed." "Optional XFCE desktop is not installed."
check_guest dbus "D-Bus session helper" "dbus-run-session is installed." "Optional desktop helper is not installed."
if guest_has box64 || guest_has qemu; then
  record_check PASS "x86_64 compatibility tools" "Box64 or QEMU is installed in the guest."
else
  record_check WARN "x86_64 compatibility tools" "Install Box64 or QEMU for optional x86_64 support."
fi

if (( CHECK_COUNT != 50 )); then
  say "ERROR: expected exactly 50 checks, produced $CHECK_COUNT."
  exit 70
fi
say "=== 50-point summary: $PASS_COUNT passed, $WARN_COUNT warnings, $FAIL_COUNT failures ==="

say "=== End diagnostics ==="
