#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
[[ "$(uname -s)" == Darwin ]] || { echo "Open this builder on macOS 14 or newer."; exit 1; }
source Mac/BuildTools.sh
grabbit_select_tools
grabbit_select_python
version="$(/usr/bin/plutil -extract CFBundleShortVersionString raw Mac/Info.plist)"
image="$PWD/Build/Grabbit-$version.dmg"
if [[ -e "$image" ]]; then
  echo "An image already exists. Move it out of Build before making another."
  open -R "$image"
  exit 1
fi
export GRABBIT_BUILD_ONLY=1 GRABBIT_PORTABLE=1 GRABBIT_SPARKLE=0 GRABBIT_SIGN=0
export MACOSX_DEPLOYMENT_TARGET=14.0
echo "1/2  Building Grabbit for Apple silicon and Intel. Keep this window open."
/bin/bash Build-and-Open.command --universal
echo "2/2  Creating and checking the disk image."
/bin/bash Mac/Image.sh
echo "Local test build. This disk image has not been notarized by Apple."
if [[ "${GRABBIT_NO_REVEAL:-0}" != 1 ]]; then /usr/bin/open -R "$image"; fi
