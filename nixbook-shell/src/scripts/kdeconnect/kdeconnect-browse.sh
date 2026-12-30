#!/usr/bin/env bash
# Opens a phone's files in the file manager: KDE Connect mounts them (sftp),
# then its storage opens as a folder. KDE Connect's own startBrowsing opens
# kdeconnect://<id>, which only KDE's file manager understands.
#
# Usage: kdeconnect-browse.sh DEVICE_ID|kdeconnect://DEVICE_ID
set -u

id="${1:?usage: kdeconnect-browse.sh DEVICE_ID}"
id="${id#kdeconnect://}"
id="${id%%/*}"

sftp() {
  busctl --user --json=short --timeout=30 call org.kde.kdeconnect \
    "/modules/kdeconnect/devices/$id/sftp" org.kde.kdeconnect.device.sftp "$1"
}
fail() {
  notify-send -a "Phone Connect" -i smartphone "Can't browse the phone" "$1"
  echo "$1" >&2
  exit 1
}

mounted=$(sftp mountAndWait 2>/dev/null | jq -r '.data[0]' 2>/dev/null)
if [ "$mounted" != true ]; then
  why=$(sftp getMountError 2>/dev/null | jq -r '.data[0] // ""' 2>/dev/null)
  [ -n "$why" ] || why="KDE Connect couldn't open its files: is the phone reachable, and is sharing files allowed in its KDE Connect app?"
  fail "$why"
fi

# {path: name} for each storage the phone shares; the first one there.
folder=$(sftp getDirectories 2>/dev/null | jq -r '.data[0] // {} | keys_unsorted[]' 2>/dev/null |
  while IFS= read -r dir; do
    [ -d "$dir" ] && printf '%s\n' "$dir" && break
  done)
[ -n "$folder" ] || folder=$(sftp mountPoint 2>/dev/null | jq -r '.data[0] // ""' 2>/dev/null)
[ -n "$folder" ] || fail "KDE Connect gave no folder to open."
exec xdg-open "$folder"
