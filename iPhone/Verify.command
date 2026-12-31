#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ -d /Applications/Xcode.app/Contents/Developer && -z "${DEVELOPER_DIR:-}" ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
xcrun --sdk iphoneos --show-sdk-path
export PATH="$(dirname "$(xcrun --find swiftc)"):$PATH"
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
bash Tests/Run.sh
unset SDKROOT
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
xcodebuild -project Grabbit.xcodeproj -scheme Grabbit -configuration Debug -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' -derivedDataPath "$work" CODE_SIGNING_ALLOWED=NO build
test -d "$work/Build/Products/Debug-iphonesimulator/Grabbit.app/PlugIns/GrabbitShare.appex"
echo 'PASS Simulator build and embedded Share extension'
