#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
[[ "$(uname -s)" == Darwin ]] || { echo "This builder requires a Mac."; exit 1; }
version="$(/usr/bin/plutil -extract CFBundleShortVersionString raw Project/Mac/Info.plist)"
filename="Grabbit-$version.dmg"
if [[ -e "$filename" ]]; then
  echo "Move the previous image out of this folder before rebuilding."
  /usr/bin/open -R "$PWD/$filename"
  exit 1
fi
mkdir -p Project/Build
echo "Building Grabbit. If the build stops, check Project/Build/Builder.log."
GRABBIT_NO_REVEAL=1 /bin/bash Project/Make-DMG.command 2>&1 | tee Project/Build/Builder.log
mv "Project/Build/$filename" "$filename"
/usr/bin/open -R "$PWD/$filename"
