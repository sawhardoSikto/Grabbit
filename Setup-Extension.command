#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
src="$PWD/Project/Browsers/Chromium"
root="$HOME/Library/Application Support/Grabbit/Extensions/0.9.4"
target="$root/Chromium"
umask 077
for f in manifest.json background.js button.js links.js popup.html popup.js icon-16.png icon-32.png icon-48.png icon-128.png; do
  [[ -s "$src/$f" && ! -L "$src/$f" ]] || { echo "Missing $f. Extract the entire ZIP first."; exit 1; }
done
mkdir -p "$root"
if [[ -e "$target" || -L "$target" ]]; then
  if [[ -L "$target" || ! -d "$target" ]] || ! diff -qr -x .DS_Store -x _metadata "$src" "$target" >/dev/null; then
    echo "Saving your previous extension folder as a backup."
    mv "$target" "$root/Previous-$(date +%s)-$$"
  fi
fi
if [[ ! -d "$target" ]]; then
  tmp="$(mktemp -d "$root/prepare.XXXXXXXX")"
  cp -R "$src/." "$tmp/"
  mv "$tmp" "$target"
fi
echo "Folder ready: $target"
echo "Open chrome://extensions or Manage Extensions in your browser."
echo "Remove the old Grabbit Link Sender if you loaded it from Downloads."
echo "Enable Developer mode, then Load unpacked. Select the Chromium folder, then reload the video page."
echo "The video button opens the installed Grabbit app. Keep the prepared folder in place."
if [[ "$(uname -s)" == Darwin ]]; then
  /usr/bin/open -R "$target"
fi
