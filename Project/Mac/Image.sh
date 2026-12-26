#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="$PWD/Build/Grabbit.app"
version="$(/usr/bin/plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")"
image="$PWD/Build/Grabbit-$version.dmg"
[[ ! -e "$image" ]] || { echo "Move the previous $image aside first.";exit 1; }
stage="$(mktemp -d "$PWD/Build/Image.XXXXXX")"
cleanup() {
  if [[ -d "$stage/mount" ]] && /sbin/mount | grep -Fq " on $stage/mount ("; then
    hdiutil detach "$stage/mount" || return
  fi
  rm -rf "$stage"
}
trap cleanup EXIT
mkdir "$stage/contents" "$stage/mount"
ditto "$app" "$stage/contents/Grabbit.app"
ln -s /Applications "$stage/contents/Applications"
cp Mac/FinderLayout.bin "$stage/contents/.DS_Store"
hdiutil create -format UDZO -fs HFS+ -volname Grabbit -srcfolder "$stage/contents" "$stage/new.dmg"
hdiutil verify "$stage/new.dmg"
hdiutil attach -readonly -nobrowse -mountpoint "$stage/mount" "$stage/new.dmg"
[[ "$(readlink "$stage/mount/Applications")" == /Applications ]]
mounted="$stage/mount/Grabbit.app/Contents"
codesign --verify --deep --strict "$stage/mount/Grabbit.app"
(cd "$mounted/Helpers" && shasum -a 256 -c ../Resources/BundledMedia.sha256)
test -s "$mounted/Resources/Browsers/Chromium/manifest.json"
"$mounted/Resources/Runtime-$(uname -m)/bin/python3.12" -I -B -c 'import runpy,sys; print(runpy.run_path(sys.argv[1])["load_binding"]().version)' "$mounted/Resources/worker.py"
hdiutil detach "$stage/mount"
mv "$stage/new.dmg" "$image"
echo "$image"
