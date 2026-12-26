#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
python3 Browsers/check.py
if command -v node >/dev/null;then node Browsers/check.js;fi
/usr/bin/python3 Torrent/check.py
