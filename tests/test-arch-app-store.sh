#!/usr/bin/env bash
set -Eeuo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="$root/app/src/main/assets/scripts/99-arch-app-store.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin" "$tmp/termux"
export PREFIX="$tmp/termux"
export PACMAN_LOG="$tmp/pacman.log"
: > "$PACMAN_LOG"

cat > "$tmp/bin/uname" <<'MOCK'
#!/usr/bin/env bash
if [[ "${1:-}" == "-m" ]]; then
  echo aarch64
else
  /usr/bin/uname "$@"
fi
MOCK

cat > "$tmp/bin/proot-distro" <<'MOCK'
#!/usr/bin/env bash
if [[ "$1" == "ps" ]]; then
  echo "PID CONTAINER"
  exit 0
fi
if [[ "$1" == "login" && "$2" == "archmobile" ]]; then
  shift 5
  /bin/bash -c "$1"
  exit $?
fi
echo "unexpected proot-distro call: $*" >&2
exit 90
MOCK

cat > "$tmp/bin/pacman" <<'MOCK'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$PACMAN_LOG"
case "$1" in
  -Si)
    case "$2" in
      gimp|inkscape|firefox|krita)
        arch=aarch64
        ;;
      blender|only-x64)
        arch=x86_64
        ;;
      *)
        exit 1
        ;;
    esac
    cat <<INFO
Repository      : extra
Name            : $2
Version         : 1.2.3-1
Description     : Mock package description
Architecture    : $arch
INFO
    ;;
  -Q)
    if [[ "${2:-}" == "gimp" ]]; then
      echo "gimp 3.2.6-1"
    else
      exit 1
    fi
    ;;
  -Sgq)
    if [[ "${2:-}" == "xfce4" ]]; then
      printf 'xfce4-session\nxfce4-panel\n'
    else
      exit 1
    fi
    ;;
  -Ss)
    printf 'extra/firefox 1.2.3-1\n  Mock browser\n'
    printf 'extra/only-x64 1.0-1\n  Mock unsupported package\n'
    ;;
  -Syu|-Rns)
    echo "mock transaction accepted"
    ;;
  *)
    echo "unexpected pacman call: $*" >&2
    exit 90
    ;;
esac
MOCK

chmod +x "$tmp/bin/uname" "$tmp/bin/proot-distro" "$tmp/bin/pacman"
export PATH="$tmp/bin:$PATH"

ARCHMOBILE_ACTION=list ARCHMOBILE_STORE_VALUE=graphics bash "$script" > "$tmp/list.txt"
grep -Fq $'APP\tgraphics\tgimp\tGIMP\tinstalled\t3.2.6-1' "$tmp/list.txt"
grep -Fq $'APP\tgraphics\tblender\tBlender\tunsupported' "$tmp/list.txt"

ARCHMOBILE_ACTION=list ARCHMOBILE_STORE_VALUE=development bash "$script" > "$tmp/development.txt"
grep -Fq grep -Fq $'APP\tgraphics\tgimp\tGIMP\tinstalled' "$tmp/installed.txt"
! grep -Fq $'APP\tgraphics\tinkscape' "$tmp/installed.txt"

ARCHMOBILE_ACTION=search ARCHMOBILE_STORE_VALUE=firefox bash "$script" > "$tmp/search.txt"
grep -Fq $'APP\trepository-search\tfirefox\tfirefox\tavailable' "$tmp/search.txt"
grep -Fq $'APP\trepository-search\tonly-x64\tonly-x64\tunsupported' "$tmp/search.txt"

ARCHMOBILE_ACTION=install ARCHMOBILE_STORE_VALUE=gimp bash "$script" > "$tmp/install.txt"
grep -Fq -- '-Syu --needed gimp' "$PACMAN_LOG"
! grep -Eq -- '(^| )-Sy( |$)' "$PACMAN_LOG"

