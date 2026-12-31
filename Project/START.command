#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
echo "Building Grabbit. Keep this window open."
/bin/bash Build-and-Open.command
if [[ -f ../Setup-Extension.command ]]; then
  /bin/bash ../Setup-Extension.command
else
  open -R "$PWD/Browsers/Chromium"
fi
