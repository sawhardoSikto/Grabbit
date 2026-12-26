#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [[ "$(uname -s)" != Darwin ]]; then
    echo "This launcher requires macOS 14 or newer."
    exit 1
fi
if ! /usr/bin/xcrun --find swift >/dev/null 2>&1; then
    echo "Install Apple developer tools with Swift 6.1 or newer, then run this launcher again."
    exit 1
fi
swift_tool="$(/usr/bin/xcrun --find swift)"
"$swift_tool" --version
flags=(-c debug)
if [[ "${1:-}" == "--universal" ]]; then
    flags=(-c release --arch arm64 --arch x86_64)
fi
echo "Compiling Grabbit. The first build can take a few minutes."
"$swift_tool" build "${flags[@]}" --product GrabbitMac
bin="$("$swift_tool" build "${flags[@]}" --show-bin-path)"
[[ -x "$bin/GrabbitMac" ]] || { echo "GrabbitMac could not be found in the build directory."; exit 1; }
mkdir -p "$PWD/Build"
work="$(mktemp -d "$PWD/Build/staging.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
app="$work/Grabbit.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$work/Grabbit.iconset"
cp Torrent/worker.py "$app/Contents/Resources/"
if [[ "${GRABBIT_PORTABLE:-0}" == 1 ]]; then
  /usr/bin/python3 -I -B Mac/Bundle.py "$app"
else
  cp Torrent/wheels.json Mac/{PrepareMedia.sh,BuildFFmpeg.sh} "$app/Contents/Resources/"
  /bin/bash Mac/PrepareMedia.sh "$app/Contents/Resources/Media.sha256"
fi
cp Mac/Info.plist "$app/Contents/Info.plist"
cp "$bin/GrabbitMac" "$app/Contents/MacOS/"
cp Mac/Resources/{OFL.txt,Urbanist.ttf} "$app/Contents/Resources/"
cp Vendor/GRDB.swift/LICENSE "$app/Contents/Resources/GRDB-LICENSE.txt"
for resource in "$bin"/GRDB*.bundle; do
    if [[ -d "$resource" ]]; then cp -R "$resource" "$app/Contents/Resources/"; fi
done
"$swift_tool" Mac/Icon.swift "$work/Grabbit.iconset"
/usr/bin/iconutil -c icns -o "$app/Contents/Resources/Grabbit.icns" "$work/Grabbit.iconset"
/usr/bin/plutil -lint "$app/Contents/Info.plist"
if [[ "${GRABBIT_SPARKLE:-0}" == 1 ]]; then
  [[ "${FEED_URL:-}" == https://* && -n "${ED_PUBLIC_KEY:-}" && -n "${DEVELOPER_ID:-}" ]] || exit 1
  fw="$(find "$PWD/.build/artifacts" -type d -name Sparkle.framework -print -quit)"
  [[ -d "$fw" ]] || { echo "Sparkle framework not found";exit 1; }
  mkdir -p "$app/Contents/Frameworks"
  dest="$app/Contents/Frameworks/Sparkle.framework"
  ditto "$fw" "$dest"
  /usr/bin/plutil -insert SUFeedURL -string "$FEED_URL" "$app/Contents/Info.plist"
  /usr/bin/plutil -insert SUPublicEDKey -string "$ED_PUBLIC_KEY" "$app/Contents/Info.plist"
  /usr/bin/plutil -insert SUEnableAutomaticChecks -bool YES "$app/Contents/Info.plist"
  /usr/bin/plutil -insert SUSendProfileInfo -bool NO "$app/Contents/Info.plist"
  sign_item(){ /usr/bin/codesign --force --options runtime --timestamp --sign "$DEVELOPER_ID" "$1"; }
  for part in "$dest"/Versions/B/XPCServices/*.xpc "$dest"/Versions/B/Autoupdate "$dest"/Versions/B/Updater.app; do
    [[ -e "$part" ]] && sign_item "$part"
  done
  sign_item "$dest"
  sign_item "$app"
  /usr/bin/codesign --verify --deep --strict "$app"
  /usr/bin/otool -L "$app/Contents/MacOS/GrabbitMac" | grep Sparkle.framework
elif [[ "${GRABBIT_SIGN:-0}" == 1 ]]; then
  /usr/bin/codesign --force --options runtime --timestamp --sign "$DEVELOPER_ID" "$app"
else
  /usr/bin/codesign --force --sign - --timestamp=none "$app"
fi
/usr/bin/codesign --verify --deep --strict "$app"
if [[ "${1:-}" == "--universal" ]]; then
    /usr/bin/lipo -verify_arch arm64 x86_64 "$app/Contents/MacOS/GrabbitMac"
fi
output="$PWD/Build/Grabbit.app"
if [[ -e "$output" ]]; then
    backup="$(mktemp -d "$PWD/Build/previous.XXXXXXXX")"
    mv "$output" "$backup/"
    echo "Previous build saved in $backup"
fi
mv "$app" "$output"
echo "Built $output"
if [[ "${GRABBIT_BUILD_ONLY:-0}" != 1 ]]; then /usr/bin/open "$output"; fi
