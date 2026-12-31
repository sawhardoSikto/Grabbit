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
mkdir -p "$PWD/Build"
work="$(mktemp -d "$PWD/Build/staging.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
if [[ "${1:-}" == "--universal" ]]; then
  # One Darwin triple per SwiftPM invocation keeps the build on the native backend.
  # Do not add a second --arch flag here. That routes older toolchains through xcbuild.
  sdk="$(/usr/bin/xcrun --sdk macosx --show-sdk-path)"
  lipo="$(/usr/bin/xcrun --sdk macosx --find lipo)"
  [[ -d "$sdk" && -x "$lipo" ]] || { echo "Missing macOS SDK or lipo. Check Apple developer tools."; exit 1; }
  export MACOSX_DEPLOYMENT_TARGET=14.0
  for cpu in arm64 x86_64; do
    echo "Building GrabbitMac for $cpu with native SwiftPM…"
    args=(-c release --build-system native --scratch-path "$PWD/Build/Swift-0.9.4" --sdk "$sdk" --triple "$cpu-apple-macosx14.0")
    "$swift_tool" build "${args[@]}" --product GrabbitMac
    slice_dir="$("$swift_tool" build "${args[@]}" --show-bin-path)"
    [[ -x "$slice_dir/GrabbitMac" ]] || { echo "Missing $cpu executable in $slice_dir"; exit 1; }
    "$lipo" "$slice_dir/GrabbitMac" -verify_arch "$cpu"
    if [[ "$cpu" == arm64 ]]; then
      # GRDB's copied privacy manifest is identical on both platforms.
      bin="$slice_dir"
      arm="$slice_dir/GrabbitMac"
    else
      intel="$slice_dir/GrabbitMac"
    fi
  done
  echo "Combining Apple silicon and Intel executables…"
  executable="$work/GrabbitMac"
  "$lipo" -create "$arm" "$intel" -output "$executable"
  "$lipo" "$executable" -verify_arch arm64 x86_64
  "$lipo" -info "$executable"
  chmod 755 "$executable"
else
  "$swift_tool" build --build-system native --scratch-path "$PWD/Build/Swift-0.9.4" -c debug --product GrabbitMac
  bin="$("$swift_tool" build --build-system native --scratch-path "$PWD/Build/Swift-0.9.4" -c debug --show-bin-path)"
  executable="$bin/GrabbitMac"
  [[ -x "$executable" ]] || { echo "GrabbitMac is missing from $bin"; exit 1; }
fi
app="$work/Grabbit.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$work/Grabbit.iconset"
cp Torrent/worker.py "$app/Contents/Resources/"
if [[ "${GRABBIT_PORTABLE:-0}" == 1 ]]; then
  "${GRABBIT_PYTHON:-/usr/bin/python3}" -I -B Mac/Bundle.py "$app"
else
  cp Torrent/wheels.json Mac/{PrepareMedia.sh,BuildFFmpeg.sh} "$app/Contents/Resources/"
  /bin/bash Mac/PrepareMedia.sh "$app/Contents/Resources/Media.sha256"
fi
cp Mac/Info.plist "$app/Contents/Info.plist"
cp "$executable" "$app/Contents/MacOS/GrabbitMac"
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
  fw="$(find "$PWD/Build/Swift-0.9.4/artifacts" -type d -name Sparkle.framework -print -quit)"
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
    "$lipo" "$app/Contents/MacOS/GrabbitMac" -verify_arch arm64 x86_64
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
