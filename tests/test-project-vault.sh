#!/usr/bin/env bash
set -Eeuo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="$root/app/src/main/assets/scripts/98-project-vault.sh"
tmp="$(mktemp -d)"
trap 'status=$?; if (( status != 0 )); then echo "Project Vault test failed; captured logs:" >&2; while IFS= read -r file; do echo "--- $file" >&2; cat "$file" >&2; done < <(find "$tmp" -type f -name "*.log" -print 2>/dev/null); echo "files:" >&2; find "$tmp" -maxdepth 6 -type f -print >&2; echo "restic log:" >&2; cat "$MOCK_RESTIC_LOG" 2>/dev/null || true; fi; rm -rf "$tmp"' EXIT
export HOME="$tmp/home" TMPDIR="$tmp/tmp"
export ARCHMOBILE_PROJECT_VAULT_RESTIC_BIN="$tmp/bin/restic-installed"
export MOCK_RESTIC_LOG="$tmp/restic.log"
mkdir -p "$HOME" "$tmp/bin" "$tmp/tmp"

cat > "$tmp/bin/uname" <<'MOCK'
#!/usr/bin/env bash
if [[ "${1:-}" == "-m" ]]; then echo aarch64; else /usr/bin/uname "$@"; fi
MOCK
cat > "$tmp/bin/pacman" <<'MOCK'
#!/usr/bin/env bash
exit 0
MOCK
cat > "$tmp/bin/curl" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
out=""
while (($#)); do
  if [[ "$1" == "--output" ]]; then out="$2"; shift 2; else shift; fi
done
[[ -n "$out" ]]
cat > "$out" <<'RESTIC'
#!/usr/bin/env bash
set -Eeuo pipefail
case "$1" in
  version) echo "restic 0.20.0 mock" ;;
  init)
    mkdir -p "$RESTIC_REPOSITORY"
    printf 'mock repository config\n' > "$RESTIC_REPOSITORY/config"
    echo init >> "$MOCK_RESTIC_LOG"
    ;;
  backup) echo "backup $*" >> "$MOCK_RESTIC_LOG" ;;
  snapshots)
    echo "ID        Time                 Host       Tags"
    echo "deadbeef  2026-11-30 10:00:00  archmobile  archmobile-project-vault"
    ;;
  restore)
    shift
    snapshot="$1"
    shift
    target=""
    include=""
    while (($#)); do
      case "$1" in
        --target) target="$2"; shift 2 ;;
        --include) include="$2"; shift 2 ;;
        *) shift ;;
      esac
    done
    [[ "$snapshot" =~ ^[0-9a-f]+$ || "$snapshot" == latest ]]
    [[ -n "$target" && -n "$include" ]]
    mkdir -p "$(dirname "$target$include")"
    printf 'restored-from-vault\n' > "$target$include"
    echo restore >> "$MOCK_RESTIC_LOG"
    ;;
  check) echo check >> "$MOCK_RESTIC_LOG" ;;
  forget) echo "forget $*" >> "$MOCK_RESTIC_LOG" ;;
  *) echo "unexpected restic action: $*" >&2; exit 9 ;;
esac
RESTIC
MOCK
cat > "$tmp/bin/bzip2" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
[[ "$1" == "-dc" ]]
cat "$2"
MOCK
cat > "$tmp/bin/sha256sum" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
read -r digest file
[[ "$digest" == "1188daded239bccb5952a01d2ad33e77a0d3dc34f9d9fc1e7fdda618d44938ef" ]]
[[ -s "$file" ]]
echo "$file: OK"
MOCK
cat > "$tmp/bin/tmux" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
case "$3" in
  has-session) exit 1 ;;
  new-session) echo "$*" >> "$MOCK_RESTIC_LOG" ;;
  *) echo "unexpected tmux call: $*" >&2; exit 7 ;;
esac
MOCK
chmod +x "$tmp/bin/"*
export PATH="$tmp/bin:$PATH"

# Install the pinned ARM64 release and create secure default configuration.
ARCHMOBILE_ACTION=install bash "$script" > "$tmp/install.log"
"$ARCHMOBILE_PROJECT_VAULT_RESTIC_BIN" version | grep -q 'restic 0.20.0'
[[ -x "$HOME/.local/bin/archmobile-project-vault-scheduler" ]]
bash -n "$HOME/.local/bin/archmobile-project-vault-scheduler"
[[ -s "$HOME/.config/archmobile/project-vault/excludes.txt" ]]

