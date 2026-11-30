#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail
action="${ARCHMOBILE_ACTION:-report}"
[[ "$action" == report || "$action" == status ]] || { echo "Unknown performance action: $action" >&2; exit 2; }
echo "=== ArchMobile Performance Report ==="
echo "Host architecture: $(uname -m)"
echo "CPU cores: $(getconf _NPROCESSORS_ONLN 2>/dev/null || nproc 2>/dev/null || echo unknown)"
awk '/MemTotal:|MemAvailable:/ {printf "%s: %.0f MiB\n",$1,$2/1024}' /proc/meminfo 2>/dev/null || true
df -h "$PREFIX"
echo "Android GPU property hints (not proof of hardware acceleration):"
for property in ro.hardware.egl ro.hardware.vulkan ro.hardware; do
  value="$(/system/bin/getprop "$property" 2>/dev/null || true)"
  [[ -n "$value" ]] && printf '  %s: %s\n' "$property" "$value"
done
available="$(awk '/MemAvailable:/ {print $2}' /proc/meminfo 2>/dev/null || echo 0)"
cores="$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 1)"
[[ "$cores" =~ ^[0-9]+$ ]] || cores=1
case "$available" in
  ''|*[!0-9]*) jobs=1 ;;
  *) if (( available >= 6291456 )); then jobs=4; elif (( available >= 3145728 )); then jobs=2; else jobs=1; fi ;;
esac
(( jobs > cores )) && jobs="$cores"; (( jobs < 1 )) && jobs=1
echo "Suggested Box64 build parallel jobs: $jobs"
echo "Estimate uses available RAM and CPU cores; it is not a benchmark. Android may throttle or stop background processes."
