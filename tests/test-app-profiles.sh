#!/usr/bin/env bash
set -Eeuo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
installer="$root/app/src/main/assets/scripts/95-install-app-profiles.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export HOME="$tmp/home" ARCHMOBILE_APP_PROFILE_BIN_DIR="$tmp/tool-bin"
mkdir -p "$HOME" "$tmp/bin"

cat > "$tmp/bin/uname" <<'MOCK'
#!/usr/bin/env bash
if [[ "${1:-}" == "-m" ]]; then echo aarch64; else /usr/bin/uname "$@"; fi
MOCK
cat > "$tmp/bin/pacman" <<'MOCK'
#!/usr/bin/env bash
exit 0
MOCK
chmod +x "$tmp/bin/uname" "$tmp/bin/pacman"
export PATH="$tmp/bin:$PATH"

# Installer writes a complete helper atomically in the test-only tool directory.
bash "$installer" > "$tmp/install.log"
tool="$ARCHMOBILE_APP_PROFILE_BIN_DIR/archmobile-app-profile"
[[ -x "$tool" ]]

cat > "$tmp/my-app" <<'APP'
#!/usr/bin/env bash
printf 'profile-ran:%s\n' "${1:-}"
APP
chmod +x "$tmp/my-app"

# A normal profile can be added, listed and launched.
"$tool" add sample arm64 "$tmp/my-app" "$tmp"
profile_dir="$HOME/.config/archmobile/apps"
profile="$profile_dir/sample.conf"
[[ -f "$profile" && ! -L "$profile" ]]
[[ "$(stat -c %a "$profile")" == 600 ]]
! find "$profile_dir" -maxdepth 1 -type f -name '.sample.*' | grep -q .
"$tool" run sample hello > "$tmp/run.log"
grep -q '^profile-ran:hello$' "$tmp/run.log"
"$tool" list > "$tmp/list.log"
grep -q 'sample: arm64' "$tmp/list.log"

# A dangling profile symlink must not be followed by add.
profile_dir="$HOME/.config/archmobile/apps"
dangling_target="$tmp/dangling-profile-target"
ln -s "$dangling_target" "$profile_dir/ghost.conf"
if "$tool" add ghost arm64 "$tmp/my-app" "$tmp" > "$tmp/dangling.log" 2>&1; then
  echo "App profile add unexpectedly accepted a dangling symlink" >&2
  exit 1
fi
[[ ! -e "$dangling_target" ]]
grep -q 'already exists or is a symlink' "$tmp/dangling.log"

# A profile symlink must not be read and executed.
external_profile="$tmp/external-profile.conf"
printf 'RUNTIME=arm64\nEXECUTABLE=%s\nWORKDIR=%s\n' "$tmp/my-app" "$tmp" > "$external_profile"
ln -s "$external_profile" "$profile_dir/external.conf"
if "$tool" run external > "$tmp/external.log" 2>&1; then
  echo "App profile run unexpectedly accepted a symlinked profile" >&2
  exit 1
fi
grep -q 'Profile not found or is a symlink' "$tmp/external.log"

# A symlinked parent directory escaping HOME must be rejected before profile writes.
escape_home="$tmp/escape-home"
outside_home="$tmp/outside-home"
mkdir -p "$escape_home" "$outside_home"
ln -s "$outside_home" "$escape_home/.config"
if HOME="$escape_home" "$tool" add escaped arm64 "$tmp/my-app" "$tmp" > "$tmp/escape.log" 2>&1; then
  echo "App profile tool unexpectedly followed a symlinked HOME config parent" >&2
  exit 1
fi
[[ ! -e "$outside_home/archmobile/apps/escaped.conf" ]]
grep -q 'must remain inside HOME' "$tmp/escape.log"

echo "ArchMobile per-app profile safety tests passed."
