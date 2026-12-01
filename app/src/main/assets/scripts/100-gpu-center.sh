#!/data/data/com.termux/files/usr/bin/bash
# ArchMobile GPU Center: optional Termux/PRoot userspace virgl bridge.
# Uses existing Android vendor drivers. Never changes Android kernel/vendor files.
set -Eeuo pipefail
readonly NAME=archmobile
PREFIX_DIR="$PREFIX"
STATE_DIR="$(printenv ARCHMOBILE_GPU_STATE_DIR || printf '%s' "$PREFIX_DIR/var/lib/archmobile/gpu")"
LOG_DIR="$(printenv ARCHMOBILE_GPU_LOG_DIR || printf '%s' "$PREFIX_DIR/var/log/archmobile")"
LOG_FILE="$LOG_DIR/gpu-bridge.log"
PID_FILE="$STATE_DIR/server.pid"
BACKEND_FILE="$STATE_DIR/backend"
ICD_DIR="$PREFIX_DIR/share/vulkan/icd.d"
ICD_FILE="$ICD_DIR/archmobile-mali.json"
PM_BIN="$(printenv ARCHMOBILE_PM_BIN || printf /system/bin/pm)"
GETPROP_BIN="$(printenv ARCHMOBILE_GETPROP_BIN || printf /system/bin/getprop)"
PKG_BIN="$(printenv ARCHMOBILE_PKG_BIN || printf pkg)"
PROOT_BIN="$(printenv ARCHMOBILE_PROOT_BIN || printf proot-distro)"
VENDOR_ROOT="$(printenv ARCHMOBILE_VENDOR_ROOT || printf /)"
ACTION=report
if printenv ARCHMOBILE_ACTION >/dev/null 2>&1; then ACTION="$(printenv ARCHMOBILE_ACTION)"; fi
umask 077

fail() { printf '[ArchMobile GPU] ERROR: %s\n' "$*" >&2; exit 1; }
note() { printf '[ArchMobile GPU] %s\n' "$*"; }

