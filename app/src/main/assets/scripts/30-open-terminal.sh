#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail

if ! proot-distro list --quiet | grep -Fxq archmobile; then
  echo "The ArchMobile container is not installed yet." >&2
  exit 1
fi

if proot-distro login archmobile -- /bin/bash -lc 'test -x "$HOME/.local/bin/archmobile-workspace-launch"'; then
  exec proot-distro login archmobile --shared-tmp -- /bin/bash -lc 'exec "$HOME/.local/bin/archmobile-workspace-launch"'
fi

exec proot-distro login archmobile --shared-tmp
