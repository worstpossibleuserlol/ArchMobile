#!/usr/bin/env bash
set -Eeuo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="$root/app/src/main/assets/scripts/97-workspace-checkpoints.sh"
tmp="$(mktemp -d)"
trap 'status=$?; if (( status != 0 )); then echo "Workspace test failed; captured logs:" >&2; while IFS= read -r file; do echo "--- $file" >&2; cat "$file" >&2; done < <(find "$tmp" -type f -name "*.log" -print 2>/dev/null); fi; rm -rf "$tmp"' EXIT
export HOME="$tmp/home" MOCK_TMUX_ACTIVE=0 MOCK_PLUGIN_LOG="$tmp/plugin.log"
export MOCK_RESTORE_MARKER="$tmp/restored"
mkdir -p "$HOME" "$tmp/bin"
printf 'user-option on\n' > "$HOME/.tmux.conf"

cat > "$tmp/bin/uname" <<'MOCK'
#!/usr/bin/env bash
if [[ "${1:-}" == "-m" ]]; then echo aarch64; else /usr/bin/uname "$@"; fi
MOCK

cat > "$tmp/bin/pacman" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
[[ "$1" == "-S" && "$*" == *"tmux git"* ]] || {
  echo "unexpected pacman invocation: $*" >&2
  exit 5
}
MOCK

