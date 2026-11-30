#!/data/data/com.termux/files/usr/bin/bash
set -Eeuo pipefail

pkg install -y x11-repo
pkg update -y
pkg install -y termux-x11-nightly

echo
echo "The Termux-side X11 package is installed."
echo "Also install the Termux:X11 Android app from the official nightly release page:"
echo "https://github.com/termux/termux-x11/releases/tag/nightly"
echo "Keep the Android app and Termux package from compatible Termux distribution sources."
