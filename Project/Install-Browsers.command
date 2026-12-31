#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
[[ -d Build/Grabbit.app ]] || { echo "Run Build-and-Open.command first."; exit 1; }
dest="$HOME/Library/Application Support/Grabbit/Host"
mkdir -p "$dest"
xcrun swiftc -O -parse-as-library Browsers/Host.swift -o "$dest/GrabbitHost"
codesign --force -s - "$dest/GrabbitHost"
/usr/bin/python3 -I Browsers/register.py "$dest/GrabbitHost" "$@"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$PWD/Build/Grabbit.app"
if [[ "${1:-}" == --chrome-only ]]; then
  if [[ -f ../Setup-Extension.command ]]; then
    /bin/bash ../Setup-Extension.command
    exit 0
  fi
  open -R "$PWD/Browsers/Chromium"
  echo "Open chrome://extensions, enable Developer mode and click Load unpacked."
  echo "Select the whole folder $PWD/Browsers/Chromium"
else
  open Browsers
fi
