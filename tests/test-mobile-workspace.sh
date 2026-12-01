#!/usr/bin/env bash
set -Eeuo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
script="$root/app/src/main/assets/scripts/101-mobile-workspace.sh"
tmp="$(mktemp -d)"
trap 'status=$?; if (( status != 0 )); then echo "Mobile Workspace test failed; logs and files:" >&2; find "$tmp" -maxdepth 6 -type f -print >&2; while IFS= read -r file; do echo "--- $file" >&2; cat "$file" >&2; done < <(find "$tmp" -type f -name "*.log" -print); fi; rm -rf "$tmp"' EXIT
export HOME="$tmp/home" MOCK_XFCONF_STATE="$tmp/xfconf"
mkdir -p "$HOME/.config" "$HOME/Desktop" "$tmp/bin" "$MOCK_XFCONF_STATE"

cat > "$tmp/bin/dbus-run-session" <<'MOCK'
#!/usr/bin/env bash
[[ "$1" == -- ]] || exit 80
shift
exec "$@"
MOCK
cat > "$tmp/bin/xfconf-query" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
channel=""
property=""
value=""
set_value=0
reset_value=0
while (($#)); do
  case "$1" in
    --channel|-c) channel="$2"; shift 2 ;;
    --property|-p) property="$2"; shift 2 ;;
    --set|-s) value="$2"; set_value=1; shift 2 ;;
    --reset|-r) reset_value=1; shift ;;
    --create) shift ;;
    --type) shift 2 ;;
    *) shift ;;
  esac
done
[[ -n "$channel" && -n "$property" ]]
key="$(printf '%s_%s' "$channel" "$property" | tr '/ ' '__')"
file="$MOCK_XFCONF_STATE/$key"
if (( set_value )); then
  printf '%s' "$value" > "$file"
  exit 0
fi
if (( reset_value )); then
  rm -f -- "$file"
  exit 0
fi
[[ -f "$file" ]] || exit 1
cat "$file"
MOCK

for app in xfce4-terminal thunar xfce4-settings-manager xfce4-taskmanager exo-open; do
  cat > "$tmp/bin/$app" <<'MOCK'
#!/usr/bin/env bash
exit 0
MOCK
done
chmod +x "$tmp/bin/"*
export PATH="$tmp/bin:/usr/bin:/bin"

# Seed prior settings, including values that do not match ArchMobile's profile.
printf 'Super' > "$MOCK_XFCONF_STATE/xfwm4__general__easy_click"
printf 'Sans 10' > "$MOCK_XFCONF_STATE/xsettings__Gtk__FontName"
printf '36' > "$MOCK_XFCONF_STATE/xfce4-panel__panels__panel-1__size"
printf 'User owns this shortcut\n' > "$HOME/Desktop/ArchMobile Terminal.desktop"

ARCHMOBILE_ACTION=apply bash "$script" > "$tmp/apply.log"
grep -q 'Mobile workspace profile applied' "$tmp/apply.log"
grep -Fqx 'Alt' "$MOCK_XFCONF_STATE/xfwm4__general__easy_click"
grep -Fqx 'Sans 12' "$MOCK_XFCONF_STATE/xsettings__Gtk__FontName"
grep -Fqx '48' "$MOCK_XFCONF_STATE/xfce4-panel__panels__panel-1__size"
grep -Fq 'User owns this shortcut' "$HOME/Desktop/ArchMobile Terminal.desktop"
grep -Fq '# Managed by ArchMobile Mobile Workspace' "$HOME/Desktop/ArchMobile Files.desktop"

backup="$HOME/.config/archmobile/mobile-workspace/xfconf-before.tsv"
[[ -s "$backup" ]]
grep -Fq $'xfwm4\t/general/easy_click\tstring\t1\tSuper' "$backup"
grep -Fq $'xsettings\t/Gtk/FontName\tstring\t1\tSans 10' "$backup"
backup_hash="$(sha256sum "$backup" | awk '{print $1}')"

# Reapplying must not replace the original pre-profile snapshot.
ARCHMOBILE_ACTION=apply bash "$script" > "$tmp/reapply.log"
[[ "$backup_hash" == "$(sha256sum "$backup" | awk '{print $1}')" ]]
ARCHMOBILE_ACTION=status bash "$script" > "$tmp/status.log"
grep -Fq 'Profile: applied' "$tmp/status.log"

ARCHMOBILE_ACTION=reset bash "$script" > "$tmp/reset.log"
grep -Fqx 'Super' "$MOCK_XFCONF_STATE/xfwm4__general__easy_click"
grep -Fqx 'Sans 10' "$MOCK_XFCONF_STATE/xsettings__Gtk__FontName"
grep -Fqx '36' "$MOCK_XFCONF_STATE/xfce4-panel__panels__panel-1__size"
[[ ! -e "$MOCK_XFCONF_STATE/xfwm4__general__snap_to_border" ]]
[[ ! -e "$HOME/Desktop/ArchMobile Files.desktop" ]]
grep -Fq 'User owns this shortcut' "$HOME/Desktop/ArchMobile Terminal.desktop"
[[ ! -e "$backup" ]]

# A symlinked .config parent that escapes HOME must be rejected before writes.
escape_home="$tmp/escape-home"
outside="$tmp/outside"
mkdir -p "$escape_home" "$outside"
ln -s "$outside" "$escape_home/.config"
if HOME="$escape_home" ARCHMOBILE_ACTION=apply bash "$script" > "$tmp/escape.log" 2>&1; then
  echo "Mobile Workspace unexpectedly wrote through a symlinked .config directory." >&2
  exit 1
fi
[[ ! -e "$outside/archmobile/mobile-workspace/xfconf-before.tsv" ]]
grep -Fq 'must remain inside Arch Linux HOME' "$tmp/escape.log"

echo "ArchMobile Mobile Workspace apply, backup, reset, shortcut and path-safety tests passed."
