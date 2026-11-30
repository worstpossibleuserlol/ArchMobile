#!/usr/bin/env bash
set -Eeuo pipefail
root="$(cd "$(dirname "\${BASH_SOURCE[0]}")/.." && pwd)"
stop_script="$root/app/src/main/assets/scripts/89-stop-archmobile.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

export PREFIX="$tmp/prefix"
export ARCHMOBILE_STATUS_TOKEN=""
export MOCK_PID="$$"
export MOCK_CONTAINER="archmobile"
export MOCK_KILLED_FILE="$tmp/killed"
mkdir -p "$PREFIX/var/lib/archmobile" "$tmp/mock-bin"
real_path="$PATH"

cat > "$tmp/mock-bin/proot-distro" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
case "\${1:-}" in
  ps)
    printf 'PID CONTAINER TYPE USER UPTIME COMMAND\n'
    if [[ ! -e "$MOCK_KILLED_FILE" ]]; then
      printf '%s %s login root 1m /bin/bash\n' "$MOCK_PID" "$MOCK_CONTAINER"
    fi
    ;;
  kill)
    [[ "\${2:-}" == "$MOCK_PID" ]] || exit 9
    touch "$MOCK_KILLED_FILE"
    ;;
  *)
    echo "unexpected mock command: $*" >&2
    exit 10
    ;;
esac
MOCK
chmod +x "$tmp/mock-bin/proot-distro"
export PATH="$tmp/mock-bin:$real_path"

start_time="$(sed 's/^.*) //' "/proc/$$/stat" | awk '{ print $20 }')"
[[ -n "$start_time" ]]

# Valid PID, process start-time and container: the tracked process tree may be stopped.
printf '%s %s\n' "$MOCK_PID" "$start_time" > "$PREFIX/var/lib/archmobile/session.pid"
bash "$stop_script" > "$tmp/valid.out"
[[ -e "$MOCK_KILLED_FILE" ]] || { echo "valid session was not stopped" >&2; exit 1; }
[[ ! -e "$PREFIX/var/lib/archmobile/session.pid" ]] || { echo "valid session record was not removed" >&2; exit 1; }

# Stale process start-time: clear the record and never call proot-distro kill.
rm -f "$MOCK_KILLED_FILE"
printf '%s 0\n' "$MOCK_PID" > "$PREFIX/var/lib/archmobile/session.pid"
bash "$stop_script" > "$tmp/stale.out"
[[ ! -e "$MOCK_KILLED_FILE" ]] || { echo "stale PID caused a kill" >&2; exit 1; }
[[ ! -e "$PREFIX/var/lib/archmobile/session.pid" ]] || { echo "stale record was not cleared" >&2; exit 1; }

# Correct PID/start-time but wrong container: do not stop the unrelated container.
export MOCK_CONTAINER="other-container"
printf '%s %s\n' "$MOCK_PID" "$start_time" > "$PREFIX/var/lib/archmobile/session.pid"
bash "$stop_script" > "$tmp/wrong-container.out"
[[ ! -e "$MOCK_KILLED_FILE" ]] || { echo "unrelated container caused a kill" >&2; exit 1; }
[[ ! -e "$PREFIX/var/lib/archmobile/session.pid" ]] || { echo "unrelated record was not cleared" >&2; exit 1; }

echo "ArchMobile safe session shutdown tests passed."
