# shellcheck shell=bash
# yt-dlp as mpv's own hook runs it, for a YouTube video opened sooner.
#
#   nixbook-ytdl ARGS… URL     what mpv asks: the answer kept ready for that
#                              video, else yt-dlp's
#   nixbook-ytdl --ready ID    that answer asked for ahead (the pointer rests
#                              on the video in the side panel)
#
# yt-dlp asks YouTube as several apps (4.5 s), and the links of the one it
# prefers (a TV) are refused until an ad's time has passed: mpv waits 4 to 5 s
# more. CLIENT alone answers in 2 s with nothing to wait for, but YouTube
# refuses its direct links at random (403 in 9 videos of 28: a late start,
# without sound); its HLS streams never (0 of 36, up to 4K60), so only those
# are given to mpv. When it has none (an age check, a members' video),
# yt-dlp's own way. Measured 2027-01-01, click to first frame: see AGENTS.md.
# Should CLIENT stop working, every video still plays, 2 s later than before:
# put another one here (`yt-dlp -v` names those it uses).
CLIENT="${NIXBOOK_YTDL_CLIENT:-visionos}"
YT_DLP="${NIXBOOK_YTMUSIC_YT_DLP:-yt-dlp}"
# Ready for this long: a stream's link is signed for this computer's address
# and some hours.
TTL=1200

dir="${XDG_RUNTIME_DIR:-/run/user/$UID}/nixbook-ytmusic/ready"

# The HLS formats alone: nothing else for the quality menu to pick. yt-dlp
# doesn't know their sound's codec, and mpv leaves out a track without one.
HLS='.formats |= map(select(.protocol | startswith("m3u8")))
  | (.formats[], .requested_formats[]) |= (if .vcodec == "none" and .acodec == null
    then .acodec = (if .format_id | startswith("233") then "mp4a.40.5" else "mp4a.40.2" end) else . end)'

ask() {
  local got i quick=("$@")
  for ((i = 0; i < ${#quick[@]}; i++)); do
    if [ "${quick[i]}" = --format ]; then
      quick[i + 1]='bv*[protocol^=m3u8]+ba[protocol^=m3u8]'
      if got=$("$YT_DLP" --extractor-args "youtube:player_client=$CLIENT" "${quick[@]}" 2>/dev/null) &&
        got=$(jq -c "$HLS" <<<"$got" 2>/dev/null) && [ -n "$got" ]; then
        printf '%s\n' "$got"
        return 0
      fi
      break
    fi
  done
  "$YT_DLP" "$@"
}

id=""
if [ "${1:-}" = --ready ]; then
  [[ ${2:-} =~ ^[A-Za-z0-9_-]{11}$ ]] || exit 2
  # As mpv asked the last time (not known before a first video).
  [ -s "$dir/args" ] || exit 0
  mapfile -d '' -t args <"$dir/args"
  find "$dir" -name '*.json' -mmin +$((TTL / 60)) -delete 2>/dev/null
  exec 9>"$dir/$2.lock"
  flock -n 9 || exit 0 # being asked already
  [ ! -s "$dir/$2.json" ] || exit 0
  if ask "${args[@]}" "https://www.youtube.com/watch?v=$2" >"$dir/$2.new" 2>/dev/null; then
    mv "$dir/$2.new" "$dir/$2.json"
  else
    rm -f "$dir/$2.new"
  fi
  exit 0
fi

url="${!#}"
if [[ $url =~ ^https://(www\.|m\.)?youtube\.com/watch\?v=([A-Za-z0-9_-]{11})(\&t=[0-9]+s?)?$ || $url =~ ^https://()youtu\.be/([A-Za-z0-9_-]{11})(\?t=[0-9]+s?)?$ ]]; then
  id="${BASH_REMATCH[2]}"
fi
case " $* " in
*" -J "*) ;;
*) id="" ;;
esac
[ -n "$id" ] || exec "$YT_DLP" "$@"

(umask 077 && mkdir -p "$dir") 2>/dev/null
if [ -d "$dir" ]; then
  # Waits for one being asked.
  exec 9>"$dir/$id.lock"
  flock -w 15 9
  age=$(($(date +%s) - $(stat -c %Y "$dir/$id.json" 2>/dev/null || echo 0)))
  args=("${@:1:$#-1}")
  if [ "$age" -lt "$TTL" ] && cmp -s "$dir/args" <(printf '%s\0' "${args[@]}"); then
    # Once: opened again (the link refused, another network), it is asked anew.
    cat "$dir/$id.json"
    rm -f "$dir/$id.json"
    exit 0
  fi
  printf '%s\0' "${args[@]}" >"$dir/args"
fi
ask "$@"
