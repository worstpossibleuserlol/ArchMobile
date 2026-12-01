#!/usr/bin/env bash
set -Eeuo pipefail

readonly ACTION="${ARCHMOBILE_ACTION:-install}"
readonly HOME_DIR="${HOME:?ArchMobile workspace setup requires HOME}"
readonly PLUGIN_BASE="$HOME_DIR/.local/share/archmobile/workspace-plugins"
readonly CONFIG_DIR="$HOME_DIR/.config/archmobile"
readonly CONFIG_FILE="$CONFIG_DIR/workspace-checkpoints.conf"
readonly TMUX_CONFIG="$HOME_DIR/.tmux.conf"
readonly STATE_DIR="$HOME_DIR/.tmux/resurrect"
readonly SOCKET_DIR="$HOME_DIR/.cache/archmobile/tmux-sockets"
readonly RESURRECT_COMMIT="cff343cf9e81983d3da0c8562b01616f12e8d548"
readonly CONTINUUM_COMMIT="0698e8f4b17d6454c71bf5212895ec055c578da0"
readonly RESURRECT_DIR="$PLUGIN_BASE/tmux-resurrect-$RESURRECT_COMMIT"
readonly CONTINUUM_DIR="$PLUGIN_BASE/tmux-continuum-$CONTINUUM_COMMIT"
readonly LAUNCHER="$HOME_DIR/.local/bin/archmobile-workspace-launch"
readonly SOURCE_LINE="source-file -q ~/.config/archmobile/workspace-checkpoints.conf"

umask 077

log() { printf '[ArchMobile Workspace] %s\n' "$*"; }
fail() { log "ERROR: $*"; exit 1; }

