#!/bin/bash
# Run on a dedicated macOS signing machine. Secrets live in that machine's Keychain.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${DEVELOPER_ID:?Set the Developer ID Application identity}"
: "${NOTARY_PROFILE:?Set the notarytool Keychain profile name}"
: "${FEED_URL:?Set the production HTTPS appcast URL}"
: "${ED_PUBLIC_KEY:?Set the Sparkle EdDSA public key}"
: "${SPARKLE_BIN:?Set the Sparkle 2.11.0 tools directory}"
[[ "$FEED_URL" == https://*/appcast.xml && -x "$SPARKLE_BIN/generate_appcast" ]] || exit 1
export GRABBIT_BUILD_ONLY=1 GRABBIT_SPARKLE=1 GRABBIT_PORTABLE=1
/bin/bash Build-and-Open.command --universal
app=Build/Grabbit.app
notarize(){ xcrun notarytool submit "$1" --keychain-profile "$NOTARY_PROFILE" --wait; }
staple(){ xcrun stapler staple "$1"; xcrun stapler validate "$1"; }
tmp="$(mktemp -d "$PWD/Build/notary.XXXXXXXX")"
trap 'rm -rf "$tmp"' EXIT
ditto -c -k --keepParent "$app" "$tmp/Grabbit.zip"
notarize "$tmp/Grabbit.zip"
staple "$app"
spctl --assess -vv -t execute "$app"
/bin/bash Mac/Image.sh
image="Build/Grabbit-$(/usr/bin/plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist").dmg"
codesign --force --timestamp --sign "$DEVELOPER_ID" "$image"
notarize "$image"
staple "$image"
mkdir -p Build/Publish
cp "$image" Build/Publish/
"$SPARKLE_BIN/generate_appcast" --download-url-prefix "${FEED_URL%/*}/" Build/Publish
test -s Build/Publish/appcast.xml
echo "Review the signed files in Build/Publish. Nothing was published."