ARCHMOBILE_ACTION=remove ARCHMOBILE_STORE_VALUE=gimp bash "$script" > "$tmp/remove.txt"
grep -Fq -- '-Rns gimp' "$PACMAN_LOG"

if ARCHMOBILE_ACTION=install ARCHMOBILE_STORE_VALUE=blender bash "$script" > "$tmp/unsupported.txt" 2>&1; then
  echo "An x86_64-only package was unexpectedly installable." >&2
  exit 1
fi
if ARCHMOBILE_ACTION=install ARCHMOBILE_STORE_VALUE='gimp;touch /tmp/pwned' bash "$script" > "$tmp/invalid.txt" 2>&1; then
  echo "An invalid package argument was unexpectedly accepted." >&2
  exit 1
fi

ARCHMOBILE_ACTION=install ARCHMOBILE_STORE_VALUE=xfce4 bash "$script" > "$tmp/group.txt"
grep -Fq -- '-Syu --needed xfce4' "$PACMAN_LOG"

echo "Arch App Store architecture filtering and package transaction tests passed."
APP\tdevelopment\tcmake\tCMake' "$tmp/development.txt"
grep -Fq grep -Fq $'APP\tgraphics\tgimp\tGIMP\tinstalled' "$tmp/installed.txt"
! grep -Fq $'APP\tgraphics\tinkscape' "$tmp/installed.txt"

ARCHMOBILE_ACTION=search ARCHMOBILE_STORE_VALUE=firefox bash "$script" > "$tmp/search.txt"
grep -Fq $'APP\trepository-search\tfirefox\tfirefox\tavailable' "$tmp/search.txt"
grep -Fq $'APP\trepository-search\tonly-x64\tonly-x64\tunsupported' "$tmp/search.txt"

ARCHMOBILE_ACTION=install ARCHMOBILE_STORE_VALUE=gimp bash "$script" > "$tmp/install.txt"
grep -Fq -- '-Syu --needed gimp' "$PACMAN_LOG"
! grep -Eq -- '(^| )-Sy( |$)' "$PACMAN_LOG"

ARCHMOBILE_ACTION=remove ARCHMOBILE_STORE_VALUE=gimp bash "$script" > "$tmp/remove.txt"
grep -Fq -- '-Rns gimp' "$PACMAN_LOG"

if ARCHMOBILE_ACTION=install ARCHMOBILE_STORE_VALUE=blender bash "$script" > "$tmp/unsupported.txt" 2>&1; then
  echo "An x86_64-only package was unexpectedly installable." >&2
  exit 1
fi
if ARCHMOBILE_ACTION=install ARCHMOBILE_STORE_VALUE='gimp;touch /tmp/pwned' bash "$script" > "$tmp/invalid.txt" 2>&1; then
  echo "An invalid package argument was unexpectedly accepted." >&2
  exit 1
fi

ARCHMOBILE_ACTION=install ARCHMOBILE_STORE_VALUE=xfce4 bash "$script" > "$tmp/group.txt"
grep -Fq -- '-Syu --needed xfce4' "$PACMAN_LOG"

echo "Arch App Store architecture filtering and package transaction tests passed."
APP\tdevelopment\tgo\tGo' "$tmp/development.txt"
grep -Fq grep -Fq $'APP\tgraphics\tgimp\tGIMP\tinstalled' "$tmp/installed.txt"
! grep -Fq $'APP\tgraphics\tinkscape' "$tmp/installed.txt"

ARCHMOBILE_ACTION=search ARCHMOBILE_STORE_VALUE=firefox bash "$script" > "$tmp/search.txt"
grep -Fq $'APP\trepository-search\tfirefox\tfirefox\tavailable' "$tmp/search.txt"
grep -Fq $'APP\trepository-search\tonly-x64\tonly-x64\tunsupported' "$tmp/search.txt"

