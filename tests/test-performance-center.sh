#!/usr/bin/env bash
set -Eeuo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="$root/app/src/main/assets/scripts/94-performance-center.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export PREFIX="$tmp/prefix" HOME="$tmp/home"
rootfs="$PREFIX/var/lib/proot-distro/containers/archmobile/rootfs"
mkdir -p "$PREFIX" "$rootfs/var/cache/pacman/pkg" "$HOME/ArchMobileBackups"
printf 'rootfs-fixture\n' > "$rootfs/marker"
printf 'package-fixture\n' > "$rootfs/var/cache/pacman/pkg/example.pkg.tar.zst"
printf 'backup-fixture\n' > "$HOME/ArchMobileBackups/backup.tar.gz"

bash "$script" > "$tmp/report.log"
grep -q 'ArchMobile Performance & Resource Report' "$tmp/report.log"
grep -q 'CPU cores:' "$tmp/report.log"
grep -q 'MemAvailable:' "$tmp/report.log"
grep -q 'Storage:' "$tmp/report.log"
grep -q 'Arch Linux rootfs:' "$tmp/report.log"
grep -q 'Guest package cache:' "$tmp/report.log"
grep -q 'Linux backups:' "$tmp/report.log"
grep -q 'CPU frequency (read-only' "$tmp/report.log"
grep -q 'Thermal sensors (read-only' "$tmp/report.log"
grep -q 'not proof of hardware acceleration' "$tmp/report.log"
grep -q 'Suggested Box64 build parallel jobs:' "$tmp/report.log"
[[ "$(cat "$rootfs/marker")" == "rootfs-fixture" ]]
[[ "$(cat "$rootfs/var/cache/pacman/pkg/example.pkg.tar.zst")" == "package-fixture" ]]
[[ "$(cat "$HOME/ArchMobileBackups/backup.tar.gz")" == "backup-fixture" ]]

if ARCHMOBILE_ACTION=invalid bash "$script" > "$tmp/invalid.log" 2>&1; then
  echo "Performance Center unexpectedly accepted an unknown action" >&2
  exit 1
fi
grep -q 'Unknown performance action' "$tmp/invalid.log"
echo "ArchMobile Performance Center report tests passed."
