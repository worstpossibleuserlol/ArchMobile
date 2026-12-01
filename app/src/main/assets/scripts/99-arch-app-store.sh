#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail

readonly NAME=archmobile
readonly STATE="$PREFIX/var/lib/archmobile"
readonly ACTION="${ARCHMOBILE_ACTION:-list}"
readonly VALUE="${ARCHMOBILE_STORE_VALUE:-all}"

fail() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
note() { printf '%s\n' "$*"; }
guest() { proot-distro login "$NAME" -- /bin/bash -lc "$1"; }

command -v proot-distro >/dev/null 2>&1 || fail "PRoot-Distro is not available in Termux."
[[ -d "$PREFIX" ]] || fail "Termux prefix is not available."
[[ "$(guest 'uname -m' 2>/dev/null || true)" == "aarch64" ]] || fail "The installed Arch guest is not an ARM64 environment."

sessions() {
  proot-distro ps 2>/dev/null | awk -v n="$NAME" 'NR>1 && $2==n && $1~/^[0-9]+$/ {print $1}'
}
lock_for_package_changes() {
  mkdir -p "$STATE"
  exec 8>"$STATE/prepare.lock"
  flock -n 8 || fail "Runtime preparation or maintenance is active. Close it before changing packages."
  exec 9>"$STATE/session.lock"
  flock -n 9 || fail "An ArchMobile session is starting or running. Exit Linux before changing packages."
  [[ -z "$(sessions || true)" ]] || fail "An Arch Linux session is active. Exit the terminal or desktop before installing, removing or upgrading packages."
}

catalog() {
  cat <<'CATALOG'
office|LibreOffice|libreoffice-fresh|Office suite for documents, spreadsheets and presentations|package
graphics|GIMP|gimp|Raster image editor|package
graphics|Inkscape|inkscape|Vector graphics editor|package
graphics|Krita|krita|Digital painting and illustration|package
graphics|Blender|blender|3D creation suite; requires substantial memory and storage|package
media|VLC|vlc|Multimedia player and streaming framework|package
media|MPV|mpv|Lightweight multimedia player|package
media|Audacity|audacity|Audio recording and waveform editor|package
internet|Firefox|firefox|Web browser|package
internet|Chromium|chromium|Open-source web browser|package
development|Geany|geany|Lightweight graphical code editor|package
development|Neovim|neovim|Modal terminal text editor|package
development|GCC|gcc|GNU compiler collection|package
development|Python|python|Python programming language|package
development|Rust|rust|Rust compiler and toolchain|package
development|Node.js|nodejs|JavaScript runtime|package
development|Git|git|Distributed version control|package
files|Thunar|thunar|XFCE file manager|package
files|PCManFM|pcmanfm|Lightweight graphical file manager|package
files|Ark|ark|KDE archive manager|package
terminal|Alacritty|alacritty|GPU-accelerated terminal emulator; needs a working display|package
terminal|tmux|tmux|Terminal multiplexer and session manager|package
terminal|btop|btop|Resource monitor for CPU, memory, disks and processes|package
terminal|htop|htop|Interactive process viewer|package
terminal|Fastfetch|fastfetch|System information display|package
terminal|fzf|fzf|Command-line fuzzy finder|package
terminal|bat|bat|Syntax-highlighted cat replacement|package
terminal|nnn|nnn|Terminal file manager|package
terminal|Mesa Demos|mesa-demos|OpenGL demo programs and renderer verification tools|package
desktop|XFCE Desktop|xfce4|Lightweight desktop environment package group|group
desktop|LXQt Desktop|lxqt|Lightweight Qt desktop environment package group|group
desktop|MATE Desktop|mate|Traditional desktop environment package group|group
desktop|Xfce Terminal|xfce4-terminal|Terminal emulator for XFCE|package
fonts|Noto Fonts|noto-fonts|Unicode font family|package
fonts|DejaVu Fonts|ttf-dejavu|General-purpose font family|package
fonts|Liberation Fonts|ttf-liberation|Metric-compatible font family|package
fonts|Orca Screen Reader|orca|Screen reader for supported desktop accessibility stacks|package
office|AbiWord|abiword|Lightweight word processor|package
office|Gnumeric|gnumeric|Spreadsheet application|package
office|Evince|evince|Document and PDF viewer|package
graphics|Darktable|darktable|Photography workflow and RAW image editor|package
graphics|RawTherapee|rawtherapee|RAW photo processing|package
graphics|ImageMagick|imagemagick|Command-line image processing tools|package
graphics|Feh|feh|Lightweight image viewer|package
media|FFmpeg|ffmpeg|Audio and video conversion toolkit|package
media|OBS Studio|obs-studio|Screen recording and live streaming|package
media|HandBrake|handbrake|Video transcoder|package
internet|Thunderbird|thunderbird|Email and calendar client|package
internet|Transmission GTK|transmission-gtk|BitTorrent client|package
internet|FileZilla|filezilla|FTP, FTPS and SFTP client|package
internet|Aria2|aria2|Multi-protocol command-line downloader|package
development|CMake|cmake|Cross-platform build system|package
development|Clang|clang|LLVM C and C++ compiler|package
development|Go|go|Go programming language toolchain|package
development|OpenJDK|jdk-openjdk|Java development kit|package
development|Ruby|ruby|Ruby programming language|package
development|GDB|gdb|GNU debugger|package
development|Meson|meson|Build system for software projects|package
development|Ninja|ninja|Small fast build system|package
development|SQLite|sqlite|Embedded SQL database engine|package
files|Midnight Commander|mc|Dual-pane terminal file manager|package
files|Ranger|ranger|Console file manager with preview support|package
files|Yazi|yazi|Terminal file manager with asynchronous previews|package
files|Tree|tree|Directory tree listing tool|package
files|Rsync|rsync|File synchronization utility|package
files|Zip|zip|ZIP archive utility|package
files|Unzip|unzip|ZIP extraction utility|package
terminal|Zsh|zsh|Interactive shell with advanced completion|package
terminal|Fish|fish|Friendly interactive shell|package
terminal|Ripgrep|ripgrep|Fast recursive text search|package
terminal|fd|fd|Simple fast alternative to find|package
terminal|jq|jq|Command-line JSON processor|package
terminal|ncdu|ncdu|Interactive disk usage browser|package
terminal|GNU Screen|screen|Terminal multiplexer|package
fonts|Noto Emoji|noto-fonts-emoji|Color emoji font family|package
fonts|Noto CJK|noto-fonts-cjk|CJK font family|package
CATALOG
}

