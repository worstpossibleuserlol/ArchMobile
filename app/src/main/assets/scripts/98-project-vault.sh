#!/usr/bin/env bash
set -Eeuo pipefail

readonly RESTIC_VERSION="0.20.0"
readonly RESTIC_ASSET_URL="https://github.com/restic/restic/releases/download/v0.20.0/restic_0.20.0_linux_arm64.bz2"
readonly RESTIC_ASSET_SHA256="1188daded239bccb5952a01d2ad33e77a0d3dc34f9d9fc1e7fdda618d44938ef"
readonly HOME_DIR="${HOME:?Project Vault requires an Arch Linux home directory}"
readonly CONFIG_DIR="${ARCHMOBILE_PROJECT_VAULT_CONFIG_DIR:-$HOME_DIR/.config/archmobile/project-vault}"
readonly VAULT_ROOT="${ARCHMOBILE_PROJECT_VAULT_ROOT:-$HOME_DIR/ArchMobileProjectVault}"
readonly RESTORE_ROOT="$VAULT_ROOT/Restores"
readonly REPO="$VAULT_ROOT/repository"
readonly PASSWORD_FILE="$CONFIG_DIR/password"
readonly SOURCES_FILE="$CONFIG_DIR/sources.list"
readonly EXCLUDES_FILE="$CONFIG_DIR/excludes.txt"
readonly AUTO_FLAG="$CONFIG_DIR/auto-enabled"
readonly LOCK_FILE="$CONFIG_DIR/backup.lock"
readonly AUTO_LOG="$VAULT_ROOT/automatic-backups.log"
readonly SCHEDULER="$HOME_DIR/.local/bin/archmobile-project-vault-scheduler"
readonly RESTIC_BIN="${ARCHMOBILE_PROJECT_VAULT_RESTIC_BIN:-/usr/local/bin/restic}"
readonly ACTION="${ARCHMOBILE_ACTION:-status}"
readonly INPUT_FILE="${ARCHMOBILE_PROJECT_VAULT_INPUT_FILE:-}"

umask 077

log() { printf '[Project Vault] %s\n' "$*"; }
fail() { log "ERROR: $*"; exit 1; }

require_guest() {
  [[ "$(uname -m)" == "aarch64" ]] || fail "Project Vault must run inside the Arch Linux ARM64 guest."
  command -v pacman >/dev/null 2>&1 || fail "Run this action inside Arch Linux ARM64."
}
open_input() {
  if [[ -n "$INPUT_FILE" ]]; then
    exec 7< "$INPUT_FILE"
  else
    [[ -r /dev/tty ]] || fail "This action needs an interactive Termux terminal."
    exec 7<> /dev/tty
  fi
}
ask_line() {
  local prompt="$1" output_name="$2" value
  printf '%s' "$prompt" >&2
  IFS= read -r -u 7 value || fail "No input was received."
  printf -v "$output_name" '%s' "$value"
}
ask_secret() {
  local prompt="$1" output_name="$2" value
  printf '%s' "$prompt" >&2
  IFS= read -r -s -u 7 value || fail "No password was received."
  printf '\n' >&2
  printf -v "$output_name" '%s' "$value"
}