# Initialize an encrypted repo through the same interactive input path used by Termux.
printf 'vault-test-password-123\nvault-test-password-123\n' > "$tmp/password-input"
ARCHMOBILE_PROJECT_VAULT_INPUT_FILE="$tmp/password-input" ARCHMOBILE_ACTION=init bash "$script" > "$tmp/init.log" 2>&1
[[ -s "$HOME/.config/archmobile/project-vault/password" ]]
[[ "$(stat -c %a "$HOME/.config/archmobile/project-vault/password")" == 600 ]]
[[ -s "$HOME/ArchMobileProjectVault/repository/config" ]]
grep -q '^init$' "$MOCK_RESTIC_LOG"

# Source selection accepts paths with spaces and rejects paths outside the home.
mkdir -p "$HOME/Projects/Example App"
printf 'original-file\n' > "$HOME/Projects/Example App/notes.txt"
printf '%s\n' '~/Projects/Example App' > "$tmp/source-input"
ARCHMOBILE_PROJECT_VAULT_INPUT_FILE="$tmp/source-input" ARCHMOBILE_ACTION=add-source bash "$script" > "$tmp/add.log" 2>&1
grep -Fqx "$HOME/Projects/Example App" "$HOME/.config/archmobile/project-vault/sources.list"
printf '/tmp\n' > "$tmp/outside-input"
if ARCHMOBILE_PROJECT_VAULT_INPUT_FILE="$tmp/outside-input" ARCHMOBILE_ACTION=add-source bash "$script" > "$tmp/outside.log" 2>&1; then
  echo "Project Vault accepted a source outside the Arch home" >&2
  exit 1
fi
grep -Fqx "$HOME/Projects/Example App" "$HOME/.config/archmobile/project-vault/sources.list"

# Backup and snapshot listing use the configured source list and exclude file.
ARCHMOBILE_ACTION=backup bash "$script" > "$tmp/backup.log"
grep -q '^backup ' "$MOCK_RESTIC_LOG"
ARCHMOBILE_ACTION=snapshots bash "$script" > "$tmp/snapshots.log"
grep -q 'deadbeef' "$tmp/snapshots.log"

# Restore is staged separately and must not overwrite the existing file.
printf 'deadbeef\n~/Projects/Example App/notes.txt\n' > "$tmp/restore-input"
ARCHMOBILE_PROJECT_VAULT_INPUT_FILE="$tmp/restore-input" ARCHMOBILE_ACTION=restore bash "$script" > "$tmp/restore.log" 2>&1
grep -q 'will not be overwritten' "$tmp/restore.log" || grep -q 'original project will not be overwritten' "$tmp/restore.log"
grep -q '^original-file$' "$HOME/Projects/Example App/notes.txt"
grep -Fq "Restored data is staged at: $HOME/ArchMobileProjectVault/Restores/" "$tmp/restore.log"
restored="$(find "$HOME/ArchMobileProjectVault/Restores" -type f -name notes.txt -print -quit)"
[[ -n "$restored" ]]
grep -q '^restored-from-vault$' "$restored"

# Repository verification, scheduler creation, and disabling are all checked.
ARCHMOBILE_ACTION=check bash "$script" > "$tmp/check.log"
grep -q '^check[[ -f "$HOME/.config/archmobile/project-vault/auto-enabled" ]]
[[ -x "$HOME/.local/bin/archmobile-project-vault-scheduler" ]]
grep -q 'Automatic snapshots are enabled every 30 minutes' "$tmp/auto-on.log"
grep -q 'starts with the next ArchMobile terminal or desktop session' "$tmp/auto-on.log"
grep -q 'readonly RESTORE_INTERVAL=1800' "$script"
ARCHMOBILE_ACTION=auto-off bash "$script" > "$tmp/auto-off.log"
flock -n "$HOME/.config/archmobile/project-vault/backup.lock" -c true
[[ ! -e "$HOME/.config/archmobile/project-vault/auto-enabled" ]]

