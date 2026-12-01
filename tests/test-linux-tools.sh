#!/usr/bin/env bash
set -Eeuo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="$root/app/src/main/assets/scripts/85-install-linux-tools.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/bin"
export MOCK_BIN="$tmp/bin" PACMAN_LOG="$tmp/pacman.log"
: > "$PACMAN_LOG"

cat > "$tmp/bin/uname" <<'MOCK'
#!/usr/bin/env bash
if [[ "${1:-}" == "-m" ]]; then
  echo aarch64
else
  /usr/bin/uname "$@"
fi
MOCK

cat > "$tmp/bin/pacman" <<'MOCK'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$PACMAN_LOG"
case "$1" in
  -Si)
    arch=aarch64
    [[ "${MOCK_UNSUPPORTED_PACKAGE:-}" != "${2:-}" ]] || arch=x86_64
    printf 'Name : %s\nArchitecture : %s\n' "$2" "$arch"
    ;;
  -Syu)
    for binary in nnn btop fastfetch fzf bat; do
      printf '#!/usr/bin/env bash\nexit 0\n' > "$MOCK_BIN/$binary"
      chmod +x "$MOCK_BIN/$binary"
    done
    echo "mock interactive transaction"
    ;;
  -Q) exit 1 ;;
  *) echo "unexpected pacman invocation: $*" >&2; exit 90 ;;
esac
MOCK
chmod +x "$tmp/bin/uname" "$tmp/bin/pacman"
export PATH="$tmp/bin:/usr/bin:/bin"

bash "$script" > "$tmp/install.log"
grep -Fq 'pacman -Syu --needed nnn btop fastfetch fzf bat' "$PACMAN_LOG"
! grep -Fq -- '--noconfirm' "$PACMAN_LOG"
for binary in nnn btop fastfetch fzf bat; do
  command -v "$binary" >/dev/null 2>&1 || {
    echo "The terminal toolkit did not install or expose $binary." >&2
    exit 1
  }
done

: > "$PACMAN_LOG"
if MOCK_UNSUPPORTED_PACKAGE=bat bash "$script" > "$tmp/unsupported.log" 2>&1; then
  echo "The toolkit unexpectedly accepted a package built only for x86_64." >&2
  exit 1
fi
grep -Fq "not ARM64-compatible" "$tmp/unsupported.log"
! grep -Fq ' -Syu ' "$PACMAN_LOG"

echo "ArchMobile terminal toolkit architecture and transaction tests passed."
