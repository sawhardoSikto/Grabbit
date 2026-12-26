#!/bin/bash
set -eu
cd "$(dirname "$0")"
if ! /usr/bin/xcrun --find swift >/dev/null 2>&1; then
  printf 'Install the Apple developer tools with Swift 6.1 or newer, then open Grabbit again.\n'
  exit 1
fi
printf 'Building Grabbit locally with Apple developer tools…\n'
/usr/bin/xcrun swift build --product grabbit
bin_dir="$(/usr/bin/xcrun swift build --show-bin-path)"
exec "$bin_dir/grabbit"
