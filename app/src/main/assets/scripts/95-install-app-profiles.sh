#!/usr/bin/env bash
set -Eeuo pipefail
if [[ "$(uname -m)" != "aarch64" ]] || ! command -v pacman >/dev/null 2>&1; then
  echo "Run this installer from the ArchMobile ARM64 guest." >&2
  exit 1
fi
PROFILE_TOOL_DIR="${ARCHMOBILE_APP_PROFILE_BIN_DIR:-/usr/local/bin}"
[[ ! -L "$PROFILE_TOOL_DIR" ]] || { echo "Refusing to install through a symlinked app-profile tool directory." >&2; exit 1; }
install -d -m 0755 "$PROFILE_TOOL_DIR"
PROFILE_TOOL="$PROFILE_TOOL_DIR/archmobile-app-profile"
[[ ! -L "$PROFILE_TOOL" ]] || { echo "Refusing to replace a symlinked app-profile tool." >&2; exit 1; }
PROFILE_TOOL_TEMP="$(mktemp "$PROFILE_TOOL_DIR/.archmobile-app-profile.XXXXXX")"
cleanup_profile_installer() {
  [[ -z "$PROFILE_TOOL_TEMP" ]] || rm -f -- "$PROFILE_TOOL_TEMP"
}
trap cleanup_profile_installer EXIT
cat > "$PROFILE_TOOL_TEMP" <<'PROFILE'
#!/usr/bin/env bash
set -Eeuo pipefail
PROFILE_DIR="$HOME/.config/archmobile/apps"
profile_home="$(realpath -e -- "$HOME")" || { echo "Could not resolve HOME." >&2; exit 1; }
ensure_profile_dir() {
  local resolved
  resolved="$(realpath -m -- "$PROFILE_DIR")" || { echo "Could not resolve app-profile directory." >&2; exit 1; }
  case "$resolved" in
    "$profile_home"/*) ;;
    *) echo "App-profile data must remain inside HOME." >&2; exit 1 ;;
  esac
  [[ ! -L "$PROFILE_DIR" ]] || { echo "Refusing to use a symlinked app-profile directory." >&2; exit 1; }
  mkdir -p "$PROFILE_DIR"
}
ensure_profile_dir
valid_name() { [[ "$1" =~ ^[A-Za-z0-9][A-Za-z0-9_.-]{0,47}$ ]]; }
usage() {
  cat <<'USAGE'
Usage:
  archmobile-app-profile add NAME arm64|box64 /absolute/path/to/program [working-directory]
  archmobile-app-profile list
  archmobile-app-profile remove NAME
  archmobile-app-profile run NAME [program arguments...]
Profiles store a runtime, executable path and working directory.
Only native ARM64 and Box64 profiles are supported in this guest.
USAGE
}
case "${1:-}" in
  add)
    [[ $# -ge 4 && $# -le 5 ]] || { usage >&2; exit 2; }
    name="$2"; runtime="$3"; executable="$4"; workdir="${5:-}"
    valid_name "$name" || { echo "Invalid profile name." >&2; exit 2; }
    case "$runtime" in arm64|box64) ;; *) echo "Runtime must be arm64 or box64." >&2; exit 2 ;; esac
    [[ "$executable" == /* ]] || { echo "Executable path must be absolute." >&2; exit 2; }
    [[ -n "$workdir" ]] || workdir="$(dirname "$executable")"
    [[ "$workdir" == /* ]] || { echo "Working directory must be absolute." >&2; exit 2; }
    [[ "$executable" != *$'\n'* && "$workdir" != *$'\n'* ]] || { echo "Paths cannot contain newlines." >&2; exit 2; }
    profile="$PROFILE_DIR/$name.conf"
    [[ ! -e "$profile" && ! -L "$profile" ]] || { echo "Profile already exists or is a symlink; remove it before replacing." >&2; exit 1; }
    profile_temp="$(mktemp "$PROFILE_DIR/.${name}.XXXXXX")"
    if ! printf 'RUNTIME=%s\nEXECUTABLE=%s\nWORKDIR=%s\n' "$runtime" "$executable" "$workdir" > "$profile_temp"; then
      rm -f -- "$profile_temp"
      echo "Could not write the new application profile." >&2
      exit 1
    fi
    chmod 0600 "$profile_temp"
    if ! mv -f -- "$profile_temp" "$profile"; then
      rm -f -- "$profile_temp"
      echo "Could not publish the new application profile." >&2
      exit 1
    fi
    echo "Profile created: $name"
    ;;
  list)
    found=0
    for profile in "$PROFILE_DIR"/*.conf; do
      [[ -f "$profile" && ! -L "$profile" ]] || continue
      found=1
      printf '%s: ' "$(basename "$profile" .conf)"
      awk -F= '$1=="RUNTIME" {printf "%s ",$2} $1=="EXECUTABLE" {print $2}' "$profile"
    done
    (( found == 1 )) || echo "No application profiles yet."
    ;;
  remove)
    [[ $# -eq 2 ]] || { usage >&2; exit 2; }
    valid_name "$2" || { echo "Invalid profile name." >&2; exit 2; }
    rm -f -- "$PROFILE_DIR/$2.conf"
    echo "Profile removed: $2"
    ;;
  run)
    [[ $# -ge 2 ]] || { usage >&2; exit 2; }
    name="$2"
    valid_name "$name" || { echo "Invalid profile name." >&2; exit 2; }
    profile="$PROFILE_DIR/$name.conf"
    [[ -f "$profile" && ! -L "$profile" ]] || { echo "Profile not found or is a symlink: $name" >&2; exit 1; }
    runtime=""; executable=""; workdir=""
    while IFS='=' read -r key value; do
      case "$key" in RUNTIME) runtime="$value" ;; EXECUTABLE) executable="$value" ;; WORKDIR) workdir="$value" ;; esac
    done < "$profile"
    case "$runtime" in arm64|box64) ;; *) echo "Profile runtime is invalid." >&2; exit 1 ;; esac
    [[ "$executable" == /* && "$workdir" == /* && -x "$executable" && -d "$workdir" ]] || {
      echo "Profile executable or working directory is unavailable." >&2; exit 1
    }
    shift 2
    cd -- "$workdir"
    if [[ "$runtime" == box64 ]]; then
      command -v box64 >/dev/null 2>&1 || { echo "Box64 is not installed. Build it from Compatibility Center." >&2; exit 1; }
      exec box64 "$executable" "$@"
    fi
    exec "$executable" "$@"
    ;;
  *) usage >&2; exit 2 ;;
esac
PROFILE
chmod 0755 "$PROFILE_TOOL_TEMP"
mv -f -- "$PROFILE_TOOL_TEMP" "$PROFILE_TOOL"
PROFILE_TOOL_TEMP=""
trap - EXIT
echo "Per-app launch profiles installed."
echo "Examples:"
echo "  archmobile-app-profile add mytool arm64 /home/archmobile/apps/mytool"
echo "  archmobile-app-profile add oldtool box64 /home/archmobile/apps/oldtool"
echo "  archmobile-app-profile list"
echo "  archmobile-app-profile run mytool --help"
