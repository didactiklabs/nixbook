#!/usr/bin/env bash
# Tests for make_image (scripts/desktop-mcp/86-images.py): an agent's SVG
# drawn into a PNG with the real resvg, shown in the chat by a ![…](~/…)
# line; an SVG that would load a file or an address, a script or entities
# refused; bad widths refused.
# Needs bash, python3 and nix. Run: bash tests/make-image.sh
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
repo="$(cd "$root/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

failures=0
pass() { echo "ok   - $1"; }
fail() {
  echo "FAIL - $1" >&2
  [ $# -lt 2 ] || printf '%s\n' "$2" | sed 's/^/       /' >&2
  failures=$((failures + 1))
}
expect_contains() {
  case "$2" in *"$3"*) pass "$1" ;; *) fail "$1" "expected to contain: $3"$'\n'"actual: $2" ;; esac
}

resvg=$(nix-build --no-out-link -E "(import $repo/lib/pkgs.nix { }).resvg")
fonts=$(nix-build --no-out-link -E "(import $repo/lib/pkgs.nix { }).noto-fonts-cjk-sans")
home="$tmp/home"
mkdir -p "$home" "$tmp/cfg/nixbook-shell" "$tmp/run" "$tmp/state"
export HOME="$home" XDG_STATE_HOME="$tmp/state" XDG_CONFIG_HOME="$tmp/cfg" XDG_RUNTIME_DIR="$tmp/run"
export XDG_DATA_HOME="$home/.local/share" XDG_CACHE_HOME="$tmp/cache" PATH="$resvg/bin:$PATH"
export NIXBOOK_DESKTOP_MCP_FONT_DIRS="$fonts/share/fonts"
unset NIXBOOK_DESKTOP_MCP_CONFIG
echo '{"policies": {"ai": 1}}' >"$tmp/cfg/nixbook-shell/config.json"
dm() { python3 -I "$root/scripts/desktop-mcp.py" "$@"; }
draw() { dm call make_image "$1" 2>&1 || true; }

out=$(draw '{"name":"休 rest","width":300,"svg":"<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 100 50\"><rect width=\"100\" height=\"50\" fill=\"#fff\"/><text x=\"5\" y=\"40\" font-size=\"40\">休</text></svg>"}')
expect_contains "drawn: the line to show it, under ~/" "$out" "![休 rest](~/.local/share/nixbook-shell/ai-images/"
png=$(find "$home/.local/share/nixbook-shell/ai-images" -name '*.png' 2>/dev/null | head -1)
if [ -n "$png" ] && [ "$(head -c 8 "$png" | od -An -tx1 | tr -d ' \n')" = "89504e470d0a1a0a" ]; then pass "a PNG is written"; else fail "a PNG is written" "$out"; fi
size=$(python3 -c 'import struct,sys; d=open(sys.argv[1],"rb").read(24); print(struct.unpack(">II", d[16:24]))' "$png" 2>/dev/null || true)
expect_contains "at the width asked" "$size" "(300, 150)"
dark=$(
  python3 - "$png" <<'PY'
import sys, zlib, struct
d = open(sys.argv[1], "rb").read()
# Some ink: the IDAT data isn't one repeated byte (a blank picture would be).
chunks, i = b"", 8
while i < len(d):
    n, = struct.unpack(">I", d[i:i + 4]); t = d[i + 4:i + 8]
    if t == b"IDAT": chunks += d[i + 8:i + 8 + n]
    i += 12 + n
raw = zlib.decompress(chunks)
print("ink" if len(set(raw[1:])) > 3 else "blank")
PY
)
expect_contains "the text is drawn (the fonts found)" "$dark" "ink"
# A picture as tall as a scroll isn't drawn (resvg took 1.8 GB for this one).
out=$(draw '{"width":2400,"svg":"<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 1 40\"><rect width=\"1\" height=\"40\"/></svg>"}')
expect_contains "a picture taller than 4 widths at the widest: refused" "$out" "96000 px tall"
out=$(draw '{"width":200,"svg":"<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"10\" height=\"30\"><rect width=\"10\" height=\"30\"/></svg>"}')
expect_contains "a tall one within the bound: drawn" "$out" "Drawn:"
for bad in \
  '<svg xmlns=\"http://www.w3.org/2000/svg\"><image href=\"file:///etc/passwd\"/></svg>|refer to its own elements' \
  '<svg xmlns=\"http://www.w3.org/2000/svg\"><image xlink:href=\"https://e.com/x.png\"/></svg>|refer to its own elements' \
  '<svg xmlns=\"http://www.w3.org/2000/svg\"><rect style=\"fill:url(https://e.com/x)\"/></svg>|url()' \
  '<!DOCTYPE svg [<!ENTITY x SYSTEM \"file:///etc/passwd\">]><svg xmlns=\"http://www.w3.org/2000/svg\">&x;</svg>|DOCTYPE' \
  '<svg xmlns=\"http://www.w3.org/2000/svg\"><script>alert(1)</script></svg>|no scripts' \
  'not svg at all|no <svg>'; do
  svg=${bad%%|*} want=${bad##*|}
  expect_contains "refused: $want" "$(draw "{\"svg\":\"$svg\"}")" "$want"
done
expect_contains "a width too big refused" "$(draw '{"width":99999,"svg":"<svg xmlns=\"http://www.w3.org/2000/svg\"/>"}')" "must be an integer from 16"

if [ "$failures" -eq 0 ]; then
  echo "all passed"
else
  echo "$failures failed"
  exit 1
fi
