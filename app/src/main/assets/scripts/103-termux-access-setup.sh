#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail

readonly ACTION="${ARCHMOBILE_ACTION:-storage}"
fail() { printf 'ArchMobile: %s\n' "$*" >&2; exit 1; }

[[ -n "${PREFIX:-}" && -d "$PREFIX" ]] || fail "This helper must run inside Termux."

case "$ACTION" in
  storage)
    command -v termux-setup-storage >/dev/null 2>&1 \
      || fail "termux-setup-storage is missing. Update Termux packages, reopen Termux, and retry."
    printf '%s\n' "Termux will ask Android for shared-storage access. Review the Android prompt and allow it if you want ArchMobile to import Linux."
    termux-setup-storage
    [[ -d "$HOME/storage/shared" ]] \
      || fail "Termux did not create ~/storage/shared. Check Termux's Android storage permission, then retry."
    ls -A "$HOME/storage/shared" >/dev/null 2>&1 \
      || fail "Termux still cannot read shared storage. Check its Android Files/Storage permission and run termux-setup-storage again."
    printf '%s\n' "Termux can now read Android shared storage. Return to ArchMobile and retry Linux setup."
    ;;
  check)
    config="$HOME/.termux/termux.properties"
    if [[ -f "$config" ]] && grep -Eq '^[[:space:]]*allow-external-apps[[:space:]]*=[[:space:]]*true([[:space:]]*(#.*)?)?
    ;;
  *)
    fail "Unknown Termux access setup action: $ACTION"
    ;;
esac
 "$config"; then
      printf '%s\n' "Termux external-app access is enabled."
    else
      printf '%s\n' "ACTION REQUIRED: Termux must have allow-external-apps = true in ~/.termux/termux.properties."
      printf '%s\n' "Open Termux, edit that file, add the setting, save it, then run: termux-reload-settings"
      printf '%s\n' "This setting lets ArchMobile run commands inside Termux. Only enable it if you trust this ArchMobile installation."
      exit 20
    fi
    ;;
  *)
    fail "Unknown Termux access setup action: $ACTION"
    ;;
esac
