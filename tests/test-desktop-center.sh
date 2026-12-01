#!/usr/bin/env bash
set -Eeuo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="$root/app/src/main/assets/scripts/92-desktop-center.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

export HOME="$tmp/home"
mkdir -p "$HOME"
ARCHMOBILE_ACTION=dpi-120 bash "$script" > "$tmp/dpi.log"
cfg="$HOME/.config/archmobile/desktop.conf"
[[ -s "$cfg" ]]
grep -q '^DPI=120$' "$cfg"
[[ "$(stat -c %a "$cfg")" == 600 ]]

# A predictable legacy .tmp symlink must not be followed by the atomic writer.
outside_target="$tmp/outside-dpi-target"
ln -s "$outside_target" "$cfg.tmp"
ARCHMOBILE_ACTION=dpi-144 bash "$script" > "$tmp/dpi-144.log"
[[ ! -e "$outside_target" ]]
grep -q '^DPI=144escape_home="$tmp/escape-home"
outside_home="$tmp/outside-home"
mkdir -p "$escape_home" "$outside_home"
ln -s "$outside_home" "$escape_home/.config"
if HOME="$escape_home" ARCHMOBILE_ACTION=dpi-96 bash "$script" > "$tmp/escape.log" 2>&1; then
  echo "Desktop Center unexpectedly wrote through a symlinked settings parent" >&2
  exit 1
fi
[[ ! -e "$outside_home/archmobile/desktop.conf" ]]
grep -q 'must remain inside Termux HOME' "$tmp/escape.log"

# Clipboard setup must stop before guest writes when the Android companion is missing.
mkdir -p "$tmp/clipboard-bin"
cat > "$tmp/clipboard-bin/proot-distro" <<'MOCK'
#!/usr/bin/env bash
case "$1" in
  list) echo archmobile ;;
  login) echo "unexpected guest modification" >> "$PROOT_LOGIN_LOG"; exit 0 ;;
  *) exit 2 ;;
esac
MOCK
cat > "$tmp/clipboard-bin/pkg" <<'MOCK'
#!/usr/bin/env bash
exit 0
MOCK
cat > "$tmp/clipboard-bin/termux-clipboard-get" <<'MOCK'
#!/usr/bin/env bash
exit 0
MOCK
cat > "$tmp/clipboard-bin/termux-clipboard-set" <<'MOCK'
#!/usr/bin/env bash
exit 0
MOCK
cat > "$tmp/clipboard-bin/pm-missing" <<'MOCK'
#!/usr/bin/env bash
exit 1
MOCK
chmod +x "$tmp/clipboard-bin/"*
export PROOT_LOGIN_LOG="$tmp/proot-login.log"
if PATH="$tmp/clipboard-bin:/usr/bin:/bin" ARCHMOBILE_PM_BIN="$tmp/clipboard-bin/pm-missing" \
    ARCHMOBILE_ACTION=clipboard bash "$script" > "$tmp/clipboard-missing.log" 2>&1; then
  echo "Desktop Center unexpectedly installed clipboard wrappers without the Termux:API app" >&2
  exit 1
fi
grep -q 'Install the matching Termux:API Android companion app' "$tmp/clipboard-missing.log"
[[ ! -s "$PROOT_LOGIN_LOG" ]]

echo "ArchMobile Desktop Center settings and clipboard preflight tests passed."
 "$cfg"

ARCHMOBILE_ACTION=dpi-160 bash "$script" > "$tmp/dpi-160.log"
grep -q '^DPI=160escape_home="$tmp/escape-home"
outside_home="$tmp/outside-home"
mkdir -p "$escape_home" "$outside_home"
ln -s "$outside_home" "$escape_home/.config"
if HOME="$escape_home" ARCHMOBILE_ACTION=dpi-96 bash "$script" > "$tmp/escape.log" 2>&1; then
  echo "Desktop Center unexpectedly wrote through a symlinked settings parent" >&2
  exit 1
fi
[[ ! -e "$outside_home/archmobile/desktop.conf" ]]
grep -q 'must remain inside Termux HOME' "$tmp/escape.log"

# Clipboard setup must stop before guest writes when the Android companion is missing.
mkdir -p "$tmp/clipboard-bin"
cat > "$tmp/clipboard-bin/proot-distro" <<'MOCK'
#!/usr/bin/env bash
case "$1" in
  list) echo archmobile ;;
  login) echo "unexpected guest modification" >> "$PROOT_LOGIN_LOG"; exit 0 ;;
  *) exit 2 ;;
esac
MOCK
cat > "$tmp/clipboard-bin/pkg" <<'MOCK'
#!/usr/bin/env bash
exit 0
MOCK
cat > "$tmp/clipboard-bin/termux-clipboard-get" <<'MOCK'
#!/usr/bin/env bash
exit 0
MOCK
cat > "$tmp/clipboard-bin/termux-clipboard-set" <<'MOCK'
#!/usr/bin/env bash
exit 0
MOCK
cat > "$tmp/clipboard-bin/pm-missing" <<'MOCK'
#!/usr/bin/env bash
exit 1
MOCK
chmod +x "$tmp/clipboard-bin/"*
export PROOT_LOGIN_LOG="$tmp/proot-login.log"
if PATH="$tmp/clipboard-bin:/usr/bin:/bin" ARCHMOBILE_PM_BIN="$tmp/clipboard-bin/pm-missing" \
    ARCHMOBILE_ACTION=clipboard bash "$script" > "$tmp/clipboard-missing.log" 2>&1; then
  echo "Desktop Center unexpectedly installed clipboard wrappers without the Termux:API app" >&2
  exit 1
