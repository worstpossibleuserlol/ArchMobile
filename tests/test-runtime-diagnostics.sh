#!/usr/bin/env bash
set -Eeuo pipefail
root="$(cd "$(dirname "\${BASH_SOURCE[0]}")/.." && pwd)"
script="$root/app/src/main/assets/scripts/90-runtime-diagnostics.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

export PREFIX="$tmp/prefix" HOME="$tmp/home"
export MOCK_CALLS="$tmp/proot-calls"
mkdir -p "$PREFIX" "$HOME"
printf 'keep diagnostic fixture\n' > "$HOME/user-data.txt"
mkdir -p "$tmp/bin"

cat > "$tmp/bin/proot-distro" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
echo "$*" >> "$MOCK_CALLS"
case "\${1:-}" in
  --version) echo "PRoot-Distro mock 1.0" ;;
  list) [[ "\${2:-}" == "--quiet" ]] ;;
  ps) echo "PID NAME" ;;
  login)
    echo "diagnostics unexpectedly tried to enter or mutate a guest" >&2
    exit 90
    ;;
  *) echo "unexpected proot-distro operation: $*" >&2; exit 91 ;;
esac
MOCK
chmod +x "$tmp/bin/proot-distro"
export PATH="$tmp/bin:$PATH"

bash "$script" > "$tmp/diagnostics.out"
count="$(grep -cE '^[0-9]{2}/50 \[(PASS|WARN|FAIL)\] ' "$tmp/diagnostics.out")"
[[ "$count" -eq 50 ]] || {
  echo "Expected 50 numbered diagnostics; found $count" >&2
  cat "$tmp/diagnostics.out" >&2
  exit 1
}
grep -q '=== 50-point summary:' "$tmp/diagnostics.out"
grep -q '=== End diagnostics ===' "$tmp/diagnostics.out"
grep -q 'df -h' "$script"
grep -q 'proot-distro ps' "$script"
[[ "$(cat "$HOME/user-data.txt")" == "keep diagnostic fixture" ]]
! grep -q '^login ' "$MOCK_CALLS"
echo "ArchMobile 50-point runtime diagnostics tests passed."
