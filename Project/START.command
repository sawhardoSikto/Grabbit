#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
echo "Building Grabbit and its torrent dashboard. Keep this window open."
/bin/bash Build-and-Open.command
echo
echo "Grabbit is ready. Already using Grabbit Button 0.8.3? Keep your existing extension."
echo "For a fresh Ardia installation, select this folder in Load unpacked:"
echo "$PWD/Browsers/Chromium"
open -R "$PWD/Browsers/Chromium"
