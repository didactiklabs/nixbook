#!/usr/bin/env bash
# nixbook-ytmusic with Dux Music as the player (scripts/dux_music.py), against
# the real `dmusic` and the real YouTube, without an account and without a
# sound: by hand, after an update of Dux Music (it needs the network, so
# tests/run.sh doesn't run it).
#
#   dux-music.sh DMUSIC_BIN_DIR [PYTHON with ytmusicapi]
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ -z "${DUX_TEST_BUS:-}" ]; then
  # A bus of its own, with no service to start on it.
  conf=$(mktemp)
  printf '<busconfig><type>session</type><listen>unix:tmpdir=/tmp</listen><policy context="default"><allow send_destination="*"/><allow eavesdrop="true"/><allow own="*"/></policy></busconfig>' >"$conf"
  DUX_TEST_BUS=1 dbus-run-session --config-file="$conf" -- bash "${BASH_SOURCE[0]}" "$@"
  exit
fi
bin=$1 py=${2:-python3}
tmp=$(mktemp -d /tmp/dux.XXXXXX)
mkdir -m 700 "$tmp/run"
mkdir "$tmp/bin" "$tmp/home"
cleanup() {
  PATH="$tmp/bin:$PATH" timeout 10 dmusic quit >/dev/null 2>&1 || true
  rm -rf "$tmp"
}
trap cleanup EXIT
unset WAYLAND_DISPLAY DISPLAY NIRI_SOCKET LD_LIBRARY_PATH
export HOME="$tmp/home" XDG_RUNTIME_DIR="$tmp/run" XDG_CONFIG_HOME="$tmp/home/.config" XDG_STATE_HOME="$tmp/home/.local/state" \
  XDG_CACHE_HOME="$tmp/home/.cache" XDG_DATA_HOME="$tmp/home/.local/share"
mpv=$(command -v mpv)
printf '#!/bin/sh\nexec %s "$@" --ao=null\n' "$mpv" >"$tmp/bin/mpv"
printf '#!/bin/sh\nsetsid dmusic daemon >%s/daemon.log 2>&1 &\n' "$tmp" >"$tmp/bin/start-dux"
printf '#!/bin/sh\nexit 1\n' >"$tmp/bin/secret-tool"
chmod +x "$tmp"/bin/*
export PATH="$tmp/bin:$bin:$PATH" NIXBOOK_YTMUSIC_DUX=1 NIXBOOK_DUX_MUSIC_START="$tmp/bin/start-dux" \
  NIXBOOK_YTMUSIC_SECRET_TOOL="$tmp/bin/secret-tool"
ytm() { "$py" -P "$here/../scripts/ytmusic.py" "$@"; }
failures=0
expect() {
  if [ "$2" = "$3" ]; then echo "ok   - $1"; else
    echo "FAIL - $1: expected $2, got $3" >&2
    failures=$((failures + 1))
  fi
}
# until_ JQ: until `control`-less status says so, 15 s at most.
state() { ytm status | jq -c ".player"; }
until_() {
  for _ in $(seq 60); do
    [ "$(state | jq -r "$1")" = true ] && {
      echo true; return
    }
    sleep 0.25
  done
  state
}
ids='[{"videoId":"dQw4w9WgXcQ"},{"videoId":"fJ9rUzIMcZQ"},{"videoId":"9bZkp7q19f0"}]'

expect "status: not running, nothing started" "null" "$(state)"
expect "play-tracks: from the song asked" "fJ9rUzIMcZQ" \
  "$(ytm play-tracks <<<"{\"tracks\":$ids,\"index\":1}" | jq -r .result.track.videoId)"
expect "it sounds" true "$(until_ '.status == "Playing" and .position > 1')"
expect "the whole queue, the title known" "3 true" "$(state | jq -r '"\(.count) \(.track.title != "")"')"
mpris() { busctl --user get-property org.mpris.MediaPlayer2.dmusic /org/mpris/MediaPlayer2 org.mpris.MediaPlayer2.Player "$1"; }
expect "MPRIS: the song's link" true "$(mpris Metadata | grep -q 'xesam:url" s "https://music.youtube.com/watch?v=fJ9rUzIMcZQ"' && echo true)"
ytm control next >/dev/null
expect "next" true "$(until_ '.track.videoId == "9bZkp7q19f0" and .position > 0.5')"
ytm control previous >/dev/null
expect "previous" true "$(until_ '.track.videoId == "fJ9rUzIMcZQ"')"
ytm control seek 60 >/dev/null
expect "seek" true "$(until_ '.position >= 60 and .position < 75')"
expect "volume" "35 Playing" "$(ytm control volume 35 | jq -r '"\(.result.volume) \(.result.status)"')"
expect "repeat: one song, then the playlist" "Track Playlist" \
  "$(ytm control repeat track | jq -r .result.loop) $(ytm control repeat playlist | jq -r .result.loop)"
expect "repeat: cycle goes on" "Track" "$(ytm control repeat cycle | jq -r .result.loop)"
ytm control repeat none >/dev/null
expect "shuffle: on, off, the order back" "true false 1" \
  "$(ytm control shuffle on | jq -r .result.shuffle) $(ytm control shuffle toggle | jq -r .result.shuffle) $(state | jq -r .index)"
expect "pause, toggle" "Paused Playing" "$(ytm control pause | jq -r .result.status) $(ytm control toggle | jq -r .result.status)"
expect "stop: nothing loaded" "Stopped null" "$(ytm control stop | jq -r '"\(.result.status) \(.result.track)"')"
ytm play-id dQw4w9WgXcQ --start 30 >/dev/null
expect "a link, from its time" true "$(until_ '.track.videoId == "dQw4w9WgXcQ" and .position >= 30')"
expect "a wrong id said" "1" "$(
  ytm play-id zzzzzzzzzzz >/dev/null 2>&1
  echo $?
)"
expect "offline: songs played are kept" true "$(ytm offline status | jq -r '.auto and .count >= 1')"
expect "offline: listed as a playlist" true "$(ytm playlist _offline | jq -r '(.tracks | length) >= 1 and .tracks[0].cached')"
expect "offline: the limit, in MB" "2000" "$(ytm offline set limit 2000 | jq -r .limitMB)"
expect "offline: songs played, off and on" "false true" "$(ytm offline set auto off | jq -r .auto) $(ytm offline set auto on | jq -r .auto)"
expect "last.fm: signed out, no key of ours needed" "false true" "$(ytm lastfm status | jq -r '"\(.on) \(.appKey)"')"

# A long playlist (its songs as the panel sends them), whole in a few seconds.
"$py" -P - >"$tmp/list.json" <<'P'
import json
from ytmusicapi import YTMusic
y = YTMusic()
for p in y.search("synthwave", filter="community_playlists", limit=20):
    pid = p["browseId"].removeprefix("VL")
    try:
        found = [{"videoId": t["videoId"]} for t in y.get_playlist(pid, limit=400)["tracks"] if t.get("videoId")]
    except Exception:  # one YouTube Music doesn't show
        continue
    if 90 < len(found) < 400:
        print(json.dumps({"tracks": found, "index": 5, "playlist": pid}))
        break
P
n=$(jq '.tracks | length' "$tmp/list.json")
want=$(jq -r '.tracks[5].videoId' "$tmp/list.json")
ytm play-tracks <"$tmp/list.json" >/dev/null
expect "a playlist of $n songs: nearly all there, in 15 s at most" true "$(until_ ".count >= $((n * 9 / 10))")"
expect "...from the song asked" "$want" "$(state | jq -r .track.videoId)"
echo "failures: $failures"
[ "$failures" = 0 ]
