#!/usr/bin/env bash
# The chat's message blocks (StringUtils.splitMarkdownBlocks): a line that
# is only a local picture becomes an image block, a picture on the web or
# in a sentence stays text (chat-blocks-tests.js, node).
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if command -v node >/dev/null; then
  node "$here/chat-blocks-tests.js"
else
  nix-shell -p nodejs --run "node '$here/chat-blocks-tests.js'"
fi
