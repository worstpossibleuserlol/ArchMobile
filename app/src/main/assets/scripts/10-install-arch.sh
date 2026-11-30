#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail
script_dir="$(cd "$(dirname "\${BASH_SOURCE[0]}")" && pwd)"
exec bash "$script_dir/79-prepare-archmobile.sh"
