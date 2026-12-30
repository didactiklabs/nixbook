#!/usr/bin/env bash
# The Calendar window's day and week layout, under node (calendar-tests.js).
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if command -v node >/dev/null; then
  node "$here/calendar-tests.js"
else
  nix-shell -p nodejs --run "node '$here/calendar-tests.js'"
fi