# Backups are rejected when the configured source list is empty.
: > "$HOME/.config/archmobile/project-vault/sources.list"
if ARCHMOBILE_ACTION=backup bash "$script" > "$tmp/no-sources.log" 2>&1; then
  echo "Project Vault unexpectedly created a snapshot with no source folders" >&2
  exit 1
fi
grep -q 'No project folders are configured' "$tmp/no-sources.log"

# Broken configuration symlinks must be rejected before any redirection can create their targets.
for managed_file in sources.list excludes.txt; do
  symlink_home="$tmp/symlink-$managed_file"
  symlink_config="$symlink_home/.config/archmobile/project-vault"
  outside_target="$tmp/outside-$managed_file"
  mkdir -p "$symlink_config"
  ln -s "$outside_target" "$symlink_config/$managed_file"
  if HOME="$symlink_home" ARCHMOBILE_ACTION=status bash "$script" > "$tmp/symlink-$managed_file.log" 2>&1; then
    echo "Project Vault unexpectedly accepted a broken symlink for $managed_file" >&2
    exit 1
  fi
  [[ ! -e "$outside_target" ]]
  grep -q "must not be a symlink: $symlink_config/$managed_file" "$tmp/symlink-$managed_file.log"
done

# Managed directories must not escape HOME through a symlinked parent such as ~/.config.
symlink_parent_home="$tmp/symlink-parent-home"
outside_config="$tmp/outside-config"
mkdir -p "$symlink_parent_home" "$outside_config"
ln -s "$outside_config" "$symlink_parent_home/.config"
if HOME="$symlink_parent_home" ARCHMOBILE_ACTION=status bash "$script" > "$tmp/symlink-parent.log" 2>&1; then
  echo "Project Vault unexpectedly followed a symlinked ~/.config parent" >&2
  exit 1
fi
[[ ! -e "$outside_config/archmobile/project-vault/sources.list" ]]
grep -q 'must resolve inside the Arch Linux home directory' "$tmp/symlink-parent.log"

echo "ArchMobile Project Vault tests passed."
 "$MOCK_RESTIC_LOG"

# Retention pruning is an explicit, locked action with a bounded keep policy.
ARCHMOBILE_ACTION=prune bash "$script" > "$tmp/prune.log"
grep -q '^forget forget --keep-daily 7 --keep-weekly 4 --keep-monthly 3 --prune[[ -f "$HOME/.config/archmobile/project-vault/auto-enabled" ]]
[[ -x "$HOME/.local/bin/archmobile-project-vault-scheduler" ]]
grep -q 'Automatic snapshots are enabled every 30 minutes' "$tmp/auto-on.log"
grep -q 'starts with the next ArchMobile terminal or desktop session' "$tmp/auto-on.log"
grep -q 'readonly RESTORE_INTERVAL=1800' "$script"
ARCHMOBILE_ACTION=auto-off bash "$script" > "$tmp/auto-off.log"
flock -n "$HOME/.config/archmobile/project-vault/backup.lock" -c true
[[ ! -e "$HOME/.config/archmobile/project-vault/auto-enabled" ]]

# Backups are rejected when the configured source list is empty.
: > "$HOME/.config/archmobile/project-vault/sources.list"
if ARCHMOBILE_ACTION=backup bash "$script" > "$tmp/no-sources.log" 2>&1; then
  echo "Project Vault unexpectedly created a snapshot with no source folders" >&2
  exit 1
fi
grep -q 'No project folders are configured' "$tmp/no-sources.log"

# Broken configuration symlinks must be rejected before any redirection can create their targets.
for managed_file in sources.list excludes.txt; do
  symlink_home="$tmp/symlink-$managed_file"
  symlink_config="$symlink_home/.config/archmobile/project-vault"
  outside_target="$tmp/outside-$managed_file"
  mkdir -p "$symlink_config"
  ln -s "$outside_target" "$symlink_config/$managed_file"
  if HOME="$symlink_home" ARCHMOBILE_ACTION=status bash "$script" > "$tmp/symlink-$managed_file.log" 2>&1; then
    echo "Project Vault unexpectedly accepted a broken symlink for $managed_file" >&2
    exit 1
  fi
  [[ ! -e "$outside_target" ]]
  grep -q "must not be a symlink: $symlink_config/$managed_file" "$tmp/symlink-$managed_file.log"