secure_paths() {
  local prefix_real resolved path
  [[ -d "$PREFIX_DIR" && ! -L "$PREFIX_DIR" ]] || fail "Termux PREFIX is missing or unsafe."
  prefix_real="$(realpath -e -- "$PREFIX_DIR")" || fail "Could not resolve Termux PREFIX."
  for path in "$STATE_DIR" "$LOG_DIR"; do
    resolved="$(realpath -m -- "$path")" || fail "Could not resolve managed path: $path"
    case "$resolved" in "$prefix_real"/*) ;; *) fail "GPU state and logs must remain inside Termux PREFIX." ;; esac
    [[ ! -L "$path" ]] || fail "Refusing a symlinked GPU path: $path"
  done
  mkdir -p "$STATE_DIR" "$LOG_DIR"
  [[ ! -L "$PID_FILE" && ! -L "$BACKEND_FILE" ]] || fail "Refusing symlinked GPU state files."
}

require_host() {
  [[ "$(uname -m)" == aarch64 ]] || fail "The GPU bridge requires an ARM64 host."
  if [[ "$(printenv ARCHMOBILE_GPU_TEST_MODE || printf 0)" != 1 && ! -d /data/data/com.termux ]]; then
    fail "Run GPU Center from Termux on Android, not inside the Arch guest."
  fi
}

require_x11_app() {
  [[ -x "$PM_BIN" ]] && "$PM_BIN" path com.termux.x11 >/dev/null 2>&1 || fail "Termux:X11 Android app was not detected."
}

require_guest() {
  command -v "$PROOT_BIN" >/dev/null 2>&1 || fail "PRoot-Distro is missing in Termux."
  "$PROOT_BIN" list --quiet 2>/dev/null | grep -Fxq "$NAME" || fail "Install the ArchMobile rootfs first."
}

mali_driver_path() {
  local path
  for path in \
    "$VENDOR_ROOT/vendor/lib64/hw/vulkan.mali.so" \
    "$VENDOR_ROOT/vendor/lib/hw/vulkan.mali.so" \
    "$VENDOR_ROOT/system/vendor/lib64/hw/vulkan.mali.so" \
    "$VENDOR_ROOT/system/lib64/hw/vulkan.mali.so"; do
    if [[ -f "$path" && -r "$path" ]]; then printf '%s' "$path"; return 0; fi
  done
  return 1
}

backend() {
  local value=gles
  if [[ -f "$BACKEND_FILE" && ! -L "$BACKEND_FILE" ]]; then
    IFS= read -r value < "$BACKEND_FILE" || value=gles
  fi
  case "$value" in gles|vulkan) printf '%s' "$value" ;; *) printf gles ;; esac
}

set_backend() {
  local value="$1" tmp
  [[ "$value" == gles || "$value" == vulkan ]] || fail "Unknown GPU backend."
  tmp="$(mktemp "$STATE_DIR/.backend.XXXXXX")"
  printf '%s\n' "$value" > "$tmp"
  chmod 600 "$tmp"
  mv -f -- "$tmp" "$BACKEND_FILE"
}

process_starttime() {
  [[ -r "/proc/$1/stat" ]] || return 1
  sed 's/^.*) //' "/proc/$1/stat" | awk '{print $20}'
}

process_cmdline() {
  [[ -r "/proc/$1/cmdline" ]] || return 1
  tr '\0' ' ' < "/proc/$1/cmdline"
}

owned_server() {
  local pid saved_start saved_backend current_start cmdline
  [[ -f "$PID_FILE" && ! -L "$PID_FILE" ]] || return 1
  read -r pid saved_start saved_backend < "$PID_FILE" || return 1
  [[ "$pid" =~ ^[0-9]+$ && "$saved_start" =~ ^[0-9]+$ ]] || return 1
  current_start="$(process_starttime "$pid" 2>/dev/null || true)"
  [[ -n "$current_start" && "$current_start" == "$saved_start" ]] || return 1
  cmdline="$(process_cmdline "$pid" 2>/dev/null || true)"
  case "$saved_backend" in
    gles) [[ "$cmdline" == *virgl_test_server_android* && "$cmdline" == *--angle-gl* ]] ;;
    vulkan) [[ "$cmdline" == *virgl_test_server* && "$cmdline" == *--socket-path* && "$cmdline" == *"$PREFIX_DIR/tmp/.virgl_test"* ]] ;;
    *) return 1 ;;
  esac
}

write_mali_icd() {
  local driver="$1" prefix_real dir_real tmp
  prefix_real="$(realpath -e -- "$PREFIX_DIR")" || fail "Could not resolve Termux PREFIX."
  [[ ! -L "$ICD_DIR" && ! -L "$ICD_FILE" ]] || fail "Refusing a symlinked Vulkan ICD path."
  dir_real="$(realpath -m -- "$ICD_DIR")" || fail "Could not resolve Vulkan ICD directory."
  case "$dir_real" in "$prefix_real"/*) ;; *) fail "Vulkan ICD directory must remain inside Termux PREFIX." ;; esac
  mkdir -p "$ICD_DIR"
  if [[ -e "$ICD_FILE" ]]; then
    [[ -f "$ICD_FILE" && ! -L "$ICD_FILE" ]] || fail "Existing ArchMobile ICD path is not a regular file."
    grep -Fq "\"library_path\": \"$driver\"" "$ICD_FILE" && return 0
    fail "An existing ArchMobile ICD manifest differs; it was left untouched."
  fi
  tmp="$(mktemp "$ICD_DIR/.archmobile-mali.XXXXXX")"
  cat > "$tmp" <<EOF
{
  "file_format_version": "1.0.0",
  "ICD": {
    "library_path": "$driver",
    "api_version": "1.3"
  }
}
EOF
  chmod 644 "$tmp"
  mv -f -- "$tmp" "$ICD_FILE"
  note "Registered the existing Android Mali Vulkan library for the Termux Vulkan loader."
}

report() {
  local driver x11 rootfs state
  driver="$(mali_driver_path || true)"
  if [[ -x "$PM_BIN" ]] && "$PM_BIN" path com.termux.x11 >/dev/null 2>&1; then x11=installed; else x11=not-detected; fi
  if "$PROOT_BIN" list --quiet 2>/dev/null | grep -Fxq "$NAME"; then rootfs=installed; else rootfs=not-installed; fi
  if owned_server; then state="ArchMobile-managed server running"; elif [[ -S "$PREFIX_DIR/tmp/.virgl_test" ]]; then state="socket exists; owner not verified"; else state=stopped; fi
  echo "=== ArchMobile GPU Center ==="
  echo "Host architecture: $(uname -m)"
  if [[ -x "$GETPROP_BIN" ]]; then
    printf 'EGL property: %s\n' "$("$GETPROP_BIN" ro.hardware.egl 2>/dev/null || true)"
    printf 'Vulkan property: %s\n' "$("$GETPROP_BIN" ro.hardware.vulkan 2>/dev/null || true)"
  fi
  printf 'Mali Vulkan library: %s\n' "${driver:-not found in standard paths}"
  printf 'Termux:X11: %s\n' "$x11"
  printf 'ArchMobile rootfs: %s\n' "$rootfs"
  printf 'Selected backend: %s\n' "$(backend)"
  printf 'Bridge server: %s\n' "$state"
  printf 'virgl socket: %s\n' "$([[ -S "$PREFIX_DIR/tmp/.virgl_test" ]] && echo present || echo absent)"
  printf 'GLES server: %s\n' "$(command -v virgl_test_server_android 2>/dev/null || echo missing)"
  printf 'ANGLE/Vulkan server: %s\n' "$(command -v virgl_test_server 2>/dev/null || echo missing)"
  printf 'ANGLE Vulkan libraries: %s\n' "$([[ -d "$PREFIX_DIR/opt/angle-android/vulkan" ]] && echo present || echo missing)"
  echo
  echo "This is hardware detection only, not proof of acceleration."
  echo "Verify the OpenGL renderer inside XFCE. Video decoding is not accelerated by this bridge."
}

configure_guest() {
  require_guest
  "$PROOT_BIN" login "$NAME" --shared-tmp -- /bin/bash -s <<'GUEST'
set -Eeuo pipefail
home_real="$(realpath -e -- "$HOME")" || { echo "Could not resolve Arch home." >&2; exit 1; }
for path in "$HOME/.local" "$HOME/.local/bin"; do
  resolved="$(realpath -m -- "$path")" || { echo "Could not resolve $path." >&2; exit 1; }
  case "$resolved" in "$home_real"/*) ;; *) echo "GPU helper path escapes Arch home." >&2; exit 1 ;; esac
  [[ ! -L "$path" ]] || { echo "Refusing a symlinked GPU helper path." >&2; exit 1; }
done
mkdir -p "$HOME/.local/bin"
target="$HOME/.local/bin/archmobile-gpu"
[[ ! -L "$target" ]] || { echo "Refusing to replace a symlinked GPU helper." >&2; exit 1; }
if [[ -e "$target" ]] && ! grep -Fq '# Managed by ArchMobile GPU Center' "$target"; then
  echo "An unmanaged archmobile-gpu file exists; it was left unchanged." >&2
  exit 1
fi
tmp="$(mktemp "$HOME/.local/bin/.archmobile-gpu.XXXXXX")"
cat > "$tmp" <<'HELPER'
#!/usr/bin/env bash
# Managed by ArchMobile GPU Center.
set -Eeuo pipefail
if [[ $# -eq 0 ]]; then
  echo "Usage: archmobile-gpu <application> [arguments...]" >&2
  exit 2
fi
export DISPLAY="${DISPLAY:-:1}"
if [[ ! -S /tmp/.virgl_test ]]; then
  echo "The virgl socket is missing. Start the ArchMobile GPU server first." >&2
  exit 1
fi
mkdir -p "$HOME/.cache/mesa_shader_cache"
exec env -u LIBGL_ALWAYS_SOFTWARE GALLIUM_DRIVER=virpipe \
  MESA_GL_VERSION_OVERRIDE=4.1COMPAT MESA_GLSL_VERSION_OVERRIDE=410 \
  MESA_DISK_CACHE_SINGLE_FILE=1 \
  MESA_DISK_CACHE_DIR="$HOME/.cache/mesa_shader_cache" \
  MESA_DISK_CACHE_MAX_SIZE=67108864 "$@"
HELPER
chmod 755 "$tmp"
mv -f -- "$tmp" "$target"
echo "Installed $target"
echo "Example: archmobile-gpu glxgears -info"
GUEST
}

install_gles() {
  require_host
  require_guest
  require_x11_app
  note "Installing the upstream virglrenderer Android GLES bridge and mesa-demos."
  note "Termux will show package changes for review; no automatic confirmation is used."
  "$PKG_BIN" install x11-repo
  "$PKG_BIN" update
  "$PKG_BIN" install virglrenderer-android mesa-demos
  command -v virgl_test_server_android >/dev/null 2>&1 || fail "virgl_test_server_android was not installed."
  set_backend gles
  configure_guest
  note "GLES bridge packages installed. Rendering is experimental on Mali-G610 and still needs verification."
}

install_vulkan() {
  local driver
  require_host
  require_guest
  require_x11_app
  driver="$(mali_driver_path)" || fail "No readable Mali Vulkan vendor library found in standard Android paths."
  note "Installing the upstream ANGLE/Vulkan bridge packages."
  note "This only registers the existing vendor Vulkan library; it does not replace Android drivers."
  note "Termux will show package changes for review; no automatic confirmation is used."
  "$PKG_BIN" install x11-repo
  "$PKG_BIN" update
  "$PKG_BIN" install virglrenderer angle-android vulkan-loader-generic mesa-utils
  command -v virgl_test_server >/dev/null 2>&1 || fail "virgl_test_server was not installed."
  [[ -d "$PREFIX_DIR/opt/angle-android/vulkan" ]] || fail "ANGLE Vulkan libraries are missing."
  write_mali_icd "$driver"
  set_backend vulkan
  configure_guest
  note "ANGLE/Vulkan bridge installed. Actual rendering remains unverified on this GPU."
}

start_server() {
  local selected server angle_dir pid start cmdline attempt socket
  require_host
  require_guest
  require_x11_app
  selected="$(backend)"
  if owned_server; then
    note "ArchMobile GPU server is already running (PID $(awk '{print $1}' "$PID_FILE"))."
    return 0
  fi
  [[ ! -e "$PID_FILE" ]] || rm -f -- "$PID_FILE"
  [[ ! -L "$PREFIX_DIR/tmp" ]] || fail "Termux temporary directory is a symlink."
  mkdir -p "$PREFIX_DIR/tmp"
  socket="$PREFIX_DIR/tmp/.virgl_test"
  if [[ -e "$socket" ]]; then
    [[ -S "$socket" ]] || fail "The virgl socket path exists but is not a socket; it was left untouched."
    fail "A virgl socket exists but is not owned by ArchMobile. Stop the other server before continuing."
  fi
  if [[ "$selected" == gles ]]; then
    server="$(command -v virgl_test_server_android 2>/dev/null || true)"
    [[ -n "$server" ]] || fail "Install the GLES bridge first."
    note "Starting the upstream virglrenderer Android GLES server..."
    nohup env TMPDIR="$PREFIX_DIR/tmp" "$server" --angle-gl </dev/null >> "$LOG_FILE" 2>&1 &
  else
    server="$(command -v virgl_test_server 2>/dev/null || true)"
    [[ -n "$server" ]] || fail "Install the ANGLE/Vulkan bridge first."
    angle_dir="$PREFIX_DIR/opt/angle-android/vulkan"
    [[ -d "$angle_dir" && -s "$ICD_FILE" ]] || fail "ANGLE Vulkan libraries or the ArchMobile ICD manifest are missing."
    note "Starting virglrenderer with ANGLE Vulkan..."
    nohup env TMPDIR="$PREFIX_DIR/tmp" LD_LIBRARY_PATH="$angle_dir" \
      "$server" --use-egl-surfaceless --use-gles --socket-path "$socket" \
      </dev/null >> "$LOG_FILE" 2>&1 &
  fi
  pid="$!"
  start="$(process_starttime "$pid" 2>/dev/null || true)"
  if [[ -z "$start" ]] || ! kill -0 "$pid" 2>/dev/null; then fail "GPU server exited during startup; inspect $LOG_FILE."; fi
  printf '%s %s %s\n' "$pid" "$start" "$selected" > "$PID_FILE"
  chmod 600 "$PID_FILE"
  for ((attempt=0; attempt<40; attempt++)); do
    owned_server && break
    sleep 0.2
  done
  if ! owned_server; then
    current="$(process_starttime "$pid" 2>/dev/null || true)"
    [[ "$current" != "$start" ]] || kill -TERM "$pid" 2>/dev/null || true
    rm -f -- "$PID_FILE"
    fail "Could not verify the started GPU process. Its owned PID was stopped when still present; check $LOG_FILE."
  fi
  note "GPU server process is running (PID $pid). A renderer test is still required."
}

stop_server() {
  local pid start selected current attempt
  if ! owned_server; then
    [[ ! -e "$PID_FILE" ]] || rm -f -- "$PID_FILE"
    note "No ArchMobile-owned GPU server was verified; unrelated virgl processes were not touched."
    return 0
  fi
  read -r pid start selected < "$PID_FILE"
  note "Stopping ArchMobile-owned $selected GPU server (PID $pid)..."
  kill -TERM "$pid" 2>/dev/null || fail "Could not send SIGTERM to the owned GPU server."
  for ((attempt=0; attempt<25; attempt++)); do
    current="$(process_starttime "$pid" 2>/dev/null || true)"
    if [[ -z "$current" || "$current" != "$start" ]]; then
      rm -f -- "$PID_FILE"
      note "GPU server stopped."
      return 0
    fi
    sleep 0.2
  done
  fail "GPU server did not exit after SIGTERM. No force-kill was attempted."
}

verify_renderer() {
  require_guest
  [[ -S "$PREFIX_DIR/tmp/.X11-unix/X1" ]] || fail "Termux:X11 display :1 is not running. Start the ArchMobile desktop."
  start_server
  "$PROOT_BIN" login "$NAME" --shared-tmp -- /bin/bash -lc '
set -Eeuo pipefail
command -v "$HOME/.local/bin/archmobile-gpu" >/dev/null 2>&1 || {
  echo "Configure the Linux GPU command first." >&2
  exit 1
}
command -v glxgears >/dev/null 2>&1 || {
  echo "Install mesa-demos from the Arch App Store, then retry." >&2
  exit 1
}
export DISPLAY=:1
exec "$HOME/.local/bin/archmobile-gpu" glxgears -info
'
}

secure_paths
require_host
case "$ACTION" in
  report) report ;;
  install-gles) install_gles ;;
  install-vulkan) install_vulkan ;;
  configure-guest) configure_guest ;;
  start) start_server ;;
  stop) stop_server ;;
  verify) verify_renderer ;;
  *) fail "Unknown GPU Center action." ;;
esac
