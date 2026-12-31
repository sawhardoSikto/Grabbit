#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
v="$PWD/Vendor/LAME"
flags=()
if [[ "$(uname -s)" = Darwin ]]; then flags=(-target "$(uname -m)-apple-macosx14.0"); fi
swiftc ${flags[@]+"${flags[@]}"} Transfer.swift Tests/Check.swift -o "$work/check"
"$work/check"
(
  cd "$work"
  clang -std=gnu11 -fno-strict-aliasing -O2 -DHAVE_CONFIG_H=1 -I"$v" -I"$v/include" -I"$v/libmp3lame" -c "$v"/libmp3lame/*.c "$v"/GBEncoder.c
)
swiftc ${flags[@]+"${flags[@]}"} -import-objc-header "$v/Public/GBEncoderBridge.h" Transfer.swift AudioExport.swift Tests/EncoderCheck.swift "$work"/*.o -lm -o "$work/encode"
"$work/encode" "$work"
if command -v ffprobe >/dev/null; then
  ffprobe -v error -show_entries stream=codec_name,channels,sample_rate,bit_rate,duration "$work/Test.mp3"
fi
