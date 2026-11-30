#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail
action="${ARCHMOBILE_ACTION:-status}"
[[ "$action" == status || "$action" == report ]] || { echo "Unknown compatibility action: $action" >&2; exit 2; }
echo "=== ArchMobile Compatibility Center ==="
echo "Host architecture: $(uname -m)"
command -v qemu-x86_64 >/dev/null 2>&1 && echo "QEMU x86_64 user-mode: installed" || echo "QEMU x86_64 user-mode: not installed"
if proot-distro list --quiet 2>/dev/null | grep -Fxq archmobile-x86_64; then
  echo "Arch Linux x86_64 guest: installed"
  proot-distro login archmobile-x86_64 -- /usr/bin/uname -m || true
else echo "Arch Linux x86_64 guest: not installed"; fi
if proot-distro list --quiet 2>/dev/null | grep -Fxq archmobile \
  && proot-distro login archmobile -- /bin/bash -lc 'command -v box64' >/dev/null 2>&1; then
  echo "Box64: installed in ARM64 guest"
else echo "Box64: not installed"; fi
echo "ARM64 apps run natively. Box64 translates supported x86_64 Linux programs. QEMU runs a separate x86_64 userspace with user-mode emulation."
echo "Neither is a full PC virtual machine; compatibility depends on applications and libraries."
