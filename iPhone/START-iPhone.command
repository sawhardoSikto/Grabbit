#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ -d /Applications/Xcode.app/Contents/Developer && -z "${DEVELOPER_DIR:-}" ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
if ! xcrun --sdk iphoneos --show-sdk-path >/dev/null 2>&1; then
  echo 'Install the full Xcode from the Mac App Store. Open it once and install iOS support, then try again.'
  exit 1
fi
p=Grabbit.xcodeproj/project.pbxproj
if grep -Fq 'GRABBIT_ID = "com.sawhardosikto.grabbit.ios";' "$p"; then
  token="$(uuidgen | tr -d '-' | tr '[:upper:]' '[:lower:]' | cut -c1-14)"
  [[ "$token" =~ ^[a-f0-9]{14}$ ]] || exit 1
  tmp="$(mktemp "$p.tmp.XXXXXX")"
  trap 'rm -f "$tmp"' EXIT
  sed "s/com\\.sawhardosikto\\.grabbit\\.ios/com.grabbit.phone.g$token/g" "$p" > "$tmp"
  plutil -lint -- "$tmp"
  mv "$tmp" "$p"
fi
echo 'Use this same folder for updates. Do not delete the app when refreshing signing.'
echo '1. Xcode > Settings > Accounts: add your Apple Account.'
echo '2. Select the blue project. For BOTH Grabbit and GrabbitShare, select your Team in Signing & Capabilities.'
echo '3. Select the Grabbit scheme and your connected iPhone. Run with Command-R.'
echo 'See START-HERE.txt for Bengali instructions.'
open -a Xcode Grabbit.xcodeproj