secure_layout() {
  # Reject paths that resolve outside HOME before mkdir/chmod/redirection can follow them.
  local home_real managed_path resolved_path
  home_real="$(realpath -e -- "$HOME_DIR")" || fail "Could not resolve the Arch Linux home directory."
  for managed_path in "$CONFIG_DIR" "$VAULT_ROOT" "$RESTORE_ROOT" \
      "$HOME_DIR/.local/bin" "$HOME_DIR/.cache/archmobile"; do
    resolved_path="$(realpath -m -- "$managed_path")" || fail "Could not resolve Project Vault path: $managed_path"
    case "$resolved_path" in
      "$home_real"/*) ;;
      *) fail "Project Vault managed paths must resolve inside the Arch Linux home directory: $managed_path" ;;
    esac
  done
  # Also reject direct symlinks, including dangling links, before touching files.
  [[ ! -L "$CONFIG_DIR" && ! -L "$VAULT_ROOT" && ! -L "$RESTORE_ROOT" ]] \
    || fail "Project Vault directories must not be symlinks."
  mkdir -p "$CONFIG_DIR" "$VAULT_ROOT" "$RESTORE_ROOT" "$HOME_DIR/.local/bin" "$HOME_DIR/.cache/archmobile"
  for managed_path in "$SOURCES_FILE" "$EXCLUDES_FILE" "$PASSWORD_FILE" "$AUTO_FLAG" \
      "$LOCK_FILE" "$SCHEDULER" "$REPO" "$REPO/config"; do
    [[ ! -L "$managed_path" ]] || fail "Project Vault managed path must not be a symlink: $managed_path"
  done
  chmod 700 "$CONFIG_DIR" "$VAULT_ROOT" "$RESTORE_ROOT" "$HOME_DIR/.cache/archmobile"
  if [[ ! -e "$SOURCES_FILE" ]]; then
    : > "$SOURCES_FILE"
    chmod 600 "$SOURCES_FILE"
  fi
  if [[ ! -e "$EXCLUDES_FILE" ]]; then
    cat > "$EXCLUDES_FILE" <<'EXCLUDES'
**/.cache/**
**/node_modules/**
**/.gradle/caches/**
**/.npm/**
**/.cargo/registry/**
**/.cargo/git/**
**/target/**
**/build/**
**/.venv/**
**/venv/**
**/__pycache__/**
**/*.tmp
**/*.swp
EXCLUDES
    chmod 600 "$EXCLUDES_FILE"
  fi
  chmod 600 "$SOURCES_FILE" "$EXCLUDES_FILE"
}

install_restic() {
  require_guest
  pacman -S --needed --noconfirm curl bzip2 coreutils tmux
  command -v curl >/dev/null 2>&1 || fail "curl is missing after package installation."
  command -v bzip2 >/dev/null 2>&1 || fail "bzip2 is missing after package installation."
  command -v sha256sum >/dev/null 2>&1 || fail "sha256sum is missing after package installation."
  if [[ -x "$RESTIC_BIN" ]] && "$RESTIC_BIN" version 2>/dev/null | grep -Fq "restic $RESTIC_VERSION"; then
    log "Restic $RESTIC_VERSION is already installed."
    return 0
  fi
  [[ ! -L "$RESTIC_BIN" ]] || fail "Refusing to replace a symlink at $RESTIC_BIN."
  local work archive binary
  work="$(mktemp -d "${TMPDIR:-/tmp}/archmobile-restic.XXXXXX")"
  archive="$work/restic_linux_arm64.bz2"
  binary="$work/restic"
  if ! curl --proto '=https' --proto-redir '=https' --fail --location --retry 3 --connect-timeout 20 \
      --output "$archive" "$RESTIC_ASSET_URL"; then
    rm -rf -- "$work"
    fail "Could not download the official Restic ARM64 release."
  fi
  printf '%s  %s\n' "$RESTIC_ASSET_SHA256" "$archive" | sha256sum -c - || {
    rm -rf -- "$work"
    fail "Restic release checksum verification failed. The existing installation was not changed."
  }
  if ! bzip2 -dc "$archive" > "$binary"; then
    rm -rf -- "$work"
    fail "Could not decompress the official Restic release."
  fi
  chmod 700 "$binary"
  "$binary" version 2>/dev/null | grep -Fq "restic $RESTIC_VERSION" || {
    rm -rf -- "$work"
    fail "Downloaded Restic binary reported an unexpected version."
  }
  mkdir -p "$(dirname "$RESTIC_BIN")"
  install -m 0755 "$binary" "$RESTIC_BIN"
  rm -rf -- "$work"
  log "Installed verified Restic $RESTIC_VERSION for Linux ARM64."
}
require_restic() {
  [[ -x "$RESTIC_BIN" ]] || fail "Restic is not installed. Choose Install Restic first."
  "$RESTIC_BIN" version | grep -Fq "restic $RESTIC_VERSION" \
    || fail "The installed Restic version is not the pinned $RESTIC_VERSION release. Run Install / update Restic."
}
require_password() {
  [[ -f "$PASSWORD_FILE" && ! -L "$PASSWORD_FILE" && -s "$PASSWORD_FILE" ]] \
    || fail "The repository password is not configured. Choose Initialize encrypted repository first."
  chmod 600 "$PASSWORD_FILE"
}
require_repository() {
  require_restic
  require_password
  [[ -f "$REPO/config" ]] || fail "The encrypted repository is not initialized. Choose Initialize encrypted repository first."
}
restic_cmd() {
  RESTIC_REPOSITORY="$REPO" RESTIC_PASSWORD_FILE="$PASSWORD_FILE" RESTIC_CACHE_DIR="$HOME_DIR/.cache/archmobile/restic" \
    "$RESTIC_BIN" "$@"
}

canonical_home() { realpath -e -- "$HOME_DIR"; }
normalize_source() {
  local raw="$1" home_real candidate vault_real config_real
  [[ -n "$raw" ]] || fail "Folder path cannot be empty."
  raw="${raw/#\~/$HOME_DIR}"
  [[ "$raw" == /* ]] || raw="$HOME_DIR/$raw"
  [[ -d "$raw" ]] || fail "Folder does not exist: $raw"
  candidate="$(realpath -e -- "$raw")"
  home_real="$(canonical_home)"
  [[ "$candidate" != "$home_real" ]] || fail "Backing up the entire home folder is disabled. Choose specific project folders."
  case "$candidate" in "$home_real"/*) ;; *) fail "Project Vault only accepts folders inside your Arch Linux home directory." ;; esac
  vault_real="$(realpath -m -- "$VAULT_ROOT")"
  config_real="$(realpath -m -- "$CONFIG_DIR")"
  case "$candidate/" in
    "$vault_real/"*) fail "The backup repository and restore staging folders cannot be included as source folders." ;;
    "$config_real/"*) fail "Project Vault's password/configuration folder cannot be included as a source folder." ;;
  esac
  case "$vault_real/" in "$candidate/"*) fail "A source folder cannot contain the Project Vault repository or restore staging area." ;; esac
  case "$config_real/" in "$candidate/"*) fail "A source folder cannot contain Project Vault's password/configuration folder." ;; esac
  printf '%s' "$candidate"
}
validate_sources() {
  [[ -s "$SOURCES_FILE" ]] || fail "No project folders are configured. Add a folder first."
  local source normalized count=0
  while IFS= read -r source || [[ -n "$source" ]]; do
    [[ -n "$source" ]] || continue
    count=$((count + 1))
    normalized="$(normalize_source "$source")"
    [[ "$normalized" == "$source" ]] || fail "A configured folder path changed. Remove and add it again: $source"
  done < "$SOURCES_FILE"
  (( count > 0 )) || fail "No project folders are configured. Add a folder first."
}

initialize_repository() {
  require_restic
  secure_layout
  [[ ! -f "$REPO/config" ]] || fail "The Project Vault repository already exists. It was not overwritten."
  open_input
  local first second temp
  ask_secret "Create a Project Vault password (at least 12 characters): " first
  [[ "${#first}" -ge 12 ]] || fail "Use a password with at least 12 characters."
  ask_secret "Confirm Project Vault password: " second
  [[ "$first" == "$second" ]] || fail "The passwords did not match."
  temp="$(mktemp "$CONFIG_DIR/password.XXXXXX")"
  printf '%s' "$first" > "$temp"
  chmod 600 "$temp"
  unset first second
  mv -f "$temp" "$PASSWORD_FILE"
  log "Initializing encrypted local repository..."
  if restic_cmd init; then
    log "Encrypted Project Vault repository initialized at $REPO."
    log "Keep the password somewhere safe outside this device. Losing it makes the repository unreadable."
  else
    log "Repository initialization failed. The saved password file was kept so you can retry."
    return 1
  fi
}

write_sources() {
  local temp
  temp="$(mktemp "$CONFIG_DIR/sources.list.XXXXXX")"
  if (($#)); then
    if ! printf '%s\n' "$@" > "$temp"; then
      rm -f -- "$temp"
      fail "Could not write the updated project folder list."
    fi
  else
    : > "$temp"
  fi
  chmod 600 "$temp"
  if ! mv -f -- "$temp" "$SOURCES_FILE"; then
    rm -f -- "$temp"
    fail "Could not publish the updated project folder list."
  fi
}

add_source() {
  secure_layout
  open_input
  local entered normalized current
  ask_line "Enter a project folder inside your Arch home (example: ~/Projects/Game): " entered
  normalized="$(normalize_source "$entered")"
  mapfile -t sources < "$SOURCES_FILE"
  for current in "${sources[@]}"; do
    [[ -n "$current" ]] || continue
    [[ "$current" != "$normalized" ]] || fail "That folder is already configured."
    case "$normalized/" in "$current/"*) fail "That folder is already covered by an existing parent source: $current" ;; esac
    case "$current/" in "$normalized/"*) fail "That folder already contains a configured source: $current" ;; esac
  done
  sources+=("$normalized")
  write_sources "${sources[@]}"
  log "Added project folder: $normalized"
}

remove_source() {
  secure_layout
  mapfile -t sources < "$SOURCES_FILE"
  (("${#sources[@]}" > 0)) || fail "No project folders are configured."
  local index
  printf 'Configured project folders:\n'
  for index in "${!sources[@]}"; do
    printf '  %d) %s\n' "$((index + 1))" "${sources[$index]}"
  done
  open_input
  ask_line "Folder number to remove: " index
  [[ "$index" =~ ^[0-9]+$ ]] || fail "Enter a valid folder number."
  (( index >= 1 && index <= ${#sources[@]} )) || fail "Folder number is out of range."
  unset 'sources[index-1]'
  write_sources "${sources[@]}"
  log "Removed the selected folder from future snapshots. Existing snapshots were not deleted."
}

run_backup() {
  require_repository
  validate_sources
  (
    exec 9>"$LOCK_FILE"
    flock -n 9 || fail "Another Project Vault backup is already running."
    log "Creating encrypted incremental snapshot..."
    restic_cmd backup --files-from-verbatim "$SOURCES_FILE" --exclude-file "$EXCLUDES_FILE" \
      --host archmobile --tag archmobile-project-vault
    log "Project snapshot completed. Previous snapshots remain available."
  )
}
list_snapshots() {
  require_repository
  restic_cmd snapshots --compact
}

restore_to_staging() {
  require_repository
  validate_sources
  open_input
  local snapshot selected normalized source stamp target allowed
  list_snapshots
  ask_line "Snapshot ID (or latest): " snapshot
  [[ "$snapshot" == "latest" || "$snapshot" =~ ^[0-9a-fA-F]{8,64}$ ]] \
    || fail "Enter latest or a snapshot ID shown above."
  ask_line "Exact file or folder path to restore (inside a configured source): " selected
  [[ -n "$selected" ]] || fail "Restore path cannot be empty."
  selected="${selected/#\~/$HOME_DIR}"
  [[ "$selected" == /* ]] || selected="$HOME_DIR/$selected"
  normalized="$(realpath -m -- "$selected")"
  allowed=0
  while IFS= read -r source || [[ -n "$source" ]]; do
    [[ -n "$source" ]] || continue
    case "$normalized" in "$source"|"$source"/*) allowed=1; break ;; esac
  done < "$SOURCES_FILE"
  (( allowed == 1 )) || fail "The restore path must be inside one of the configured project folders."
  stamp="$(date -u +%Y%m%dT%H%M%SZ)-$BASHPID"
  target="$RESTORE_ROOT/$stamp"
  mkdir -p "$target"
  chmod 700 "$target"
  log "Restoring into a separate staging folder; the original project will not be overwritten."
  if restic_cmd restore "$snapshot" --target "$target" --include "$normalized"; then
    log "Restored data is staged at: $target/${normalized#/}"
    log "Review the staged files, then copy them into your project manually."
  else
    rm -rf -- "$target"
    fail "Restore failed. The original project was not modified."
  fi
}

verify_repository() {
  require_repository
  log "Checking Project Vault repository metadata and indexes..."
  restic_cmd check
  log "Repository check completed."
}

prune_retention() {
  require_repository
  (
    exec 9>"$LOCK_FILE"
    flock -n 9 || fail "Another Project Vault backup or prune operation is already running."
    log "Applying retention: keep the last 7 daily, 4 weekly, and 3 monthly snapshots."
    restic_cmd forget --keep-daily 7 --keep-weekly 4 --keep-monthly 3 --prune
    log "Retention completed. Snapshots outside the selected policy were removed."
  )
}

write_scheduler() {
  local temp
  temp="$(mktemp "$HOME_DIR/.local/bin/project-vault-scheduler.XXXXXX")"
  cat > "$temp" <<'SCHEDULER'
#!/usr/bin/env bash
set -Eeuo pipefail
readonly HOME_DIR="${HOME:?}"
readonly CONFIG_DIR="$HOME_DIR/.config/archmobile/project-vault"
readonly VAULT_ROOT="$HOME_DIR/ArchMobileProjectVault"
readonly REPO="$VAULT_ROOT/repository"
readonly PASSWORD_FILE="$CONFIG_DIR/password"
readonly SOURCES_FILE="$CONFIG_DIR/sources.list"
readonly EXCLUDES_FILE="$CONFIG_DIR/excludes.txt"
readonly AUTO_FLAG="$CONFIG_DIR/auto-enabled"
readonly LOCK_FILE="$CONFIG_DIR/backup.lock"
readonly AUTO_LOG="$VAULT_ROOT/automatic-backups.log"
readonly RESTIC_BIN="/usr/local/bin/restic"
readonly RESTORE_INTERVAL=1800
umask 077
mkdir -p "$VAULT_ROOT" "$HOME_DIR/.cache/archmobile/restic"
chmod 700 "$VAULT_ROOT"

while [[ -f "$AUTO_FLAG" ]]; do
  for ((elapsed=0; elapsed<RESTORE_INTERVAL; elapsed+=10)); do
    [[ -f "$AUTO_FLAG" ]] || exit 0
    sleep 10
  done
  [[ -f "$AUTO_FLAG" ]] || exit 0
  {
    if flock -n 9; then
      if [[ -x "$RESTIC_BIN" && -s "$PASSWORD_FILE" && -s "$SOURCES_FILE" ]]; then
        RESTIC_REPOSITORY="$REPO" RESTIC_PASSWORD_FILE="$PASSWORD_FILE" \
          RESTIC_CACHE_DIR="$HOME_DIR/.cache/archmobile/restic" \
          "$RESTIC_BIN" backup --files-from-verbatim "$SOURCES_FILE" --exclude-file "$EXCLUDES_FILE" \
          --host archmobile --tag archmobile-project-vault
      else
        echo "[Project Vault] Automatic backup skipped: configuration or Restic is missing."
      fi
    else
      echo "[Project Vault] Automatic backup skipped: another backup is active."
    fi
  } 9>"$LOCK_FILE" >> "$AUTO_LOG" 2>&1
done
SCHEDULER
  chmod 700 "$temp"
  mv -f "$temp" "$SCHEDULER"
}

enable_automatic() {
  require_repository
  validate_sources
  command -v tmux >/dev/null 2>&1 || fail "tmux is missing. Run Install / update Restic first."
  run_backup
  write_scheduler
  : > "$AUTO_FLAG"
  chmod 600 "$AUTO_FLAG"
  log "Automatic snapshots are enabled every 30 minutes."
  log "The scheduler starts with the next ArchMobile terminal or desktop session and stops when that session exits."
}

disable_automatic() {
  rm -f "$AUTO_FLAG"
  log "Automatic snapshots disabled. The scheduler exits within about 10 seconds when idle; any active snapshot is allowed to finish."
}

show_status() {
  echo "=== ArchMobile Project Vault ==="
  echo "Restic: $("$RESTIC_BIN" version 2>/dev/null || echo not-installed)"
  echo "Repository: $REPO"
  [[ -f "$REPO/config" ]] && echo "Encrypted repository: initialized" || echo "Encrypted repository: not initialized"
  [[ -s "$PASSWORD_FILE" ]] && echo "Local password file: present (permissions restricted)" || echo "Local password file: missing"
  [[ -f "$AUTO_FLAG" ]] && echo "Automatic snapshots: enabled (30-minute interval; starts with the next ArchMobile session)" || echo "Automatic snapshots: disabled"
  echo "Configured source folders:"
  if [[ -s "$SOURCES_FILE" ]]; then sed 's/^/  - /' "$SOURCES_FILE"; else echo "  none"; fi
  echo "Exclusion patterns: $EXCLUDES_FILE"
  if [[ -f "$REPO/config" && -x "$RESTIC_BIN" && -s "$PASSWORD_FILE" ]]; then
    echo "Recent snapshots:"
    restic_cmd snapshots --latest 5 --compact || true
  else
    echo "Snapshots: unavailable until the encrypted repository is initialized."
  fi
  echo "Restore staging folder: $RESTORE_ROOT"
}

require_guest
secure_layout
case "$ACTION" in
  install) install_restic; secure_layout; write_scheduler; log "Project Vault is ready. Initialize its encrypted repository and choose project folders." ;;
  init) initialize_repository ;;
  add-source) add_source ;;
  remove-source) remove_source ;;
  backup) run_backup ;;
  snapshots) list_snapshots ;;
  restore) restore_to_staging ;;
  check) verify_repository ;;
  prune) prune_retention ;;
  auto-on) enable_automatic ;;
  auto-off) disable_automatic ;;
  status) show_status ;;
  *) fail "Unknown Project Vault action: $ACTION" ;;
esac