valid_package() { [[ "$1" =~ ^[A-Za-z0-9@._+-]{1,80}$ ]]; }
valid_query() { [[ "$1" =~ ^[A-Za-z0-9._+-]+([[:space:]][A-Za-z0-9._+-]+)*$ ]] && [[ ${#1} -le 64 ]]; }
field() {
  local value="$1"
  value="${value//$'\t'/ }"
  value="${value//$'\r'/ }"
  value="${value//$'\n'/ }"
  printf '%s' "$value"
}
package_type() {
  local target="$1" category name package description type
  while IFS='|' read -r category name package description type; do
    [[ "$package" == "$target" ]] && { printf '%s' "$type"; return 0; }
  done < <(catalog)
  printf 'package'
}
package_installed_version() {
  guest "pacman -Q '$1'" 2>/dev/null | awk 'NR==1 {print $2; exit}' || true
}
package_metadata() { guest "pacman -Si '$1'" 2>/dev/null || true; }
emit_package() {
  local category="$1" name="$2" package="$3" description="$4" type="$5"
  local info="" architecture="" version="" installed="" state="unavailable"
  if [[ "$type" == "group" ]]; then
    if guest "pacman -Sgq '$package'" >/dev/null 2>&1; then
      state="group-available"
      version="package group"
    fi
  else
    info="$(package_metadata "$package")"
    installed="$(package_installed_version "$package")"
    if [[ -n "$info" ]]; then
      architecture="$(awk -F':[[:space:]]*' '/^Architecture[[:space:]]*:/ {print $2; exit}' <<<"$info")"
      version="$(awk -F':[[:space:]]*' '/^Version[[:space:]]*:/ {print $2; exit}' <<<"$info")"
      description="$(awk -F':[[:space:]]*' '/^Description[[:space:]]*:/ {sub(/^[^:]*:[[:space:]]*/, ""); print; exit}' <<<"$info")"
      if [[ "$architecture" == "aarch64" || "$architecture" == "any" ]]; then
        state="available"
        [[ -n "$installed" ]] && state="installed"
      else
        state="unsupported"
      fi
    elif [[ -n "$installed" ]]; then
      state="installed-offline"
      version="$installed"
    fi
  fi
  [[ -n "$installed" && "$state" == "installed" ]] && version="$installed"
  printf 'APP\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
    "$(field "$category")" "$(field "$package")" "$(field "$name")" \
    "$(field "$state")" "$(field "$version")" "$(field "$description")" "$type"
}

list_catalog() {
  local wanted="$VALUE" category name package description type
  case "$wanted" in
    all|office|graphics|media|internet|development|files|terminal|desktop|fonts) ;;
    *) fail "Unknown App Store category." ;;
  esac
  note "Arch App Store · Arch Linux ARM64 repositories"
  while IFS='|' read -r category name package description type; do
    [[ "$wanted" == "all" || "$wanted" == "$category" ]] || continue
    emit_package "$category" "$name" "$package" "$description" "$type"
  done < <(catalog)
}

list_installed() {
  local category name package description type installed
  note "Installed applications from the Arch App Store catalogue"
  while IFS='|' read -r category name package description type; do
    [[ "$type" == "package" ]] || continue
    installed="$(package_installed_version "$package")"
    [[ -n "$installed" ]] || continue
    emit_package "$category" "$name" "$package" "$description" "$type"
  done < <(catalog)
}

search_repository() {
  local query="$VALUE" line package seen_count=0
  declare -A seen=()
  valid_query "$query" || fail "Search must contain 1–64 letters, numbers, dots, underscores, plus signs, hyphens or spaces."
  note "Searching configured Arch Linux ARM64 repositories for: $query"
  while IFS= read -r line; do
    if [[ "$line" =~ ^[^/]+/([A-Za-z0-9@._+-]+)[[:space:]]+ ]]; then
      package="${BASH_REMATCH[1]}"
      [[ -v "seen[$package]" ]] && continue
      seen["$package"]=1
      emit_package "repository-search" "$package" "$package" "Official repository search result" "package"
      seen_count=$((seen_count + 1))
      [[ "$seen_count" -ge 40 ]] && break
    fi
  done < <(guest "pacman -Ss '$query'" 2>/dev/null || true)
  [[ "$seen_count" -gt 0 ]] || note "No matching ARM64/architecture-independent packages were found in the current sync databases. Update Arch Linux and try again."
}

install_target() {
  local package="$VALUE" type info architecture group_members
  valid_package "$package" || fail "Invalid package target."
  type="$(package_type "$package")"
  if [[ "$type" == "group" ]]; then
    group_members="$(guest "pacman -Sgq '$package'" 2>/dev/null || true)"
    [[ -n "$group_members" ]] || fail "The desktop package group is not available in the current ARM64 repositories."
  else
    info="$(package_metadata "$package")"
    [[ -n "$info" ]] || fail "Package '$package' is not present in the current repository databases. Update the system and retry."
    architecture="$(awk -F':[[:space:]]*' '/^Architecture[[:space:]]*:/ {print $2; exit}' <<<"$info")"
    [[ "$architecture" == "aarch64" || "$architecture" == "any" ]] || fail "Package '$package' is not built for the ArchMobile ARM64 guest."
  fi
  lock_for_package_changes
  note "Starting a full system upgrade and installing $package. Review Pacman's package and dependency prompts before confirming."
  guest "pacman -Syu --needed '$package'"
}

remove_target() {
  local package="$VALUE" type
  valid_package "$package" || fail "Invalid package target."
  type="$(package_type "$package")"
  [[ "$type" != "group" ]] || fail "Desktop environment groups cannot be removed as a single package. Remove individual packages instead."
  guest "pacman -Q '$package'" >/dev/null 2>&1 || fail "Package '$package' is not installed."
  lock_for_package_changes
  note "Review Pacman's removal list carefully. The selected application and dependencies no longer required may be removed."
  guest "pacman -Rns '$package'"
}

case "$ACTION" in
  list) list_catalog ;;
  installed) list_installed ;;
  search) search_repository ;;
  install) install_target ;;
  remove) remove_target ;;
  upgrade)
    lock_for_package_changes
    note "Running a full Arch Linux system upgrade. This refreshes package databases and upgrades installed packages together."
    guest "pacman -Syu"
    ;;
  *)
    fail "Unknown Arch App Store action."
    ;;
esac
