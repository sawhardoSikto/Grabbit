#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
out="$PWD/Build/SafariProject"
[[ ! -e "$out" ]] || { echo "A project already exists in $out. Open it in Xcode."; exit 1; }
mkdir -p "$out"
tool=safari-web-extension-packager
if ! xcrun -f "$tool" >/dev/null 2>&1; then tool=safari-web-extension-converter; fi
xcrun "$tool" "$PWD/Browsers/Safari" --project-location "$out" --app-name GrabbitSender --bundle-identifier com.grabbit.sender --swift --macos-only --no-open --no-prompt
handler="$(find "$out" -name SafariWebExtensionHandler.swift -print -quit)"
[[ -n "$handler" ]] || { echo "Replace the extension handler with Browsers/SafariWebExtensionHandler.swift in Xcode.";exit 1; }
cp Browsers/SafariWebExtensionHandler.swift "$handler"
open "$(find "$out" -name '*.xcodeproj' -print -quit)"
