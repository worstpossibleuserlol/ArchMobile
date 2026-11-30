#!/usr/bin/env bash
set -Eeuo pipefail

readonly BOX64_REPO="https://github.com/ptitSeb/box64.git"
readonly BOX64_COMMIT="691a8304aeee112e3038828939a55b8af534073b"
readonly SOURCE_DIR="${HOME}/src/box64"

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

echo "[Box64] Installing build tools in Arch Linux ARM64…"
pacman -Syu --needed --noconfirm base-devel cmake git

mkdir -p "${HOME}/src"
if [[ -e "$SOURCE_DIR" && ! -d "$SOURCE_DIR/.git" ]]; then
  echo "Refusing to overwrite $SOURCE_DIR because it is not a Git checkout." >&2
  exit 1
fi

if [[ ! -d "$SOURCE_DIR/.git" ]]; then
  git clone --filter=blob:none --no-checkout "$BOX64_REPO" "$SOURCE_DIR"
fi

if ! git -C "$SOURCE_DIR" diff --quiet \
  || ! git -C "$SOURCE_DIR" diff --cached --quiet; then
  echo "The Box64 source checkout has local changes. Commit or back them up before retrying." >&2
  exit 1
fi

echo "[Box64] Checking out the pinned upstream source revision…"
git -C "$SOURCE_DIR" fetch --depth=1 origin "$BOX64_COMMIT"
git -C "$SOURCE_DIR" checkout --detach FETCH_HEAD

echo "[Box64] Configuring the ARM64 PRoot build…"
cmake -S "$SOURCE_DIR" -B "$SOURCE_DIR/build" \
  -DARM64=1 \
  -DCMAKE_C_COMPILER=gcc \
  -DBAD_SIGNAL=ON \
  -DCMAKE_BUILD_TYPE=RelWithDebInfo

echo "[Box64] Compiling with $jobs parallel job(s)…"
cmake --build "$SOURCE_DIR/build" --parallel "$jobs"
cmake --install "$SOURCE_DIR/build" --prefix /usr/local

command -v box64 >/dev/null 2>&1 || {
  echo "Box64 installation completed without a box64 executable on PATH." >&2
  exit 1
}

echo "Box64 is installed. Run supported x86_64 Linux programs explicitly with:"
echo "  box64 ./program"
echo "Automatic binfmt registration is not enabled in this rootless Android/PRoot setup."