fi
grep -q 'Install the matching Termux:API Android companion app' "$tmp/clipboard-missing.log"
[[ ! -s "$PROOT_LOGIN_LOG" ]]

echo "ArchMobile Desktop Center settings and clipboard preflight tests passed."
 "$cfg"
if ARCHMOBILE_ACTION=dpi-201 bash "$script" > "$tmp/dpi-invalid.log" 2>&1; then
  echo "Desktop Center unexpectedly accepted DPI above 200" >&2
  exit 1
fi
grep -q 'between 72 and 200' "$tmp/dpi-invalid.log"
grep -q '^DPI=160escape_home="$tmp/escape-home"
outside_home="$tmp/outside-home"
mkdir -p "$escape_home" "$outside_home"
ln -s "$outside_home" "$escape_home/.config"
if HOME="$escape_home" ARCHMOBILE_ACTION=dpi-96 bash "$script" > "$tmp/escape.log" 2>&1; then
  echo "Desktop Center unexpectedly wrote through a symlinked settings parent" >&2
  exit 1
fi
[[ ! -e "$outside_home/archmobile/desktop.conf" ]]
grep -q 'must remain inside Termux HOME' "$tmp/escape.log"

# Clipboard setup must stop before guest writes when the Android companion is missing.
mkdir -p "$tmp/clipboard-bin"
cat > "$tmp/clipboard-bin/proot-distro" <<'MOCK'
#!/usr/bin/env bash
case "$1" in
  list) echo archmobile ;;
  login) echo "unexpected guest modification" >> "$PROOT_LOGIN_LOG"; exit 0 ;;
  *) exit 2 ;;
esac
MOCK
cat > "$tmp/clipboard-bin/pkg" <<'MOCK'
#!/usr/bin/env bash
exit 0
MOCK
cat > "$tmp/clipboard-bin/termux-clipboard-get" <<'MOCK'
#!/usr/bin/env bash
exit 0
MOCK
cat > "$tmp/clipboard-bin/termux-clipboard-set" <<'MOCK'
#!/usr/bin/env bash
exit 0
MOCK
cat > "$tmp/clipboard-bin/pm-missing" <<'MOCK'
#!/usr/bin/env bash
exit 1
MOCK
chmod +x "$tmp/clipboard-bin/"*
export PROOT_LOGIN_LOG="$tmp/proot-login.log"
if PATH="$tmp/clipboard-bin:/usr/bin:/bin" ARCHMOBILE_PM_BIN="$tmp/clipboard-bin/pm-missing" \
    ARCHMOBILE_ACTION=clipboard bash "$script" > "$tmp/clipboard-missing.log" 2>&1; then
  echo "Desktop Center unexpectedly installed clipboard wrappers without the Termux:API app" >&2
  exit 1
fi
grep -q 'Install the matching Termux:API Android companion app' "$tmp/clipboard-missing.log"
[[ ! -s "$PROOT_LOGIN_LOG" ]]

echo "ArchMobile Desktop Center settings and clipboard preflight tests passed."
 "$cfg"

# A settings parent that escapes HOME must be rejected before any writes.
escape_home="$tmp/escape-home"
outside_home="$tmp/outside-home"
mkdir -p "$escape_home" "$outside_home"
ln -s "$outside_home" "$escape_home/.config"
if HOME="$escape_home" ARCHMOBILE_ACTION=dpi-96 bash "$script" > "$tmp/escape.log" 2>&1; then
  echo "Desktop Center unexpectedly wrote through a symlinked settings parent" >&2
  exit 1
fi
[[ ! -e "$outside_home/archmobile/desktop.conf" ]]
grep -q 'must remain inside Termux HOME' "$tmp/escape.log"

# Clipboard setup must stop before guest writes when the Android companion is missing.
mkdir -p "$tmp/clipboard-bin"
cat > "$tmp/clipboard-bin/proot-distro" <<'MOCK'
#!/usr/bin/env bash
case "$1" in
  list) echo archmobile ;;
  login) echo "unexpected guest modification" >> "$PROOT_LOGIN_LOG"; exit 0 ;;
  *) exit 2 ;;
esac
MOCK
cat > "$tmp/clipboard-bin/pkg" <<'MOCK'
#!/usr/bin/env bash
exit 0
MOCK
cat > "$tmp/clipboard-bin/termux-clipboard-get" <<'MOCK'
#!/usr/bin/env bash
exit 0
MOCK
cat > "$tmp/clipboard-bin/termux-clipboard-set" <<'MOCK'
#!/usr/bin/env bash
exit 0
MOCK
cat > "$tmp/clipboard-bin/pm-missing" <<'MOCK'
#!/usr/bin/env bash
exit 1
MOCK
chmod +x "$tmp/clipboard-bin/"*
export PROOT_LOGIN_LOG="$tmp/proot-login.log"
if PATH="$tmp/clipboard-bin:/usr/bin:/bin" ARCHMOBILE_PM_BIN="$tmp/clipboard-bin/pm-missing" \
    ARCHMOBILE_ACTION=clipboard bash "$script" > "$tmp/clipboard-missing.log" 2>&1; then
  echo "Desktop Center unexpectedly installed clipboard wrappers without the Termux:API app" >&2
  exit 1
fi
grep -q 'Install the matching Termux:API Android companion app' "$tmp/clipboard-missing.log"
[[ ! -s "$PROOT_LOGIN_LOG" ]]

echo "ArchMobile Desktop Center settings and clipboard preflight tests passed."
