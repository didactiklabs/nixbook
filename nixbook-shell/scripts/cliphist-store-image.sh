# shellcheck shell=bash
# The clipboard history's image store (cliphistWatch: wl-paste --type image
# --watch runs it with the image on stdin and CLIPBOARD_STATE set).
#
# cliphist drops anything over 5 MB without a word (cliphist.go:
# `if len(input) > 5*1e6 { // don't store >5MB`), and a full-screen
# screenshot of a 2880x1800 screen is ~6 MB of PNG: it was in the clipboard
# but never in the history. Such an image is kept as a JPEG instead (quality
# 92, lower until it fits); what the history gives back when picked is that
# JPEG, the clipboard itself keeps the original. Anything else goes to
# cliphist as it came, CLIPBOARD_STATE (sensitive, clear) included.
set -u
limit=${NIXBOOK_CLIPHIST_LIMIT:-4900000}

tmp=$(mktemp -p "${XDG_RUNTIME_DIR:-/tmp}" cliphist-image.XXXXXX) || exit 0
trap 'rm -f "$tmp" "$tmp.jpg"' EXIT
cat >"$tmp"

if [ "${CLIPBOARD_STATE:-data}" = data ] && [ "$(stat -c %s "$tmp")" -gt "$limit" ]; then
  for quality in 92 85 75 60; do
    magick "$tmp" -quality "$quality" "jpg:$tmp.jpg" 2>/dev/null || break
    if [ "$(stat -c %s "$tmp.jpg")" -le "$limit" ]; then
      cliphist store <"$tmp.jpg"
      exit
    fi
  done
fi
cliphist store <"$tmp"
