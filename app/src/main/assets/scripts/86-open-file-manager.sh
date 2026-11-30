#!/usr/bin/env bash
set -Eeuo pipefail

command -v nnn >/dev/null 2>&1 || {
  echo "The nnn terminal file manager is not installed. Run 85-install-linux-tools.sh first." >&2
  exit 1
}
exec nnn