cat > "$tmp/bin/git" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
if [[ "$1" == "clone" ]]; then
  url=""
  destination=""
  for item in "$@"; do
    case "$item" in
      https://github.com/tmux-plugins/*) url="$item" ;;
      /*/.local/share/archmobile/workspace-plugins/.clone-*) destination="$item" ;;
    esac
  done
  [[ -n "$url" && -n "$destination" ]]
  mkdir -p "$destination/scripts"
  printf '%s\n' "$url" > "$destination/.mock-origin"
  if [[ "$url" == *"tmux-resurrect.git" ]]; then
    printf '%s\n' "cff343cf9e81983d3da0c8562b01616f12e8d548" > "$destination/.mock-head"
    printf '#!/usr/bin/env bash\nmkdir -p "$HOME/.tmux/resurrect"\nprintf saved > "$HOME/.tmux/resurrect/last"\necho save >> "$MOCK_PLUGIN_LOG"\n' > "$destination/scripts/save.sh"
    printf '#!/usr/bin/env bash\nprintf restored > "$MOCK_RESTORE_MARKER"\necho restore >> "$MOCK_PLUGIN_LOG"\n' > "$destination/scripts/restore.sh"
    printf '#!/usr/bin/env bash\n' > "$destination/resurrect.tmux"
    chmod +x "$destination/scripts/save.sh" "$destination/scripts/restore.sh"
  else
    printf '%s\n' "0698e8f4b17d6454c71bf5212895ec055c578da0" > "$destination/.mock-head"
    printf '#!/usr/bin/env bash\n' > "$destination/continuum.tmux"
    printf '#!/usr/bin/env bash\n' > "$destination/scripts/continuum_save.sh"
  fi
elif [[ "$1" == "-C" ]]; then
  directory="$2"
  shift 2
  case "$1" in
    remote)
      [[ "$2" == "get-url" && "$3" == "origin" ]]
      cat "$directory/.mock-origin"
      ;;
    rev-parse)
      [[ "$2" == "HEAD" ]]
      cat "$directory/.mock-head"
      ;;
    checkout)
      commit="${@: -1}"
      printf '%s\n' "$commit" > "$directory/.mock-head"
      ;;
    *) echo "unexpected git command: $*" >&2; exit 7 ;;
  esac
else
  echo "unexpected git args: $*" >&2
  exit 8
fi
MOCK

cat > "$tmp/bin/tmux" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
case "$1" in
  has-session) [[ "${MOCK_TMUX_ACTIVE:-0}" == 1 ]] ;;
  source-file) [[ -s "$2" ]]; printf 'source-file\n' >> "$MOCK_PLUGIN_LOG" ;;
  list-sessions) echo archmobile ;;
  start-server|attach-session|new-session) exit 0 ;;
  show-option) echo 15 ;;
  *) echo "unexpected tmux command: $*" >&2; exit 9 ;;
esac
MOCK

chmod +x "$tmp/bin/uname" "$tmp/bin/pacman" "$tmp/bin/git" "$tmp/bin/tmux"
export PATH="$tmp/bin:$PATH"

ARCHMOBILE_ACTION=install bash "$script" > "$tmp/install.log"
grep -q 'ArchMobile Workspace Checkpoints' "$HOME/.tmux.conf"
grep -q 'user-option on' "$HOME/.tmux.conf"
[[ "$(grep -Fc 'source-file -q ~/.config/archmobile/workspace-checkpoints.conf' "$HOME/.tmux.conf")" == 1 ]]
grep -q "@continuum-save-interval '15'" "$HOME/.config/archmobile/workspace-checkpoints.conf"
grep -q "@resurrect-capture-pane-contents 'off'" "$HOME/.config/archmobile/workspace-checkpoints.conf"
[[ -x "$HOME/.local/bin/archmobile-workspace-launch" ]]
bash -n "$HOME/.local/bin/archmobile-workspace-launch"
grep -q 'TMUX_TMPDIR' "$HOME/.local/bin/archmobile-workspace-launch"

# Re-running install is idempotent and does not duplicate the source line.
ARCHMOBILE_ACTION=install bash "$script" > "$tmp/reinstall.log"
[[ "$(grep -Fc 'source-file -q ~/.config/archmobile/workspace-checkpoints.conf' "$HOME/.tmux.conf")" == 1 ]]

export MOCK_TMUX_ACTIVE=1
ARCHMOBILE_ACTION=status bash "$script" > "$tmp/status.log"
grep -q 'tmux-resurrect commit: cff343' "$tmp/status.log"
ARCHMOBILE_ACTION=save bash "$script" > "$tmp/save.log"
[[ -s "$HOME/.tmux/resurrect/last" ]]
[[ "$(cat "$HOME/.tmux/resurrect/last")" == saved ]]
grep -q '^save$' "$MOCK_PLUGIN_LOG"
ARCHMOBILE_ACTION=restore bash "$script" > "$tmp/restore.log"
[[ -s "$MOCK_RESTORE_MARKER" ]]
grep -q '^restore$' "$MOCK_PLUGIN_LOG"

ARCHMOBILE_ACTION=capture-on bash "$script" > "$tmp/capture-on.log"
grep -q "@resurrect-capture-pane-contents 'on'" "$HOME/.config/archmobile/workspace-checkpoints.conf"
ARCHMOBILE_ACTION=capture-off bash "$script" > "$tmp/capture-off.log"
grep -q "@resurrect-capture-pane-contents 'off'" "$HOME/.config/archmobile/workspace-checkpoints.conf"

export MOCK_TMUX_ACTIVE=0
if ARCHMOBILE_ACTION=save bash "$script" > "$tmp/no-session.log" 2>&1; then
  echo "workspace save unexpectedly succeeded without a tmux session" >&2
  exit 1
fi
grep -q 'No tmux workspace is running' "$tmp/no-session.log"
# Managed Workspace directories must not escape HOME through a symlinked parent.
escape_home="$tmp/escape-home"
outside_home="$tmp/outside-home"
mkdir -p "$escape_home" "$outside_home"
ln -s "$outside_home" "$escape_home/.config"
if HOME="$escape_home" ARCHMOBILE_ACTION=install bash "$script" > "$tmp/symlink-parent.log" 2>&1; then
  echo "Workspace installer unexpectedly followed a symlinked ~/.config parent" >&2
  exit 1
fi
[[ ! -e "$outside_home/archmobile" ]]
grep -q 'must resolve inside the Arch Linux home directory' "$tmp/symlink-parent.log"

echo "ArchMobile Workspace Checkpoint tests passed."