secure_paths() {
  local home_real managed_path resolved_path
  home_real="$(realpath -e -- "$HOME_DIR")" || fail "Could not resolve the Arch Linux home directory."
  for managed_path in "$CONFIG_DIR" "$PLUGIN_BASE" "$SOCKET_DIR" "$STATE_DIR" \
      "$HOME_DIR/.local/bin"; do
    resolved_path="$(realpath -m -- "$managed_path")" || fail "Could not resolve managed workspace path: $managed_path"
    case "$resolved_path" in
      "$home_real"/*) ;;
      *) fail "Workspace-managed paths must resolve inside the Arch Linux home directory: $managed_path" ;;
    esac
  done
  for managed_path in "$CONFIG_DIR" "$CONFIG_FILE" "$PLUGIN_BASE" "$SOCKET_DIR" \
      "$STATE_DIR" "$TMUX_CONFIG" "$LAUNCHER"; do
    [[ ! -L "$managed_path" ]] || fail "Refusing to use a symlinked workspace-managed path: $managed_path"
  done
}

# Validate every managed path before mkdir, chmod, cloning, or redirection can follow it.
secure_paths
mkdir -p "$CONFIG_DIR" "$PLUGIN_BASE" "$SOCKET_DIR"
chmod 700 "$PLUGIN_BASE" "$SOCKET_DIR" 2>/dev/null || true
export TMUX_TMPDIR="$SOCKET_DIR"

require_guest() {
  [[ "$(uname -m)" == "aarch64" ]] || fail "Workspace Checkpoints must be installed inside the Arch Linux ARM64 guest."
  command -v pacman >/dev/null 2>&1 || fail "Run this action inside Arch Linux ARM64."
}

secure_state() {
  mkdir -p "$STATE_DIR"
  chmod 700 "$STATE_DIR"
  find "$STATE_DIR" -type d -exec chmod 700 {} + 2>/dev/null || true
  find "$STATE_DIR" -type f -exec chmod 600 {} + 2>/dev/null || true
}

clone_pinned() {
  local label="$1" url="$2" commit="$3" destination="$4" staging actual_url actual_commit
  [[ ! -L "$destination" ]] || fail "The $label plugin path is a symlink; refusing to source code through it: $destination"
  if [[ -d "$destination" ]]; then
    actual_url="$(git -C "$destination" remote get-url origin 2>/dev/null || true)"
    actual_commit="$(git -C "$destination" rev-parse HEAD 2>/dev/null || true)"
    [[ "$actual_url" == "$url" && "$actual_commit" == "$commit" ]] \
      || fail "The existing $label plugin folder does not match the pinned upstream source. It was left untouched: $destination"
    log "$label is already installed at the pinned upstream commit."
    return 0
  fi
  staging="$PLUGIN_BASE/.clone-$label-$BASHPID"
  [[ ! -e "$staging" && ! -L "$staging" ]] || fail "Temporary plugin path already exists or is a symlink: $staging"
  if ! git clone --quiet --no-tags "$url" "$staging"; then
    rm -rf -- "$staging"
    fail "Could not clone $label from $url. Check the Arch guest's network connection."
  fi
  if ! git -C "$staging" checkout --quiet --detach "$commit"; then
    rm -rf -- "$staging"
    fail "Could not check out the pinned $label commit $commit."
  fi
  actual_url="$(git -C "$staging" remote get-url origin)"
  actual_commit="$(git -C "$staging" rev-parse HEAD)"
  [[ "$actual_url" == "$url" && "$actual_commit" == "$commit" ]] || {
    rm -rf -- "$staging"
    fail "Upstream source verification failed for $label."
  }
  mv "$staging" "$destination"
  log "Installed $label from verified upstream commit $commit."
}

write_managed_config() {
  local temp
  if [[ -e "$CONFIG_FILE" ]]; then
    grep -Fqx '# ArchMobile Workspace Checkpoints' "$CONFIG_FILE" \
      || fail "$CONFIG_FILE already exists and is not marked as ArchMobile-managed. It was left untouched."
    log "Keeping the existing ArchMobile workspace configuration."
    return 0
  fi
  temp="$(mktemp "$CONFIG_DIR/workspace-checkpoints.XXXXXX")"
  cat > "$temp" <<EOF
# ArchMobile Workspace Checkpoints
# Upstream plugins are installed at pinned commits in $PLUGIN_BASE.
set -g status on
set -g history-limit 10000
set -g @resurrect-capture-pane-contents 'off'
set -g @continuum-save-interval '15'
set -g @continuum-restore 'on'
set -g @continuum-boot 'off'
run-shell "$RESURRECT_DIR/resurrect.tmux"
run-shell "$CONTINUUM_DIR/continuum.tmux"
EOF
  chmod 600 "$temp"
  mv -f "$temp" "$CONFIG_FILE"
}

ensure_tmux_config() {
  local temp backup
  [[ ! -L "$TMUX_CONFIG" ]] || fail "$TMUX_CONFIG is a symlink; refusing to modify it automatically."
  touch "$TMUX_CONFIG"
  if grep -Fqx "$SOURCE_LINE" "$TMUX_CONFIG"; then
    log "Existing tmux config already loads ArchMobile Workspace Checkpoints."
    return 0
  fi
  backup="$(mktemp "$HOME_DIR/.tmux.conf.archmobile-backup.XXXXXX")"
  if ! cp -p "$TMUX_CONFIG" "$backup"; then
    rm -f -- "$backup"
    fail "Could not create a safe backup of the existing tmux configuration."
  fi
  chmod 600 "$backup"
  temp="$(mktemp "$HOME_DIR/.tmux.conf.archmobile.XXXXXX")"
  cat "$TMUX_CONFIG" > "$temp"
  printf '\n# >>> ArchMobile Workspace Checkpoints >>>\n%s\n# <<< ArchMobile Workspace Checkpoints <<<\n' \
    "$SOURCE_LINE" >> "$temp"
  chmod 600 "$temp"
  mv -f "$temp" "$TMUX_CONFIG"
}

write_launcher() {
  mkdir -p "$HOME_DIR/.local/bin" "$SOCKET_DIR"
  local temp
  temp="$(mktemp "$HOME_DIR/.local/bin/archmobile-workspace-launch.XXXXXX")"
  cat > "$temp" <<'LAUNCH'
#!/usr/bin/env bash
set -Eeuo pipefail
export TMUX_TMPDIR="$HOME/.cache/archmobile/tmux-sockets"
mkdir -p "$TMUX_TMPDIR"
chmod 700 "$TMUX_TMPDIR" 2>/dev/null || true
umask 077

command -v tmux >/dev/null 2>&1 || {
  echo "ArchMobile Workspace Checkpoints needs tmux. Run the install action again." >&2
  exec /bin/bash -l
}

# Start the tmux server first so tmux-continuum can restore the last saved
# workspace before ArchMobile attaches or creates its default session.
if [[ -s "$HOME/.tmux/resurrect/last" ]]; then
  tmux start-server
  for attempt in {1..12}; do
    sessions="$(tmux list-sessions -F '#{session_name}' 2>/dev/null || true)"
    [[ -n "$sessions" ]] && break
    sleep 1
  done
fi

if tmux has-session -t archmobile 2>/dev/null; then
  exec tmux attach-session -t archmobile
fi

sessions="$(tmux list-sessions -F '#{session_name}' 2>/dev/null || true)"
if [[ -n "$sessions" ]]; then
  first_session="${sessions%%$'\n'*}"
  exec tmux attach-session -t "$first_session"
fi

exec tmux new-session -s archmobile
LAUNCH
  chmod 700 "$temp"
  mv -f "$temp" "$LAUNCHER"
}

install_workspace() {
  require_guest
  pacman -S --needed --noconfirm tmux git
  command -v tmux >/dev/null 2>&1 || fail "tmux did not become available after package installation."
  command -v git >/dev/null 2>&1 || fail "git did not become available after package installation."
  clone_pinned "tmux-resurrect" "https://github.com/tmux-plugins/tmux-resurrect.git" "$RESURRECT_COMMIT" "$RESURRECT_DIR"
  clone_pinned "tmux-continuum" "https://github.com/tmux-plugins/tmux-continuum.git" "$CONTINUUM_COMMIT" "$CONTINUUM_DIR"
  [[ -s "$RESURRECT_DIR/resurrect.tmux" && -x "$RESURRECT_DIR/scripts/save.sh" && -x "$RESURRECT_DIR/scripts/restore.sh" ]] \
    || fail "tmux-resurrect installation is incomplete."
  [[ -s "$CONTINUUM_DIR/continuum.tmux" && -s "$CONTINUUM_DIR/scripts/continuum_save.sh" ]] \
    || fail "tmux-continuum installation is incomplete."
  write_managed_config
  ensure_tmux_config
  write_launcher
  secure_state
  if tmux has-session 2>/dev/null; then
    tmux source-file "$HOME_DIR/.tmux.conf"
    log "Workspace plugins are loaded into the active tmux server."
  else
    log "Installed successfully. Close the current plain terminal and relaunch ArchMobile to enter the checkpointed tmux workspace."
  fi
  log "Automatic local workspace saves are enabled every 15 minutes. Manual save: Ctrl-b then Ctrl-s. Restore: Ctrl-b then Ctrl-r."
  log "Saved state is stored locally in $STATE_DIR. Live process memory is not checkpointed."
}

require_installed() {
  [[ -s "$RESURRECT_DIR/scripts/save.sh" && -s "$RESURRECT_DIR/scripts/restore.sh" ]] \
    || fail "Workspace Checkpoints are not installed. Choose Install first."
  command -v tmux >/dev/null 2>&1 || fail "tmux is not installed in the Arch guest."
}

require_active_tmux() {
  if ! tmux has-session 2>/dev/null; then
    fail "No tmux workspace is running. Relaunch ArchMobile into its checkpointed terminal first."
  fi
}

save_workspace() {
  require_installed
  require_active_tmux
  "$RESURRECT_DIR/scripts/save.sh"
  secure_state
  [[ -s "$STATE_DIR/last" ]] || fail "tmux-resurrect finished without creating its last checkpoint."
  log "Workspace checkpoint saved. Terminal layouts, working directories, and supported program restart information are stored locally."
}

restore_workspace() {
  require_installed
  require_active_tmux
  [[ -s "$STATE_DIR/last" ]] || fail "No checkpoint exists yet. Use Save workspace first."
  "$RESURRECT_DIR/scripts/restore.sh"
  secure_state
  log "Saved workspace restore was requested. Existing tmux panes are handled idempotently by tmux-resurrect."
}

set_capture() {
  require_installed
  local value="$1" temp
  [[ -s "$CONFIG_FILE" ]] || fail "Workspace configuration is missing. Run Install first."
  temp="$(mktemp "$CONFIG_DIR/workspace-checkpoints.XXXXXX")"
  if grep -q '^set -g @resurrect-capture-pane-contents ' "$CONFIG_FILE"; then
    sed "s|^set -g @resurrect-capture-pane-contents .*|set -g @resurrect-capture-pane-contents '$value'|" "$CONFIG_FILE" > "$temp"
  else
    cat "$CONFIG_FILE" > "$temp"
    printf "set -g @resurrect-capture-pane-contents '%s'\n" "$value" >> "$temp"
  fi
  chmod 600 "$temp"
  mv -f "$temp" "$CONFIG_FILE"
  if tmux has-session 2>/dev/null; then tmux source-file "$CONFIG_FILE"; fi
  log "Terminal scrollback capture is now $value. This affects future checkpoint saves."
}

workspace_status() {
  echo "=== ArchMobile Workspace Checkpoints ==="
  echo "tmux: $(command -v tmux 2>/dev/null || echo missing)"
  echo "tmux-resurrect commit: $(git -C "$RESURRECT_DIR" rev-parse HEAD 2>/dev/null || echo not-installed)"
  echo "tmux-continuum commit: $(git -C "$CONTINUUM_DIR" rev-parse HEAD 2>/dev/null || echo not-installed)"
  if [[ -s "$STATE_DIR/last" ]]; then
    echo "Last checkpoint: $(date -r "$STATE_DIR/last" '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo available)"
  else
    echo "Last checkpoint: none yet"
  fi
  if [[ -s "$CONFIG_FILE" ]]; then
    grep -E '^set -g @resurrect-capture-pane-contents|^set -g @continuum-save-interval|^set -g @continuum-restore' "$CONFIG_FILE" || true
  else
    echo "Workspace configuration: not installed"
  fi
  if tmux has-session 2>/dev/null; then
    echo "tmux sessions:"
    tmux list-sessions
  else
    echo "tmux sessions: no active server/session"
  fi
  echo "Checkpoint directory: $STATE_DIR"
}

case "$ACTION" in
  install) install_workspace ;;
  status) workspace_status ;;
  save) save_workspace ;;
  restore) restore_workspace ;;
  capture-on) set_capture on ;;
  capture-off) set_capture off ;;
  *) fail "Unknown workspace action: $ACTION" ;;
esac
