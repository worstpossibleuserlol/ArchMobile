#!/usr/bin/env bash
set -Eeuo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
script="$root/app/src/main/assets/scripts/100-gpu-center.sh"
tmp="$(mktemp -d)"
cleanup() {
  local pid
  if [[ -f "$tmp/prefix/var/lib/archmobile/gpu/server.pid" ]]; then
    read -r pid _ _ < "$tmp/prefix/var/lib/archmobile/gpu/server.pid" || true
    [[ -z "$pid" ]] || kill -TERM "$pid" 2>/dev/null || true
  fi
  rm -rf "$tmp"
}
trap cleanup EXIT

export PREFIX="$tmp/prefix" HOME="$tmp/home"
export ARCHMOBILE_GPU_TEST_MODE=1
export ARCHMOBILE_GPU_STATE_DIR="$PREFIX/var/lib/archmobile/gpu"
export ARCHMOBILE_GPU_LOG_DIR="$PREFIX/var/log/archmobile"
export ARCHMOBILE_VENDOR_ROOT="$tmp/vendor"
export ARCHMOBILE_PM_BIN="$tmp/bin/pm"
export ARCHMOBILE_GETPROP_BIN="$tmp/bin/getprop"
export ARCHMOBILE_PKG_BIN="$tmp/bin/pkg"
export ARCHMOBILE_PROOT_BIN="$tmp/bin/proot-distro"
export GUEST_HOME="$tmp/guest-home" GUEST_BIN="$tmp/guest-bin"
export PKG_LOG="$tmp/pkg.log"
mkdir -p "$PREFIX" "$HOME" "$tmp/bin" "$tmp/vendor/vendor/lib64/hw" "$GUEST_HOME" "$GUEST_BIN"
: > "$PKG_LOG"
printf 'mock Mali vendor library\n' > "$tmp/vendor/vendor/lib64/hw/vulkan.mali.so"

cat > "$tmp/bin/uname" <<'MOCK'
#!/usr/bin/env bash
if [[ "${1:-}" == -m ]]; then echo aarch64; else /usr/bin/uname "$@"; fi
MOCK
cat > "$tmp/bin/pm" <<'MOCK'
#!/usr/bin/env bash
[[ "$1" == path && "$2" == com.termux.x11 ]]
MOCK
cat > "$tmp/bin/getprop" <<'MOCK'
#!/usr/bin/env bash
echo mock-device-property
MOCK
cat > "$tmp/bin/pkg" <<'MOCK'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$PKG_LOG"
if [[ "$*" == *angle-android* ]]; then
  mkdir -p "$PREFIX/opt/angle-android/vulkan"
fi
MOCK
cat > "$tmp/bin/proot-distro" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
case "$1" in
  list) echo archmobile ;;
  login)
    shift
    while [[ "${1:-}" != -- && $# -gt 0 ]]; do shift; done
    [[ "${1:-}" == -- ]] || exit 80
    shift
    HOME="$GUEST_HOME" PATH="$GUEST_BIN:/usr/bin:/bin" "$@"
    ;;
  *) echo "unexpected PRoot-Distro command: $*" >&2; exit 90 ;;
esac
MOCK
cat > "$GUEST_BIN/virgl_test_server_android" <<'MOCK'
#!/usr/bin/env bash
trap 'exit 0' TERM INT
while :; do sleep 1; done
MOCK
cat > "$GUEST_BIN/virgl_test_server" <<'MOCK'
#!/usr/bin/env bash
trap 'exit 0' TERM INT
while :; do sleep 1; done
MOCK
chmod +x "$tmp/bin/"* "$GUEST_BIN/"*
export PATH="$tmp/bin:$GUEST_BIN:/usr/bin:/bin"

ARCHMOBILE_ACTION=report bash "$script" > "$tmp/report.log"
grep -Fq 'Mali Vulkan library:' "$tmp/report.log"
grep -Fq 'Termux:X11: installed' "$tmp/report.log"
grep -Fq 'Bridge server: stopped' "$tmp/report.log"

ARCHMOBILE_ACTION=install-gles bash "$script" > "$tmp/install-gles.log"
grep -Fq 'install virglrenderer-android mesa-demos' "$PKG_LOG"
! grep -Eq -- '(^|[[:space:]])(-y|--yes|--noconfirm)([[:space:]]|$)' "$PKG_LOG"
grep -Fq 'GALLIUM_DRIVER=virpipe' "$GUEST_HOME/.local/bin/archmobile-gpu"
grep -Fq 'MESA_GL_VERSION_OVERRIDE=4.1COMPAT' "$GUEST_HOME/.local/bin/archmobile-gpu"
grep -Fq 'virgl socket is missing' "$GUEST_HOME/.local/bin/archmobile-gpu"

ARCHMOBILE_ACTION=start bash "$script" > "$tmp/start.log"
pid="$(awk '{print $1}' "$ARCHMOBILE_GPU_STATE_DIR/server.pid")"
[[ "$pid" =~ ^[0-9]+$ ]]
kill -0 "$pid"
ARCHMOBILE_ACTION=stop bash "$script" > "$tmp/stop.log"
[[ ! -e "$ARCHMOBILE_GPU_STATE_DIR/server.pid" ]]

# A PID record pointing to an unrelated process must not stop it.
sleep 30 &
foreign_pid="$!"
foreign_start="$(sed 's/^.*) //' "/proc/$foreign_pid/stat" | awk '{print $20}')"
printf '%s %s gles\n' "$foreign_pid" "$foreign_start" > "$ARCHMOBILE_GPU_STATE_DIR/server.pid"
ARCHMOBILE_ACTION=stop bash "$script" > "$tmp/foreign-stop.log"
kill -0 "$foreign_pid"
kill "$foreign_pid"
wait "$foreign_pid" 2>/dev/null || true

# ANGLE/Vulkan mode is opt-in and only writes a new ICD manifest for the
# detected vendor library; it never modifies the vendor library itself.
before="$(sha256sum "$tmp/vendor/vendor/lib64/hw/vulkan.mali.so" | awk '{print $1}')"
ARCHMOBILE_ACTION=install-vulkan bash "$script" > "$tmp/install-vulkan.log"
grep -Fq 'install virglrenderer angle-android vulkan-loader-generic mesa-utils' "$PKG_LOG"
grep -Fq "$tmp/vendor/vendor/lib64/hw/vulkan.mali.so" "$PREFIX/share/vulkan/icd.d/archmobile-mali.json"
after="$(sha256sum "$tmp/vendor/vendor/lib64/hw/vulkan.mali.so" | awk '{print $1}')"
[[ "$before" == "$after" ]]
grep -qx 'vulkan' "$ARCHMOBILE_GPU_STATE_DIR/backend"

if ARCHMOBILE_ACTION=install-vulkan ARCHMOBILE_VENDOR_ROOT="$tmp/no-vendor" bash "$script" > "$tmp/no-driver.log" 2>&1; then
  echo "GPU Center unexpectedly accepted a Vulkan install with no detected vendor driver." >&2
  exit 1
fi
grep -Fq 'No readable Mali Vulkan vendor library' "$tmp/no-driver.log"

echo "ArchMobile GPU Center backend, package review, guest helper and PID ownership tests passed."
