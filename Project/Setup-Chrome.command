#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
echo "Step 1 of 2. Building Grabbit for this Mac."
/bin/bash ./Build-and-Open.command
echo "Step 2 of 2. Registering the Grabbit native messaging host for Chrome."
/bin/bash ./Install-Browsers.command --chrome-only
