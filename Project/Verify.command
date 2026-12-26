#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
swift --version
export NO_PROXY="localhost,127.0.0.1" no_proxy="localhost,127.0.0.1"
swift build
if [[ "$(uname -s)" == "Darwin" ]]; then
    manifest="$(mktemp)"
    trap 'rm -f "$manifest"' EXIT
    /bin/bash Mac/PrepareMedia.sh "$manifest"
    case "$(uname -m)" in
      arm64) arch=aarch64 ;;
      x86_64) arch=x86_64 ;;
    esac
    export GRABBIT_TEST_TOOLS="$HOME/Library/Application Support/Grabbit/Media/v4-$arch"
fi
python3 Tests/Integration/video.py python3 Tests/Integration/desk.py
bin_dir="$(swift build --show-bin-path)"
python3 Tests/Integration/check.py "$bin_dir/grabbit"
python3 Tests/Integration/benchmark.py "$bin_dir/transport-probe"
python3 Tests/Integration/engine_sweep.py "$bin_dir/grabbit"
