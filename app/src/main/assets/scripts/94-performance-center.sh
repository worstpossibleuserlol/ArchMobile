#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail
action="\${ARCHMOBILE_ACTION:-report}"
[[ "$action" == report || "$action" == status ]] || { echo "Unknown performance action: $action" >&2; exit 2; }

echo "=== ArchMobile Performance & Resource Report ==="
echo "Host architecture: $(uname -m)"
cores="$(getconf _NPROCESSORS_ONLN 2>/dev/null || nproc 2>/dev/null || echo unknown)"
echo "CPU cores: $cores"
awk '/MemTotal:|MemAvailable:|SwapTotal:|SwapFree:/ {printf "%s: %.0f MiB\n",$1,$2/1024}' /proc/meminfo 2>/dev/null || true
echo
echo "Storage:"
df -h "$PREFIX"
echo "ArchMobile component sizes:"
rootfs="$PREFIX/var/lib/proot-distro/containers/archmobile/rootfs"
if [[ -d "$rootfs" ]]; then
  du -sh "$rootfs" 2>/dev/null | awk '{print "  Arch Linux rootfs: " $1}' || true
  if [[ -d "$rootfs/var/cache/pacman/pkg" ]]; then
    du -sh "$rootfs/var/cache/pacman/pkg" 2>/dev/null | awk '{print "  Guest package cache: " $1}' || true
  fi
else
  echo "  Arch Linux rootfs: not installed"
fi
backups="$HOME/ArchMobileBackups"
if [[ -d "$backups" && ! -L "$backups" ]]; then
  du -sh "$backups" 2>/dev/null | awk '{print "  Linux backups: " $1}' || true
else
  echo "  Linux backups: none"
fi

echo
echo "CPU frequency (read-only; values may be hidden by the Android kernel):"
frequency_count=0
for frequency_file in /sys/devices/system/cpu/cpu[0-9]*/cpufreq/scaling_cur_freq; do
  [[ -r "$frequency_file" ]] || continue
  frequency_khz="$(cat "$frequency_file" 2>/dev/null || true)"
  [[ "$frequency_khz" =~ ^[0-9]+$ ]] || continue
  cpu_name="$(basename "$(dirname "$(dirname "$(dirname "$frequency_file")")")")"
  frequency_mhz=$((frequency_khz / 1000))
  printf '  %s: %s MHz\n' "$cpu_name" "$frequency_mhz"
  frequency_count=$((frequency_count + 1))
done
(( frequency_count > 0 )) || echo "  CPU frequency nodes are unavailable to Termux."

echo
echo "Thermal sensors (read-only; temperatures are optional kernel data):"
thermal_count=0
for thermal_dir in /sys/class/thermal/thermal_zone[0-9]*; do
  [[ -d "$thermal_dir" ]] || continue
  [[ -r "$thermal_dir/temp" ]] || continue
  thermal_type="$(cat "$thermal_dir/type" 2>/dev/null || echo unknown)"
  thermal_value="$(cat "$thermal_dir/temp" 2>/dev/null || true)"
  [[ "$thermal_value" =~ ^-?[0-9]+$ ]] || continue
  thermal_celsius="$(awk -v value="$thermal_value" 'BEGIN { if (value > 1000 || value < -1000) value=value/1000; printf "%.1f", value }')"
  printf '  %s: %s °C\n' "$thermal_type" "$thermal_celsius"
  thermal_count=$((thermal_count + 1))
done
(( thermal_count > 0 )) || echo "  Thermal-zone readings are unavailable to Termux."

echo
echo "Android GPU property hints (not proof of hardware acceleration):"
for property in ro.hardware.egl ro.hardware.vulkan ro.hardware; do
  value="$(/system/bin/getprop "$property" 2>/dev/null || true)"
  [[ -n "$value" ]] && printf '  %s: %s\n' "$property" "$value"
done

available="$(awk '/MemAvailable:/ {print $2; exit}' /proc/meminfo 2>/dev/null || echo 0)"
cores="$(getconf _NPROCESSORS_ONLN 2>/dev/null || nproc 2>/dev/null || echo 1)"
[[ "$cores" =~ ^[0-9]+$ ]] || cores=1
case "$available" in
  ''|*[!0-9]*) jobs=1 ;;
  *) if (( available >= 6291456 )); then jobs=4; elif (( available >= 3145728 )); then jobs=2; else jobs=1; fi ;;
esac
(( jobs > cores )) && jobs="$cores"
(( jobs < 1 )) && jobs=1
echo
echo "Suggested Box64 build parallel jobs: $jobs"
echo "Estimate uses available RAM and CPU cores; it is not a benchmark. Android may throttle or stop background processes."
echo "Thermal/frequency readings are informational only; ArchMobile does not change Android CPU governors or thermal limits."
