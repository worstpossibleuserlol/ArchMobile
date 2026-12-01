#!/usr/bin/env bash
# ArchMobile mobile-friendly XFCE settings profile.
# Original implementation inspired by DroidDesk's GPL-3.0 mobile XFCE concept;
# no DroidDesk source or assets are copied here.
set -Eeuo pipefail

readonly ACTION="$(printenv ARCHMOBILE_ACTION || printf status)"
readonly HOME_DIR="$HOME"
readonly CONFIG_ROOT="$HOME/.config/archmobile/mobile-workspace"
readonly BACKUP_FILE="$CONFIG_ROOT/xfconf-before.tsv"
readonly MARKER="# Managed by ArchMobile Mobile Workspace"

fail() { printf '[ArchMobile Workspace] ERROR: %s\n' "$*" >&2; exit 1; }
note() { printf '[ArchMobile Workspace] %s\n' "$*"; }

secure_paths() {
  local home_real path resolved
  home_real="$(realpath -e -- "$HOME_DIR")" || fail "Could not resolve Arch Linux HOME."
  for path in "$HOME_DIR/.config" "$HOME_DIR/.config/archmobile" "$CONFIG_ROOT" "$HOME_DIR/Desktop"; do
    resolved="$(realpath -m -- "$path")" || fail "Could not resolve path: $path"
    case "$resolved" in "$home_real"/*) ;; *) fail "Mobile Workspace paths must remain inside Arch Linux HOME." ;; esac
    [[ ! -L "$path" ]] || fail "Refusing a symlinked path: $path"
  done
  [[ ! -L "$BACKUP_FILE" ]] || fail "Refusing a symlinked profile backup."
}

require_xfce_tools() {
  command -v xfconf-query >/dev/null 2>&1 || fail "xfconf-query is missing. Install the XFCE desktop first."
  command -v dbus-run-session >/dev/null 2>&1 || fail "dbus-run-session is missing. Install the XFCE desktop first."
}

xfconf() {
  dbus-run-session -- xfconf-query "$@"
}

# The list is deliberately limited to simple, scalar properties. Values are
# stored as TSV so Reset can restore the exact settings that existed before.
write_backup() {
  local temp channel property type current exists
  temp="$(mktemp "$CONFIG_ROOT/.xfconf-backup.XXXXXX")"
  while IFS='|' read -r channel property type desired; do
    [[ -n "$channel" ]] || continue
    exists=0
    current=""
    if current="$(xfconf --channel "$channel" --property "$property" 2>/dev/null)"; then
      exists=1
    fi
    [[ "$current" != *$'\t'* && "$current" != *$'\n'* ]] || {
      rm -f -- "$temp"
      fail "A current XFCE setting is not a supported scalar value: $channel $property"
    }
    printf '%s\t%s\t%s\t%s\t%s\n' "$channel" "$property" "$type" "$exists" "$current" >> "$temp"
  done <<'SETTINGS'
xfwm4|/general/easy_click|string|Alt
xfwm4|/general/snap_to_border|bool|true
xfwm4|/general/tile_on_move|bool|true
xsettings|/Gtk/FontName|string|Sans 12
xsettings|/Gtk/CursorThemeSize|int|32
xsettings|/Xft/DPI|int|144
xfce4-panel|/panels/panel-1/size|int|48
xfce4-panel|/panels/panel-1/icon-size|int|32
SETTINGS
  chmod 600 "$temp"
  mv -f -- "$temp" "$BACKUP_FILE"
}

set_mobile_settings() {
  local channel property type desired
  while IFS='|' read -r channel property type desired; do
    [[ -n "$channel" ]] || continue
    xfconf --channel "$channel" --property "$property" --create --type "$type" --set "$desired"
  done <<'SETTINGS'
xfwm4|/general/easy_click|string|Alt
xfwm4|/general/snap_to_border|bool|true
xfwm4|/general/tile_on_move|bool|true
xsettings|/Gtk/FontName|string|Sans 12
xsettings|/Gtk/CursorThemeSize|int|32
xsettings|/Xft/DPI|int|144
xfce4-panel|/panels/panel-1/size|int|48
xfce4-panel|/panels/panel-1/icon-size|int|32
SETTINGS
}

write_shortcut() {
  local name="$1" command="$2" icon="$3" file temp
  file="$HOME_DIR/Desktop/ArchMobile $name.desktop"
  if [[ -e "$file" ]]; then
    [[ -f "$file" && ! -L "$file" ]] || fail "Refusing non-regular shortcut path: $file"
    grep -Fq "$MARKER" "$file" || {
      note "Keeping existing unmanaged shortcut: $(basename "$file")"
      return 0
    }
  fi
  temp="$(mktemp "$HOME_DIR/Desktop/.archmobile-shortcut.XXXXXX")"
  cat > "$temp" <<EOF
[Desktop Entry]
$MARKER
Version=1.0
Type=Application
Name=ArchMobile $name
Comment=Open $name in the ArchMobile Linux desktop
Exec=$command
Icon=$icon
Terminal=false
StartupNotify=true
EOF
  chmod 755 "$temp"
  mv -f -- "$temp" "$file"
}

apply_profile() {
  require_xfce_tools
  mkdir -p "$CONFIG_ROOT" "$HOME_DIR/Desktop"
  [[ ! -e "$BACKUP_FILE" ]] || {
    [[ -f "$BACKUP_FILE" ]] || fail "Profile backup path is not a regular file."
    note "Keeping the original pre-profile XFCE settings backup."
  }
  [[ -s "$BACKUP_FILE" ]] || write_backup
  set_mobile_settings
  if command -v xfce4-terminal >/dev/null 2>&1; then write_shortcut "Terminal" "xfce4-terminal" "org.xfce.terminalemulator"; fi
  if command -v thunar >/dev/null 2>&1; then write_shortcut "Files" "thunar" "org.xfce.filemanager"; fi
  if command -v xfce4-settings-manager >/dev/null 2>&1; then write_shortcut "Settings" "xfce4-settings-manager" "preferences-desktop"; fi
  if command -v xfce4-taskmanager >/dev/null 2>&1; then write_shortcut "Task Manager" "xfce4-taskmanager" "utilities-system-monitor"; fi
  if command -v exo-open >/dev/null 2>&1; then write_shortcut "Browser" "exo-open --launch WebBrowser" "web-browser"; fi
  printf 'ArchMobile Mobile Workspace profile v1\n' > "$CONFIG_ROOT/profile.marker"
  chmod 600 "$CONFIG_ROOT/profile.marker"
  note "Mobile workspace profile applied. Restart the XFCE desktop to see panel and font changes."
}

show_status() {
  require_xfce_tools
  echo "=== ArchMobile Mobile Workspace ==="
  [[ -s "$CONFIG_ROOT/profile.marker" ]] && echo "Profile: applied" || echo "Profile: not applied"
  [[ -s "$BACKUP_FILE" ]] && echo "Original settings backup: available" || echo "Original settings backup: missing"
  local channel property type desired current
  while IFS='|' read -r channel property type desired; do
    [[ -n "$channel" ]] || continue
    current="$(xfconf --channel "$channel" --property "$property" 2>/dev/null || true)"
    printf '%s %s = %s\n' "$channel" "$property" "${current:-unset}"
  done <<'SETTINGS'
xfwm4|/general/easy_click|string|Alt
xfwm4|/general/snap_to_border|bool|true
xfwm4|/general/tile_on_move|bool|true
xsettings|/Gtk/FontName|string|Sans 12
xsettings|/Gtk/CursorThemeSize|int|32
xsettings|/Xft/DPI|int|144
xfce4-panel|/panels/panel-1/size|int|48
xfce4-panel|/panels/panel-1/icon-size|int|32
SETTINGS
}

reset_profile() {
  require_xfce_tools
  [[ -s "$BACKUP_FILE" ]] || fail "No original settings backup exists; nothing was changed by this profile."
  local channel property type existed previous file
  while IFS=$'\t' read -r channel property type existed previous; do
    [[ -n "$channel" && -n "$property" ]] || continue
    if [[ "$existed" == 1 ]]; then
      xfconf --channel "$channel" --property "$property" --create --type "$type" --set "$previous"
    else
      xfconf --channel "$channel" --property "$property" --reset >/dev/null 2>&1 || true
    fi
  done < "$BACKUP_FILE"

  for file in "$HOME_DIR"/Desktop/ArchMobile\ *.desktop; do
    [[ -f "$file" && ! -L "$file" ]] || continue
    grep -Fq "$MARKER" "$file" && rm -f -- "$file"
  done
  rm -f -- "$CONFIG_ROOT/profile.marker" "$BACKUP_FILE"
  note "Restored original XFCE settings and removed ArchMobile-managed desktop shortcuts."
}

secure_paths
case "$ACTION" in
  apply) apply_profile ;;
  status) show_status ;;
  reset) reset_profile ;;
  *) fail "Unknown Mobile Workspace action." ;;
esac
