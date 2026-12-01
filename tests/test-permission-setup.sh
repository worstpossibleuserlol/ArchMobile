#!/usr/bin/env bash
set -Eeuo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="$root/app/src/main/assets/scripts/103-termux-access-setup.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
export PREFIX="$tmp/prefix" HOME="$tmp/home" MOCK_STORAGE="$tmp/home/storage/shared"
mkdir -p "$PREFIX" "$HOME" "$tmp/bin"
cat > "$tmp/bin/termux-setup-storage" <<'MOCK'
#!/usr/bin/env bash
set -Eeuo pipefail
mkdir -p "$MOCK_STORAGE"
echo called >> "$HOME/storage-setup.log"
MOCK
chmod +x "$tmp/bin/termux-setup-storage"
export PATH="$tmp/bin:/usr/bin:/bin"

ARCHMOBILE_ACTION=storage bash "$script" > "$tmp/storage.out"
[[ -d "$HOME/storage/shared" ]]
[[ -s "$HOME/storage-setup.log" ]]
grep -Fq 'Termux can now read Android shared storage' "$tmp/storage.out"

mkdir -p "$HOME/.termux"
set +e
ARCHMOBILE_ACTION=check bash "$script" > "$tmp/config-missing.out"
config_status=$?
set -e
[[ "$config_status" -eq 20 ]]
grep -Fq 'ACTION REQUIRED' "$tmp/config-missing.out"
printf 'allow-external-apps = true\n' > "$HOME/.termux/termux.properties"
ARCHMOBILE_ACTION=check bash "$script" > "$tmp/config-ready.out"
grep -Fq 'external-app access is enabled' "$tmp/config-ready.out"

echo "ArchMobile Termux permission setup tests passed."
