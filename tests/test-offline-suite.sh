#!/usr/bin/env bash
set -Eeuo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
workflow="$root/.github/workflows/android-ci.yml"
readme="$root/README.md"
desktop="$root/app/src/main/assets/scripts/40-install-desktop.sh"
desktop_center="$root/app/src/main/assets/scripts/92-desktop-center.sh"
launcher="$root/app/src/main/assets/scripts/80-start-archmobile.sh"

grep -Fq 'runs-on: ubuntu-24.04-arm' "$workflow"
grep -Fq 'pacman-key --populate archlinuxarm' "$workflow"
grep -Fq 'base-devel git cmake ninja python python-pip nodejs npm rust go' "$workflow"
grep -Fq 'firefox gimp inkscape ffmpeg mpv' "$workflow"
grep -Fq 'apk_bytes >= 1000000000' "$workflow"
grep -Fq 'Upload ArchMobile APK part 29' "$workflow"
[[ $(grep -c '^- name: Upload ArchMobile APK part ' "$workflow") -eq 30 ]]
[[ $(grep -c '^- name: Upload ArchMobile APK metadata' "$workflow") -eq 1 ]]
grep -Fq 'size=2G,mode=1777' "$workflow"
grep -Fq "sudo sed -i '/CheckSpace/d'" "$workflow"
grep -Fq 'pacman.conf.original' "$workflow"
grep -Fq 'Firefox, GIMP, Inkscape' "$readme"
grep -Fq 'offline XFCE desktop and Thunar are already installed' "$desktop"
grep -Fq 'The bundled offline XFCE desktop is already installed.' "$desktop_center"
grep -Fq 'command -v xfce4-session' "$launcher"

echo "ArchMobile offline suite package, size, and launch contracts passed."
