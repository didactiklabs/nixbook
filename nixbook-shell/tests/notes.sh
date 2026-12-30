#!/usr/bin/env bash
# The notes' Markdown, under node (notes-tests.js).
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if command -v node >/dev/null; then
  node "$here/notes-tests.js"
else
  nix-shell -p nodejs --run "node '$here/notes-tests.js'"
fi
