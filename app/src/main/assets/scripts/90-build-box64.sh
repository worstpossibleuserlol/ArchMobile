#!/usr/bin/env bash
set -Eeuo pipefail

readonly BOX64_REPO="https://github.com/ptitSeb/box64.git"
readonly BOX64_COMMIT="691a8304aeee112e3038828939a55b8af534073b"
readonly SOURCE_PARENT="${HOME}/src"
readonly SOURCE_DIR="${SOURCE_PARENT}/box64"
readonly BUILD_PARENT="${HOME}/.cache/archmobile"
readonly BUILD_DIR="${BUILD_PARENT}/box64-build"

if [[ "$(uname -m)" != "aarch64" ]]; then
  echo "Build Box64 from the native Arch Linux ARM64 guest, not from the x86_64 profile." >&2
  exit 1
fi

command -v pacman >/dev/null 2>&1 || { echo "Run this inside Arch Linux ARM64." >&2; exit 1; }

if [[ -n "${ARCHMOBILE_BUILD_JOBS:-}" ]]; then
  jobs="$ARCHMOBILE_BUILD_JOBS"
  [[ "$jobs" =~ ^[1-4]$ ]] || { echo "ARCHMOBILE_BUILD_JOBS must be between 1 and 4." >&2; exit 1; }
else
  available_kb="$(awk '/MemAvailable:/ { print $2 }' /proc/meminfo 2>/dev/null || echo 0)"
  cores="$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 1)"
  [[ "$cores" =~ ^[0-9]+$ ]] || cores=1
  case "$available_kb" in
    ''|*[!0-9]*) jobs=1 ;;
    *) if (( available_kb >= 6291456 )); then jobs=4
       elif (( available_kb >= 3145728 )); then jobs=2
       else jobs=1
       fi ;;
  esac
  (( jobs > cores )) && jobs="$cores"
  (( jobs < 1 )) && jobs=1
fi
echo "[Box64] Selected $jobs build job(s) from available RAM and CPU cores."

# Keep the build checkout inside the Arch home directory. A symlinked src or
# box64 path could otherwise make this installer modify an unrelated location.
if [[ -L "$SOURCE_PARENT" ]]; then
  echo "Refusing to build through a symlinked source directory: $SOURCE_PARENT" >&2
  exit 1
fi
for managed_path in "$HOME/.cache" "$BUILD_PARENT" "$BUILD_DIR"; do
  if [[ -L "$managed_path" ]]; then
    echo "Refusing to build through a symlinked Box64 build path: $managed_path" >&2
    exit 1
  fi
done
mkdir -p "$SOURCE_PARENT" "$BUILD_PARENT"
home_real="$(realpath -e -- "$HOME")" || {
  echo "Could not resolve the Arch home directory." >&2
  exit 1
}
source_parent_real="$(realpath -e -- "$SOURCE_PARENT")" || {
  echo "Could not resolve the Box64 source directory." >&2
  exit 1
}
case "$source_parent_real" in
  "$home_real"/*) ;;
  *) echo "The Box64 source directory must remain inside the Arch home directory." >&2; exit 1 ;;
esac
build_parent_real="$(realpath -e -- "$BUILD_PARENT")" || {
  echo "Could not resolve the Box64 build directory." >&2
  exit 1
}
case "$build_parent_real" in
  "$home_real"/*) ;;
  *) echo "The Box64 build directory must remain inside the Arch home directory." >&2; exit 1 ;;
esac
if [[ -L "$SOURCE_DIR" ]]; then
  echo "Refusing to build through a symlinked Box64 checkout: $SOURCE_DIR" >&2
  exit 1
fi
if [[ -e "$SOURCE_DIR" && ! -d "$SOURCE_DIR/.git" ]]; then
  echo "Refusing to overwrite $SOURCE_DIR because it is not a Git checkout." >&2
  exit 1
fi
if [[ -L "$SOURCE_DIR/.git" ]]; then
  echo "Refusing to use a symlinked Git metadata directory: $SOURCE_DIR/.git" >&2
  exit 1
fi

echo "[Box64] Installing build tools in Arch Linux ARM64…"
pacman -Syu --needed --noconfirm base-devel cmake git

if [[ ! -d "$SOURCE_DIR/.git" ]]; then
  git clone --filter=blob:none --no-checkout "$BOX64_REPO" "$SOURCE_DIR"
fi

# git diff omits untracked files. Use the full porcelain status so stray files
# cannot be silently mixed into the pinned upstream checkout or overwritten.
# The legacy in-tree build/ directory is a generated CMake output folder;
# exclude it from source cleanliness checks while keeping all other untracked
# files visible. New builds use the separate managed cache directory below.
if [[ -n "$(git -C "$SOURCE_DIR" status --porcelain --untracked-files=all -- . ':(exclude)build' ':(exclude)build/**')" ]]; then
  echo "The Box64 source checkout contains local or untracked files. Commit or back them up before retrying." >&2
  exit 1
fi

echo "[Box64] Checking out the pinned upstream source revision…"
git -C "$SOURCE_DIR" fetch --depth=1 origin "$BOX64_COMMIT"
git -C "$SOURCE_DIR" checkout --detach FETCH_HEAD

echo "[Box64] Configuring the ARM64 PRoot build…"
cmake -S "$SOURCE_DIR" -B "$BUILD_DIR" \
  -DARM64=1 \
  -DCMAKE_C_COMPILER=gcc \
  -DBAD_SIGNAL=ON \
  -DCMAKE_BUILD_TYPE=RelWithDebInfo

echo "[Box64] Compiling with $jobs parallel job(s)…"
cmake --build "$BUILD_DIR" --parallel "$jobs"
cmake --install "$BUILD_DIR" --prefix /usr/local

command -v box64 >/dev/null 2>&1 || {
  echo "Box64 installation completed without a box64 executable on PATH." >&2
  exit 1
}

echo "Box64 is installed. Run supported x86_64 Linux programs explicitly with:"
echo "  box64 ./program"
echo "Automatic binfmt registration is not enabled in this rootless Android/PRoot setup."
