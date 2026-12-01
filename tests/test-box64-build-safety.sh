#!/usr/bin/env bash
set -Eeuo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="$root/app/src/main/assets/scripts/90-build-box64.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

mkdir -p "$tmp/bin"
cat > "$tmp/bin/uname" <<'MOCK'
#!/usr/bin/env bash
if [[ "${1:-}" == "-m" ]]; then echo aarch64; else /usr/bin/uname "$@"; fi
MOCK
cat > "$tmp/bin/pacman" <<'MOCK'
#!/usr/bin/env bash
echo "$*" >> "$MOCK_PACMAN_LOG"
exit 0
MOCK
cat > "$tmp/bin/git" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
if [[ "${1:-}" == "-C" ]]; then
  shift 2
  case "${1:-}" in
    status)
      echo "status $*" >> "$MOCK_GIT_LOG"
      if [[ "${MOCK_GIT_STATUS:-clean}" == "untracked" ]]; then
        printf '?? local-notes.txt\n'
      fi
      ;;
    fetch)
      echo fetch >> "$MOCK_GIT_LOG"
      exit 9
      ;;
    checkout) exit 0 ;;
    diff) exit 0 ;;
    *) echo "unexpected git operation: $*" >&2; exit 8 ;;
  esac
elif [[ "${1:-}" == "clone" ]]; then
  echo clone >> "$MOCK_GIT_LOG"
  exit 9
else
  echo "unexpected git arguments: $*" >&2
  exit 7
fi
MOCK
chmod +x "$tmp/bin/"*
export PATH="$tmp/bin:$PATH"
export MOCK_GIT_LOG="$tmp/git.log" MOCK_PACMAN_LOG="$tmp/pacman.log"

# A symlinked ~/src must be rejected before package installation or git runs.
home_parent="$tmp/home-parent"
outside_parent="$tmp/outside-parent"
mkdir -p "$home_parent" "$outside_parent"
ln -s "$outside_parent" "$home_parent/src"
if HOME="$home_parent" bash "$script" > "$tmp/symlink-parent.log" 2>&1; then
  echo "Box64 builder unexpectedly accepted a symlinked ~/src" >&2
  exit 1
fi
grep -q 'symlinked source directory' "$tmp/symlink-parent.log"
[[ ! -s "$MOCK_PACMAN_LOG" && ! -s "$MOCK_GIT_LOG" ]]

# A symlinked checkout must also be rejected.
home_checkout="$tmp/home-checkout"
outside_checkout="$tmp/outside-checkout"
mkdir -p "$home_checkout/src" "$outside_checkout/.git"
ln -s "$outside_checkout" "$home_checkout/src/box64"
if HOME="$home_checkout" bash "$script" > "$tmp/symlink-checkout.log" 2>&1; then
  echo "Box64 builder unexpectedly accepted a symlinked checkout" >&2
  exit 1
fi
grep -q 'symlinked Box64 checkout' "$tmp/symlink-checkout.log"

# Untracked files are local work too: refuse before fetching or checking out upstream.
home_untracked="$tmp/home-untracked"
mkdir -p "$home_untracked/src/box64/.git"
printf 'keep me\n' > "$home_untracked/src/box64/local-notes.txt"
: > "$MOCK_PACMAN_LOG"
: > "$MOCK_GIT_LOG"
if HOME="$home_untracked" MOCK_GIT_STATUS=untracked bash "$script" > "$tmp/untracked.log" 2>&1; then
  echo "Box64 builder unexpectedly accepted untracked source files" >&2
  exit 1
fi
grep -q 'local or untracked files' "$tmp/untracked.log"
! grep -q '^fetch

# A clean checkout proceeds to the pinned fetch (the mock then stops before compilation).
home_clean="$tmp/home-clean"
mkdir -p "$home_clean/src/box64/.git" "$home_clean/src/box64/build"
printf 'generated\n' > "$home_clean/src/box64/build/CMakeCache.txt"
: > "$MOCK_GIT_LOG"
if HOME="$home_clean" MOCK_GIT_STATUS=clean bash "$script" > "$tmp/clean.log" 2>&1; then
  echo "Box64 builder test expected the mock fetch to stop the build" >&2
  exit 1
fi
grep -q '^fetch

echo "ArchMobile Box64 source-path and untracked-file safety tests passed."
 "$MOCK_GIT_LOG"
[[ -s "$home_untracked/src/box64/local-notes.txt" ]]

# A clean checkout proceeds to the pinned fetch (the mock then stops before compilation).
home_clean="$tmp/home-clean"
mkdir -p "$home_clean/src/box64/.git"
: > "$MOCK_GIT_LOG"
if HOME="$home_clean" MOCK_GIT_STATUS=clean bash "$script" > "$tmp/clean.log" 2>&1; then
  echo "Box64 builder test expected the mock fetch to stop the build" >&2
  exit 1
fi
grep -q '^fetch$' "$MOCK_GIT_LOG"
grep -q 'Checking out the pinned upstream source revision' "$tmp/clean.log"

echo "ArchMobile Box64 source-path and untracked-file safety tests passed."
 "$MOCK_GIT_LOG"
grep -Fq 'status --porcelain --untracked-files=all -- . :(exclude)build :(exclude)build/**' "$MOCK_GIT_LOG"
grep -q 'BUILD_DIR="${BUILD_PARENT}/box64-build"' "$script"
grep -q 'Checking out the pinned upstream source revision' "$tmp/clean.log"

echo "ArchMobile Box64 source-path and untracked-file safety tests passed."
 "$MOCK_GIT_LOG"
[[ -s "$home_untracked/src/box64/local-notes.txt" ]]

# A clean checkout proceeds to the pinned fetch (the mock then stops before compilation).
home_clean="$tmp/home-clean"
mkdir -p "$home_clean/src/box64/.git"
: > "$MOCK_GIT_LOG"
if HOME="$home_clean" MOCK_GIT_STATUS=clean bash "$script" > "$tmp/clean.log" 2>&1; then
  echo "Box64 builder test expected the mock fetch to stop the build" >&2
  exit 1
fi
grep -q '^fetch$' "$MOCK_GIT_LOG"
grep -q 'Checking out the pinned upstream source revision' "$tmp/clean.log"

echo "ArchMobile Box64 source-path and untracked-file safety tests passed."