ARCHMOBILE_ACTION=install ARCHMOBILE_STORE_VALUE=gimp bash "$script" > "$tmp/install.txt"
grep -Fq -- '-Syu --needed gimp' "$PACMAN_LOG"
! grep -Eq -- '(^| )-Sy( |$)' "$PACMAN_LOG"

ARCHMOBILE_ACTION=remove ARCHMOBILE_STORE_VALUE=gimp bash "$script" > "$tmp/remove.txt"
grep -Fq -- '-Rns gimp' "$PACMAN_LOG"

if ARCHMOBILE_ACTION=install ARCHMOBILE_STORE_VALUE=blender bash "$script" > "$tmp/unsupported.txt" 2>&1; then
  echo "An x86_64-only package was unexpectedly installable." >&2
  exit 1
fi
if ARCHMOBILE_ACTION=install ARCHMOBILE_STORE_VALUE='gimp;touch /tmp/pwned' bash "$script" > "$tmp/invalid.txt" 2>&1; then
  echo "An invalid package argument was unexpectedly accepted." >&2
  exit 1
fi

ARCHMOBILE_ACTION=install ARCHMOBILE_STORE_VALUE=xfce4 bash "$script" > "$tmp/group.txt"
grep -Fq -- '-Syu --needed xfce4' "$PACMAN_LOG"

echo "Arch App Store architecture filtering and package transaction tests passed."
APP\tdevelopment\tclang\tClang' "$tmp/development.txt"

ARCHMOBILE_ACTION=list ARCHMOBILE_STORE_VALUE=media bash "$script" > "$tmp/media.txt"
grep -Fq grep -Fq $'APP\tgraphics\tgimp\tGIMP\tinstalled' "$tmp/installed.txt"
! grep -Fq $'APP\tgraphics\tinkscape' "$tmp/installed.txt"

ARCHMOBILE_ACTION=search ARCHMOBILE_STORE_VALUE=firefox bash "$script" > "$tmp/search.txt"
grep -Fq $'APP\trepository-search\tfirefox\tfirefox\tavailable' "$tmp/search.txt"
grep -Fq $'APP\trepository-search\tonly-x64\tonly-x64\tunsupported' "$tmp/search.txt"

ARCHMOBILE_ACTION=install ARCHMOBILE_STORE_VALUE=gimp bash "$script" > "$tmp/install.txt"
grep -Fq -- '-Syu --needed gimp' "$PACMAN_LOG"
! grep -Eq -- '(^| )-Sy( |$)' "$PACMAN_LOG"

ARCHMOBILE_ACTION=remove ARCHMOBILE_STORE_VALUE=gimp bash "$script" > "$tmp/remove.txt"
grep -Fq -- '-Rns gimp' "$PACMAN_LOG"

if ARCHMOBILE_ACTION=install ARCHMOBILE_STORE_VALUE=blender bash "$script" > "$tmp/unsupported.txt" 2>&1; then
  echo "An x86_64-only package was unexpectedly installable." >&2
  exit 1
fi
if ARCHMOBILE_ACTION=install ARCHMOBILE_STORE_VALUE='gimp;touch /tmp/pwned' bash "$script" > "$tmp/invalid.txt" 2>&1; then
  echo "An invalid package argument was unexpectedly accepted." >&2
  exit 1
fi

ARCHMOBILE_ACTION=install ARCHMOBILE_STORE_VALUE=xfce4 bash "$script" > "$tmp/group.txt"
grep -Fq -- '-Syu --needed xfce4' "$PACMAN_LOG"

echo "Arch App Store architecture filtering and package transaction tests passed."
APP\tmedia\tffmpeg\tFFmpeg' "$tmp/media.txt"
grep -Fq grep -Fq $'APP\tgraphics\tgimp\tGIMP\tinstalled' "$tmp/installed.txt"
! grep -Fq $'APP\tgraphics\tinkscape' "$tmp/installed.txt"

