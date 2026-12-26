#!/bin/bash
# Explicit distribution build. This command submits the signed app and DMG to Apple.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${DEVELOPER_ID:?Set your Developer ID Application identity}"
: "${NOTARY_PROFILE:?Set the notarytool Keychain profile name}"
version="$(/usr/bin/plutil -extract CFBundleShortVersionString raw Mac/Info.plist)"
image="$PWD/Build/Grabbit-$version.dmg"
[[ ! -e "$image" ]] || { echo "Move the previous $image aside first."; exit 1; }
export GRABBIT_BUILD_ONLY=1 GRABBIT_PORTABLE=1 GRABBIT_SPARKLE=0 GRABBIT_SIGN=1
export MACOSX_DEPLOYMENT_TARGET=14.0
/bin/bash Build-and-Open.command --universal
tmp="$(mktemp -d "$PWD/Build/notary.XXXXXXXX")"
trap 'rm -rf "$tmp"' EXIT
submit() {
  xcrun notarytool submit "$1" --keychain-profile "$NOTARY_PROFILE" --wait --output-format plist > "$tmp/status.plist"
  /usr/bin/plutil -p "$tmp/status.plist"
  [[ "$(/usr/bin/plutil -extract status raw "$tmp/status.plist")" == Accepted ]]
}
app="$PWD/Build/Grabbit.app"
ditto -c -k --keepParent "$app" "$tmp/Grabbit.zip"
submit "$tmp/Grabbit.zip"
xcrun stapler staple "$app"
xcrun stapler validate "$app"
spctl --assess --type execute --verbose "$app"
/bin/bash Mac/Image.sh
mv "$image" "$tmp/Grabbit.dmg"
codesign --force --timestamp --sign "$DEVELOPER_ID" "$tmp/Grabbit.dmg"
submit "$tmp/Grabbit.dmg"
xcrun stapler staple "$tmp/Grabbit.dmg"
xcrun stapler validate "$tmp/Grabbit.dmg"
hdiutil verify "$tmp/Grabbit.dmg"
mv "$tmp/Grabbit.dmg" "$image"
open -R "$image"
