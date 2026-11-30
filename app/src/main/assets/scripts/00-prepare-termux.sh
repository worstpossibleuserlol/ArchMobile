#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail

case "$(uname -m)" in
  aarch64|arm64) ;;
  *) echo "ArchMobile's first runtime targets ARM64. This device reports: $(uname -m)" >&2; exit 1 ;;
esac

pkg update -y
pkg install -y proot-distro curl gzip

echo
echo "Termux runtime prepared. Next: Install Arch Linux ARM64 from ArchMobile."