done

# Managed directories must not escape HOME through a symlinked parent such as ~/.config.
symlink_parent_home="$tmp/symlink-parent-home"
outside_config="$tmp/outside-config"
mkdir -p "$symlink_parent_home" "$outside_config"
ln -s "$outside_config" "$symlink_parent_home/.config"
if HOME="$symlink_parent_home" ARCHMOBILE_ACTION=status bash "$script" > "$tmp/symlink-parent.log" 2>&1; then
  echo "Project Vault unexpectedly followed a symlinked ~/.config parent" >&2
  exit 1
fi
[[ ! -e "$outside_config/archmobile/project-vault/sources.list" ]]
grep -q 'must resolve inside the Arch Linux home directory' "$tmp/symlink-parent.log"

echo "ArchMobile Project Vault tests passed."
 "$MOCK_RESTIC_LOG"
grep -q 'Retention completed' "$tmp/prune.log"
exec 7>"$HOME/.config/archmobile/project-vault/backup.lock"
flock -n 7
if ARCHMOBILE_ACTION=prune bash "$script" > "$tmp/prune-locked.log" 2>&1; then
  echo "Project Vault unexpectedly pruned while another backup held the lock" >&2
  exit 1
fi
grep -q 'backup or prune operation is already running' "$tmp/prune-locked.log"
exec 7>&-

ARCHMOBILE_ACTION=auto-on bash "$script" > "$tmp/auto-on.log"
[[ -f "$HOME/.config/archmobile/project-vault/auto-enabled" ]]
[[ -x "$HOME/.local/bin/archmobile-project-vault-scheduler" ]]
grep -q 'Automatic snapshots are enabled every 30 minutes' "$tmp/auto-on.log"
grep -q 'starts with the next ArchMobile terminal or desktop session' "$tmp/auto-on.log"
grep -q 'readonly RESTORE_INTERVAL=1800' "$script"
ARCHMOBILE_ACTION=auto-off bash "$script" > "$tmp/auto-off.log"
flock -n "$HOME/.config/archmobile/project-vault/backup.lock" -c true
[[ ! -e "$HOME/.config/archmobile/project-vault/auto-enabled" ]]

# Backups are rejected when the configured source list is empty.
: > "$HOME/.config/archmobile/project-vault/sources.list"
if ARCHMOBILE_ACTION=backup bash "$script" > "$tmp/no-sources.log" 2>&1; then
  echo "Project Vault unexpectedly created a snapshot with no source folders" >&2
  exit 1
fi
grep -q 'No project folders are configured' "$tmp/no-sources.log"

# Broken configuration symlinks must be rejected before any redirection can create their targets.
for managed_file in sources.list excludes.txt; do
  symlink_home="$tmp/symlink-$managed_file"
  symlink_config="$symlink_home/.config/archmobile/project-vault"
  outside_target="$tmp/outside-$managed_file"
  mkdir -p "$symlink_config"
  ln -s "$outside_target" "$symlink_config/$managed_file"
  if HOME="$symlink_home" ARCHMOBILE_ACTION=status bash "$script" > "$tmp/symlink-$managed_file.log" 2>&1; then
    echo "Project Vault unexpectedly accepted a broken symlink for $managed_file" >&2
    exit 1
  fi
  [[ ! -e "$outside_target" ]]
  grep -q "must not be a symlink: $symlink_config/$managed_file" "$tmp/symlink-$managed_file.log"
done

# Managed directories must not escape HOME through a symlinked parent such as ~/.config.
symlink_parent_home="$tmp/symlink-parent-home"
outside_config="$tmp/outside-config"
mkdir -p "$symlink_parent_home" "$outside_config"
ln -s "$outside_config" "$symlink_parent_home/.config"
if HOME="$symlink_parent_home" ARCHMOBILE_ACTION=status bash "$script" > "$tmp/symlink-parent.log" 2>&1; then
  echo "Project Vault unexpectedly followed a symlinked ~/.config parent" >&2
  exit 1
fi
[[ ! -e "$outside_config/archmobile/project-vault/sources.list" ]]
grep -q 'must resolve inside the Arch Linux home directory' "$tmp/symlink-parent.log"

echo "ArchMobile Project Vault tests passed."
