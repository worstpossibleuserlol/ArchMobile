#!/usr/bin/env bash
set -Eeuo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="$root/app/src/main/assets/scripts/102-linux-workspace.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export PREFIX="$tmp/prefix" HOME="$tmp/home" PACMAN_LOG="$tmp/pacman.log"
mkdir -p "$PREFIX" "$HOME/storage/shared" "$tmp/bin"
: > "$PACMAN_LOG"
cat > "$tmp/bin/proot-distro" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
case "${1:-}" in
  list) echo archmobile ;;
  ps) echo 'PID NAME' ;;
  login)
    while [[ $# -gt 0 && "$1" != "--" ]]; do shift; done
    [[ $# -gt 0 ]] && shift
    if [[ "${1:-}" == env ]]; then shift; fi
    if [[ "${1:-}" == ARCHMOBILE_SHARED_AVAILABLE=* ]]; then export "$1"; shift; fi
    if [[ "${1:-}" == /bin/bash && "${2:-}" == -lc ]]; then shift 2; /bin/bash -c "${1:-}"
    else echo "unexpected login command: $*" >&2; exit 90; fi
    ;;
  *) echo "unexpected proot-distro args: $*" >&2; exit 91 ;;
esac
MOCK
cat > "$tmp/bin/uname" <<'MOCK'
#!/usr/bin/env bash
[[ "${1:-}" == -m ]] && { echo aarch64; exit 0; }
exec /usr/bin/uname "$@"
MOCK
cat > "$tmp/bin/pacman" <<'MOCK'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$PACMAN_LOG"
case "${1:-}" in
  -Si)
    arch=aarch64
    [[ "${MOCK_UNSUPPORTED_PACKAGE:-}" != "${2:-}" ]] || arch=x86_64
    printf 'Name : %s\nArchitecture : %s\n' "$2" "$arch"
    ;;
  -Syu) echo "interactive package transaction" ;;
  -Q) printf '%s 1.0-1\n' "${@:2}" ;;
  *) echo "unexpected pacman: $*" >&2; exit 92 ;;
esac
MOCK
for app in thunar mousepad firefox xarchiver xfce4-taskmanager; do
  printf '#!/usr/bin/env bash\nexit 0\n' > "$tmp/bin/$app"
done
chmod +x "$tmp/bin/"*
export PATH="$tmp/bin:/usr/bin:/bin"
ARCHMOBILE_ACTION=setup bash "$script" > "$tmp/setup.log"
for folder in Desktop Documents Downloads Music Pictures Videos Projects; do [[ -d "$HOME/$folder" ]]; done
[[ -L "$HOME/Shared files" && "$(readlink "$HOME/Shared files")" == /mnt/shared ]]
for id in files editor browser archive monitor shared; do [[ -f "$HOME/Desktop/ArchMobile-$id.desktop" ]]; done
printf '[Desktop Entry]\nName=Personal\n' > "$HOME/Desktop/Personal.desktop"
printf '[Desktop Entry]\nX-ArchMobile-Managed=true\n' > "$HOME/Desktop/ArchMobile-old.desktop"
ARCHMOBILE_ACTION=status bash "$script" > "$tmp/status.log"
grep -Fq 'Android shared files: connected' "$tmp/status.log"
ARCHMOBILE_ACTION=reset bash "$script" > "$tmp/reset.log"
[[ -f "$HOME/Desktop/Personal.desktop" ]]
[[ ! -e "$HOME/Desktop/ArchMobile-files.desktop" ]]
[[ ! -e "$HOME/Desktop/ArchMobile-old.desktop" ]]
[[ ! -L "$HOME/Shared files" ]]
[[ -d "$HOME/Projects" ]]
: > "$PACMAN_LOG"
ARCHMOBILE_ACTION=install-cli bash "$script" > "$tmp/cli.log"
grep -Fq -- '-Syu --needed git man-db man-pages bash-completion less tree zip unzip rsync jq ripgrep fd htop' "$PACMAN_LOG"
! grep -Fq -- '--noconfirm' "$PACMAN_LOG"
: > "$PACMAN_LOG"
if MOCK_UNSUPPORTED_PACKAGE=git ARCHMOBILE_ACTION=install-cli bash "$script" > "$tmp/bad.log" 2>&1; then
  echo "The installer unexpectedly accepted a non-ARM64 package." >&2
  exit 1
fi
grep -Fq 'not ARM64-compatible' "$tmp/bad.log"
! grep -Eq '^-Syu ' "$PACMAN_LOG"
echo "ArchMobile Linux Workspace tests passed."