ARCHMOBILE_ACTION=search ARCHMOBILE_STORE_VALUE=firefox bash "$script" > "$tmp/search.txt"
grep -Fq $'APP\trepository-search\tfirefox\tfirefox\tavailable' "$tmp/search.txt"
grep -Fq $'APP\trepository-search\tonly-x64\tonly-x64\tunsupported' "$tmp/search.txt"

ARCHMOBILE_ACTION=install ARCHMOBILE_STORE_VALUE=gimp bash "$script" > "$tmp/install.txt"
grep -Fq -- '-Syu --needed gimp' "$PACMAN_LOG"
! grep -Eq -- '(^| )-Sy( |$)' "$PACMAN_LOG"

ARCHMOBILE_ACTION=remove ARCHMOBILE_STORE_VALUE=gimp bash "$script" > "$tmp/remove.txt"
grep -Fq -- '-Rns gimp' "$PACMAN_LOG"

if ARCHMOBILE_ACTION=install ARCHMOBILE_STORE_VALUE=blender bash "$script" > "$tmp/unsupported.txt" 2>&1; then
  echo "An x86_64-only package was unexpectedly installable." >&2
  exit 1
fi
if ARCHMOBILE_ACTION=install ARCHMOBILE_STORE_VALUE='gimp;touch /tmp/pwned' bash "$script" > "$tmp/invalid.txt" 2>&1; then
  echo "An invalid package argument was unexpectedly accepted." >&2
  exit 1
fi

ARCHMOBILE_ACTION=install ARCHMOBILE_STORE_VALUE=xfce4 bash "$script" > "$tmp/group.txt"
grep -Fq -- '-Syu --needed xfce4' "$PACMAN_LOG"

echo "Arch App Store architecture filtering and package transaction tests passed."
APP\tmedia\tobs-studio\tOBS Studio' "$tmp/media.txt"

ARCHMOBILE_ACTION=installed bash "$script" > "$tmp/installed.txt"
grep -Fq $'APP\tgraphics\tgimp\tGIMP\tinstalled' "$tmp/installed.txt"
! grep -Fq $'APP\tgraphics\tinkscape' "$tmp/installed.txt"

ARCHMOBILE_ACTION=search ARCHMOBILE_STORE_VALUE=firefox bash "$script" > "$tmp/search.txt"
grep -Fq $'APP\trepository-search\tfirefox\tfirefox\tavailable' "$tmp/search.txt"
grep -Fq $'APP\trepository-search\tonly-x64\tonly-x64\tunsupported' "$tmp/search.txt"

ARCHMOBILE_ACTION=install ARCHMOBILE_STORE_VALUE=gimp bash "$script" > "$tmp/install.txt"
grep -Fq -- '-Syu --needed gimp' "$PACMAN_LOG"
! grep -Eq -- '(^| )-Sy( |$)' "$PACMAN_LOG"

ARCHMOBILE_ACTION=remove ARCHMOBILE_STORE_VALUE=gimp bash "$script" > "$tmp/remove.txt"
grep -Fq -- '-Rns gimp' "$PACMAN_LOG"

if ARCHMOBILE_ACTION=install ARCHMOBILE_STORE_VALUE=blender bash "$script" > "$tmp/unsupported.txt" 2>&1; then
  echo "An x86_64-only package was unexpectedly installable." >&2
  exit 1
fi
if ARCHMOBILE_ACTION=install ARCHMOBILE_STORE_VALUE='gimp;touch /tmp/pwned' bash "$script" > "$tmp/invalid.txt" 2>&1; then
  echo "An invalid package argument was unexpectedly accepted." >&2
  exit 1
fi

ARCHMOBILE_ACTION=install ARCHMOBILE_STORE_VALUE=xfce4 bash "$script" > "$tmp/group.txt"
grep -Fq -- '-Syu --needed xfce4' "$PACMAN_LOG"

echo "Arch App Store architecture filtering and package transaction tests passed."
