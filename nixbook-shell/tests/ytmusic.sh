#!/usr/bin/env bash
# nixbook-ytmusic (scripts/ytmusic.py) without the network: the YouTube login
# read from a browser's cookies (Firefox containers, expired cookies, the most
# recent login), the playlists and their edits, YouTube's videos and history,
# and the player's commands (play, control, offline, Last.fm) as they reach
# Dux Music: tests/fake-dmusic.py stands in for its daemon.
#
# Needs: NIXBOOK_YTMUSIC_PYTHON (ytmusic.nix's pythonEnv; tests/run.sh).
# shellcheck disable=SC2116 # echo joins several answers on one line
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
script="$here/../scripts/ytmusic.py"
py="${NIXBOOK_YTMUSIC_PYTHON:-python3}"
# A short directory: Dux Music's socket lives under it.
tmp="$(mktemp -d /tmp/ytm.XXXXXX)"
cleanup() {
  for p in /proc/[0-9]*; do
    grep -qzx "XDG_RUNTIME_DIR=$tmp/run" "$p/environ" 2>/dev/null && kill "${p#/proc/}" 2>/dev/null || true
  done
  rm -rf "$tmp"
}
trap cleanup EXIT
failures=0
pass() { echo "ok   - $1"; }
fail() {
  echo "FAIL - $1" >&2
  [ $# -lt 2 ] || printf '%s\n' "$2" | sed 's/^/       /' >&2
  failures=$((failures + 1))
}
expect() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "expected: $2"$'\n'"actual:   $3"; fi; }

mkdir -m 700 "$tmp/run" "$tmp/state" "$tmp/cache" "$tmp/keyring" "$tmp/bin"
export XDG_RUNTIME_DIR="$tmp/run" XDG_STATE_HOME="$tmp/state" XDG_CACHE_HOME="$tmp/cache" XDG_CONFIG_HOME="$tmp/config"
# Nothing told to YouTube's history (its own tests below stub the network).
export NIXBOOK_YTMUSIC_HISTORY=0
# A keyring in files: one per kind.
cat >"$tmp/bin/secret-tool" <<EOF
#!/usr/bin/env bash
kind=""; for ((i=1;i<=\$#;i++)); do [ "\${!i}" = kind ] && { j=\$((i+1)); kind=\${!j}; }; done
case "\$1" in store) cat >"$tmp/keyring/\$kind";; lookup) [ -n "\$kind" ] && cat "$tmp/keyring/\$kind" 2>/dev/null || exit 1;; clear) rm -f "$tmp/keyring/\$kind";; esac
EOF
chmod +x "$tmp/bin/secret-tool"
# Dux Music started on demand, as its user unit would be ($FAKE_DMUSIC_LOG:
# what it was asked); not installed while $tmp/no-dux exists.
cat >"$tmp/bin/start-dux" <<EOF
#!/usr/bin/env bash
[ ! -e "$tmp/no-dux" ] || exit 5
FAKE_DMUSIC_LOG="$tmp/dux.log" setsid "$py" "$here/fake-dmusic.py" >/dev/null 2>"$tmp/dux.err" &
EOF
chmod +x "$tmp/bin/start-dux"
touch "$tmp/no-dux"
export NIXBOOK_DUX_MUSIC_START="$tmp/bin/start-dux"
export NIXBOOK_YTMUSIC_SECRET_TOOL="$tmp/bin/secret-tool" NIXBOOK_YTMUSIC_YT_DLP="$tmp/bin/yt-dlp"
ytm() { "$py" -P "$script" "$@"; }

# -- The login from a browser's cookies --------------------------------------------
# Two Zen containers: the default one with an older login, container 2 with
# a newer one (and an expired cookie, left out); a profile without a login.
mkdir -p "$tmp/home/.zen/a.default" "$tmp/home/.zen/b.other"
"$py" - "$tmp/home/.zen/a.default/cookies.sqlite" "$tmp/home/.zen/b.other/cookies.sqlite" <<'EOF'
import sqlite3, sys, time
now = int(time.time())
def db(path, rows):
    c = sqlite3.connect(path)
    c.execute("CREATE TABLE moz_cookies (name, value, host, lastAccessed, originAttributes, expiry)")
    c.executemany("INSERT INTO moz_cookies VALUES (?,?,?,?,?,?)", rows)
    c.commit()
db(sys.argv[1], [
    ("__Secure-3PAPISID", "old", ".youtube.com", 1000, "", now + 9999),
    ("SID", "oldsid", ".youtube.com", 1000, "", now + 9999),
    ("__Secure-3PAPISID", "new", ".youtube.com", 2000, "^userContextId=2", now + 9999),
    ("SID", "newsid", ".youtube.com", 2000, "^userContextId=2", now + 9999),
    ("GONE", "x", ".youtube.com", 2000, "^userContextId=2", now - 10),
    ("OTHER", "y", ".example.com", 3000, "", now + 9999),
])
db(sys.argv[2], [("PREF", "f6=1", ".youtube.com", 5000, "", now + 9999)])
EOF
logins=$(HOME="$tmp/home" NIXBOOK_YTMUSIC_COOKIE_DBS="" "$py" -P -c "
import importlib.util, json, sys
s = importlib.util.spec_from_file_location('y', '$script'); y = importlib.util.module_from_spec(s); s.loader.exec_module(y)
print(json.dumps([[sorted(c.items()), b] for c, b in y.browser_logins()], separators=(',', ':')))")
expect "login: the most recent Google login first, its container's cookies only, expired ones out" \
  '[[[["SID","newsid"],["__Secure-3PAPISID","new"]],"Zen"],[[["SID","oldsid"],["__Secure-3PAPISID","old"]],"Zen"]]' "$logins"
expect "browsers: the ones with a login" '{"browsers": ["Zen"]}' "$(HOME="$tmp/home" ytm browsers)"
expect "login: a browser without a YouTube login said" "true" \
  "$(HOME="$tmp/home" ytm login-from-browser Chrome 2>/dev/null | "$py" -c 'import json,sys; print(str("no YouTube login in Chrome" in json.load(sys.stdin)["error"]).lower())' || true)"
expect "status: signed out" "false" "$(ytm status | "$py" -c 'import json,sys; print(str(json.load(sys.stdin)["signedIn"]).lower())')"

# -- Searching YouTube Music ------------------------------------------------------------
# A fake ytmusicapi: songs (one twice, one unavailable, one not a song) and
# videos, asked with their filter; signed out it still answers.
mkdir -p "$tmp/fakeapi/ytmusicapi"
cat >"$tmp/fakeapi/ytmusicapi/__init__.py" <<'EOF'
def _r(kind, vid, title, **kw):
    return dict({"resultType": kind, "videoId": vid, "title": title, "artists": [{"name": "Artist"}],
                 "duration_seconds": 61, "thumbnails": [{"url": "https://img.example/s.jpg", "width": 60},
                                                         {"url": "https://img.example/l.jpg", "width": 120}]}, **kw)
class YTMusic:
    def __init__(self, auth=None):
        self.auth = auth
    def search(self, query, filter=None, limit=20):
        if filter == "songs":
            return [_r("song", "song1111111", query + " song", album={"name": "Album"}),
                    _r("song", "song1111111", "again"), _r("song", "gone1111111", "gone", isAvailable=False),
                    _r("album", None, "an album"), _r("song", "song2222222", "two")]
        if filter == "videos":
            return [_r("video", "video111111", query + " live")]
        raise AssertionError(filter)
    # Lyrics: timed111111 has timed ones, plain111111 only text, none1111111 none.
    def get_watch_playlist(self, vid):
        self._log("watch", vid)
        return {"lyrics": None if vid == "none1111111" else "MPLY" + vid}
    def get_lyrics(self, browse, timestamps=False):
        from types import SimpleNamespace as L
        if browse == "MPLYtimed111111" and timestamps:
            return {"hasTimestamps": True, "source": "Source: Fake", "lyrics": [
                L(text="second", start_time=20870, end_time=25170, id=2), L(text="", start_time=0, end_time=16360, id=0),
                L(text=" first ", start_time=16360, end_time=20870, id=1)]}
        return {"hasTimestamps": False, "source": "Source: Fake", "lyrics": "first\nsecond"}
    # Playlist edits, logged: PLtheirs isn't yours, dupe1111111 is already in.
    def _log(self, *what):
        import os
        with open(os.environ["FAKE_YTM_LOG"], "a") as f:
            f.write(" ".join(map(str, what)) + "\n")
    # A session gone stale (its cookie says so): refused, as YouTube Music
    # refuses a copy whose cookies the browser has rotated since.
    def _stale(self):
        return "stale" in ((self.auth or {}).get("cookie") or "")
    def get_account_info(self):
        return {"accountName": "Fake User"}
    def get_library_playlists(self, limit=None):
        return [] if self._stale() else [{"playlistId": "LM", "title": "Liked Music"}]
    def rate_song(self, vid, rating="INDIFFERENT"):
        self._log("rate", vid, rating)
    def add_playlist_items(self, pid, vids, duplicates=False):
        self._log("add", pid, ",".join(vids), duplicates)
        if self._stale():
            raise Exception("Server returned HTTP 401: Unauthorized.\nYou are not authorized to edit this playlist")
        if pid == "PLtheirs":
            return {"error": "forbidden"}
        if vids == ["dupe1111111"]:
            return {"status": "STATUS_FAILED", "actions": [{"confirmDialogEndpoint": {"content": "This song is already in the playlist"}}]}
        return {"status": "STATUS_SUCCEEDED", "playlistEditResults": []}
    # PLmine holds song1111111 twice (two items) and song2222222.
    def get_playlist(self, pid, limit=100):
        self._log("get", pid)
        if pid != "PLmine":
            return {"title": "Theirs", "tracks": [{"videoId": "song1111111", "title": "x"}]}
        return {"title": "Mine", "tracks": [
            {"videoId": "song2222222", "title": "two", "setVideoId": "SETB"},
            {"videoId": "song1111111", "title": "one", "setVideoId": "SETA"},
            {"videoId": "song1111111", "title": "one again", "setVideoId": "SETC"}]}
    def remove_playlist_items(self, pid, videos):
        self._log("remove", pid, ",".join(v["videoId"] + "/" + v["setVideoId"] for v in videos))
        return "STATUS_SUCCEEDED"
    def create_playlist(self, title, description, privacy_status="PRIVATE", video_ids=None):
        self._log("create", title, privacy_status, video_ids)
        return "PLnew123"
    def delete_playlist(self, pid):
        self._log("delete", pid)
        # What YouTube Music answers a delete: no status, only its context.
        return {"error": "forbidden"} if pid == "PLtheirs" else {"responseContext": {}}
    def edit_playlist(self, pid, title=None):
        self._log("rename", pid, title)
        return {"error": "forbidden"} if pid == "PLtheirs" else "STATUS_SUCCEEDED"
EOF
found="$(PYTHONPATH="$tmp/fakeapi" "$py" -P "$script" search persona 5 | "$py" -c 'import json,sys
a = json.load(sys.stdin)
print(a["query"], [(t["videoId"], t["kind"], t["album"], t["duration"], t["art"]) for t in a["songs"] + a["videos"]])')"
expect "search: songs then videos, each once, available ones only, art as links" \
  "persona 5 [('song1111111', 'song', 'Album', 61, 'https://img.example/l.jpg'), ('song2222222', 'song', '', 61, 'https://img.example/l.jpg'), ('video111111', 'video', '', 61, 'https://img.example/l.jpg')]" "$found"
# YouTube Music's own timed lyrics: in order, in seconds, kept once timed.
export FAKE_YTM_LOG="$tmp/lyrics-api.log"
: >"$FAKE_YTM_LOG"
ly() { PYTHONPATH="$tmp/fakeapi" "$py" -P "$script" lyrics "$@" | "$py" -c 'import json,sys
a = json.load(sys.stdin)
print(a.get("timed"), a.get("source"), [(l["time"], l["text"]) for l in a.get("lines", [])], a.get("error", "")[:5])'; }
expect "lyrics: timed lines in order, in seconds" \
  "True Source: Fake [(0.0, ''), (16.36, 'first'), (20.87, 'second')] " "$(ly timed111111)"
expect "lyrics: timed ones are kept (asked once)" \
  "True Source: Fake [(0.0, ''), (16.36, 'first'), (20.87, 'second')]  1" "$(ly timed111111) $(grep -c 'watch timed111111' "$FAKE_YTM_LOG")"
expect "lyrics: untimed text isn't lines" "False Source: Fake [] " "$(ly plain111111)"
expect "lyrics: a song without lyrics" "False  [] " "$(ly none1111111)"
expect "lyrics: not a video id, refused" "None None [] usage" "$(ly nope)"
# lyrics.py: YouTube Music's first, else lrclib's entry of the song's length
# whose timing most entries agree on.
lyrics_py="$(dirname "$script")/../src/scripts/lyrics/lyrics.py"
printf '#!/usr/bin/env bash\nPYTHONPATH="%s" exec "%s" -P "%s" "$@"\n' "$tmp/fakeapi" "$py" "$script" >"$tmp/bin/fake-ytm-lyrics"
chmod +x "$tmp/bin/fake-ytm-lyrics"
expect "lyrics.py: a YouTube Music song's own timed lyrics" "0.0§§16.36§first§20.87§second§ok" \
  "$("$py" "$lyrics_py" Title Artist 227 timed111111 "$tmp/bin/fake-ytm-lyrics")"
expect "lyrics.py: lrclib's choice by length, title and agreement" "16.3 39.4 16.3 34.9 5.0 none" "$(
  "$py" - "$lyrics_py" <<'PYEOF'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("lyrics", sys.argv[1]); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
def c(duration, start, name="Song"):
    return {"duration": duration, "trackName": name, "lines": [{"time": 0.0, "text": "♪"}, {"time": start, "text": "words"}]}
def first(cands, duration, title="Song"):
    lines = m.pick(cands, title, duration)
    return str(m._first_words(lines)) if lines else "none"
many = [c(227, 34.9), c(284, 39.4), c(227, 16.3), c(227, 16.33), c(245, 34.9), c(227, 16.32), c(227, 39.4)]
print(first(many, 227),                      # most of the 227 s entries agree on 16.3
      first(many, 284),                      # the long cut's own entry
      first([c(227, 16.3), c(227, 34.9)], 227),   # a tie: the first asked
      first([c(245, 34.9), c(300, 50.0)], 227),   # none of that length: the nearest
      first([c(227, 9.0, "Song (Live)"), c(227, 5.0)], 227),  # the exact title first
      first([], 227))
PYEOF
)"
expect "search: no words refused" "1" "$(
  PYTHONPATH="$tmp/fakeapi" "$py" -P "$script" search >/dev/null 2>&1
  echo $?
)"

# -- Adding a song to a playlist (listening along, the tab) --------------------------------
export FAKE_YTM_LOG="$tmp/ytm-edits.log"
printf '{"cookie": "SAPISID=x; __Secure-3PAPISID=x"}' >"$tmp/keyring/session"
ya() { PYTHONPATH="$tmp/fakeapi" "$py" -P "$script" "$@" 2>/dev/null; }
field() { "$py" -c 'import json,sys; print(json.load(sys.stdin)[sys.argv[1]])' "$1"; }
expect "add: into a playlist of yours, duplicates refused" '{"ok": true, "playlist": "PLmine", "videoId": "song1111111", "status": "added"}' "$(ya add PLmine song1111111)"
expect "add: a song already in it said so" "already" "$(ya add PLmine dupe1111111 | field status)"
expect "add: Liked Music likes the song" "added" "$(ya add LM song2222222 | field status)"
expect "add: a playlist that isn't yours refused" "1" "$(
  ya add PLtheirs song1111111 >/dev/null
  echo $?
)"
expect "add: ids checked before anything is asked" "1" "$(
  ya add PLmine 'not an id' >/dev/null
  echo $?
)"
expect "create: a private playlist with the song" '{"ok": true, "playlist": "PLnew123", "title": "From Victor", "videoId": "song1111111"}' "$(ya create From Victor song1111111)"
expect "edits: what YouTube Music was asked" "add PLmine song1111111 False
add PLmine dupe1111111 False
rate song2222222 LIKE
add PLtheirs song1111111 False
create From Victor PRIVATE ['song1111111']" "$(cat "$tmp/ytm-edits.log")"
# Several songs in one call (the agents' tool: one round trip, not one per song).
: >"$tmp/ytm-edits.log"
expect "add: several songs, those already in the playlist left out" \
  '{"ok": true, "playlist": "PLmine", "added": ["song3333333", "song4444444"], "already": ["song1111111"], "failed": []}' \
  "$(ya add PLmine song3333333 song1111111 song4444444 song3333333)"
expect "add: several songs liked" '["song1111111", "song2222222"]' "$(ya add LM song1111111 song2222222 | "$py" -c 'import json,sys; print(json.dumps(json.load(sys.stdin)["added"]))')"
expect "add: several into a playlist that isn't yours refused" "1" "$(
  ya add PLtheirs song3333333 song4444444 >/dev/null
  echo $?
)"
expect "create: several songs after --, a title's last word never taken for one" \
  '{"ok": true, "playlist": "PLnew123", "title": "My Programming", "videoId": "song1111111", "videos": 2}' \
  "$(ya create My Programming -- song1111111 song2222222)"
expect "create: no song after --" '{"ok": true, "playlist": "PLnew123", "title": "My Programming", "videoId": null}' "$(ya create My Programming --)"
expect "edits: several songs are one request" "get PLmine
add PLmine song3333333,song4444444 True
rate song1111111 LIKE
rate song2222222 LIKE
get PLtheirs
add PLtheirs song3333333,song4444444 True
create My Programming PRIVATE ['song1111111', 'song2222222']
create My Programming PRIVATE None" "$(cat "$tmp/ytm-edits.log")"
# -- Removing a song from a playlist (the tab) ------------------------------------------------
: >"$tmp/ytm-edits.log"
mkdir -p "$tmp/cache/nixbook-ytmusic/offline"
expect "playlist: each song's own item id kept (what removing takes)" "SETB SETA SETC" \
  "$(ya playlist PLmine | "$py" -c 'import json,sys; print(" ".join(t["setVideoId"] for t in json.load(sys.stdin)["tracks"]))')"
expect "remove: the item said" '{"ok": true, "playlist": "PLmine", "videoId": "song1111111", "status": "removed"}' "$(ya remove PLmine song1111111 SETC)"
expect "remove: the playlist's copy without that item, the other copy of the song kept" "SETB SETA" \
  "$("$py" -c 'import json,sys; print(" ".join(t["setVideoId"] for t in json.load(open(sys.argv[1]))["tracks"]))' "$(ls "$tmp"/cache/nixbook-ytmusic/offline/playlist-PLmine*.json)")"
expect "remove: no item id, the song's first one looked up" "removed" "$(ya remove PLmine song1111111 | field status)"
expect "remove: a song not in it said so" "absent" "$(ya remove PLmine dupe1111111 | field status)"
expect "remove: Liked Music takes the like back" "removed" "$(ya remove LM song2222222 | field status)"
expect "remove: ids checked before anything is asked" "1" "$(
  ya remove PLmine 'not an id' >/dev/null
  echo $?
)"
expect "remove: what YouTube Music was asked" "get PLmine
remove PLmine song1111111/SETC
get PLmine
remove PLmine song1111111/SETA
get PLmine
rate song2222222 INDIFFERENT" "$(cat "$tmp/ytm-edits.log")"
# Several songs out in one call (the agents' tool), every copy of each;
# deleting and renaming a playlist.
: >"$tmp/ytm-edits.log"
ya playlist PLmine >/dev/null
expect "remove: several songs, every copy of each, one request" \
  '{"ok": true, "playlist": "PLmine", "removed": ["song2222222", "song1111111"], "absent": ["dupe1111111"], "failed": []}' \
  "$(ya remove PLmine -- song1111111 dupe1111111 song2222222 song1111111)"
expect "remove: one song after -- answered as several" '["song2222222"]' \
  "$(ya remove PLmine -- song2222222 | "$py" -c 'import json,sys; print(json.dumps(json.load(sys.stdin)["removed"]))')"
expect "remove: the copy without the songs removed" "" \
  "$("$py" -c 'import json,sys; print(" ".join(t["setVideoId"] for t in json.load(open(sys.argv[1]))["tracks"]))' "$(ls "$tmp"/cache/nixbook-ytmusic/offline/playlist-PLmine*.json)")"
expect "rename: one of yours" '{"ok": true, "playlist": "PLmine", "title": "Night City Drive"}' "$(ya rename PLmine Night City Drive)"
expect "delete: Liked Music refused before anything is asked" "1" "$(
  ya delete LM >/dev/null
  echo $?
)"
expect "delete: a playlist that isn't yours refused" "1" "$(
  ya delete PLtheirs >/dev/null
  echo $?
)"
expect "delete: one of yours, its copy gone" "deleted none" \
  "$(ya delete PLmine | field status) $(ls "$tmp"/cache/nixbook-ytmusic/offline/playlist-PLmine*.json 2>/dev/null || echo none)"
expect "remove, rename, delete: what YouTube Music was asked" "get PLmine
get PLmine
remove PLmine song2222222/SETB,song1111111/SETA,song1111111/SETC
get PLmine
remove PLmine song2222222/SETB
rename PLmine Night City Drive
delete PLtheirs
delete PLmine" "$(cat "$tmp/ytm-edits.log")"
# Several in one run (the library read once at the end, for those YouTube
# Music answered without a status); one refused doesn't stop the others.
: >"$tmp/ytm-edits.log"
expect "delete: several in one run, each said" \
  '{"ok": false, "deleted": ["PLmine", "PLother"], "failed": {"PLtheirs": "YouTube Music didn'"'"'t delete it (is the playlist yours?)"}}' \
  "$(ya delete PLmine PLtheirs PLother PLmine)"
expect "delete: several, each asked once" "delete PLmine
delete PLtheirs
delete PLother" "$(cat "$tmp/ytm-edits.log")"
: >"$tmp/ytm-edits.log"
expect "delete: Liked Music among several refused, nothing asked" "1 0" "$(
  ya delete PLmine LM >/dev/null
  echo $? "$(wc -l <"$tmp/ytm-edits.log")"
)"
# A session gone stale: renewed from the browser it came from (Zen, its
# most recent login of the same account), then the add done.
: >"$tmp/ytm-edits.log"
printf '{"cookie": "SAPISID=stale; __Secure-3PAPISID=stale"}' >"$tmp/keyring/session"
mkdir -p "$tmp/state/nixbook-ytmusic"
printf '{"account": "Fake User", "browser": "Zen", "at": 1}' >"$tmp/state/nixbook-ytmusic/login.json"
expect "add: a stale session renewed from the browser, the song added" "added" "$(HOME="$tmp/home" ya add PLmine song1111111 | field status)"
expect "add: refused once, then done on the renewed session" "add PLmine song1111111 False
add PLmine song1111111 False" "$(cat "$tmp/ytm-edits.log")"
expect "renew: the browser's most recent login kept" "true" "$(grep -q '__Secure-3PAPISID=new' "$tmp/keyring/session" && echo true)"
printf '{"cookie": "SAPISID=stale; __Secure-3PAPISID=stale"}' >"$tmp/keyring/session"
expect "playlists: an empty library (a stale session) renewed too" "LM" \
  "$(HOME="$tmp/home" ya playlists | "$py" -c 'import json,sys; print(",".join(p["id"] for p in json.load(sys.stdin)["playlists"] if p["id"] != "_offline"))')"
printf '{"cookie": "SAPISID=stale; __Secure-3PAPISID=stale"}' >"$tmp/keyring/session"
printf '{"account": "Someone Else", "browser": "Zen", "at": 1}' >"$tmp/state/nixbook-ytmusic/login.json"
expect "renew: never another account's login" "1 true" "$(
  HOME="$tmp/home" ya add PLmine song1111111 >/dev/null
  echo "$? $(grep -q stale "$tmp/keyring/session" && echo true)"
)"
rm -f "$tmp/state/nixbook-ytmusic/login.json"
rm -f "$tmp/keyring/session"

# -- The player: Dux Music ----------------------------------------------------------
cat >"$tmp/fakeapi/ytmusicapi/__init__.py" <<'EOF'
import os
def _down():
    if os.path.exists(os.environ["FAKE_YTM_DOWN"]):
        raise ConnectionError("no network")
def _t(vid):
    return {"videoId": vid, "title": "Kept " + vid, "artists": [{"name": "Artist"}], "duration_seconds": 100,
            "thumbnails": []}
class YTMusic:
    def __init__(self, auth=None):
        pass
    # Subscriptions (the YouTube tab): logged to $FAKE_YTM_SUBS.
    def subscribe_artist(self, channelId):
        open(os.environ["FAKE_YTM_SUBS"], "a").write(f"subscribe {channelId}\n")
        return {}
    def unsubscribe_artists(self, channelIds):
        open(os.environ["FAKE_YTM_SUBS"], "a").write(f"unsubscribe {' '.join(channelIds)}\n")
        return {}
    def get_library_playlists(self, limit=None):
        _down()
        # YouTube Music answering an empty library, no error (it happens).
        if os.path.exists(os.environ["FAKE_YTM_DOWN"] + ".empty"):
            with open(os.environ["FAKE_YTM_DOWN"] + ".asked", "a") as f:
                f.write("x")
            return []
        return [{"playlistId": "PLkeep", "title": "Keep me", "count": "4", "thumbnails": []}]
    def get_playlist(self, pid, limit=None):
        _down()
        return {"title": "Keep me", "tracks": [_t("keep1111111"), _t("keep2222222"), _t("keep3333333"),
                                              _t("other111111")]}
EOF
yd() { PYTHONPATH="$tmp/fakeapi" FAKE_YTM_DOWN="$tmp/down" ytm "$@"; }
j() { "$py" -c "import json,sys; d=json.load(sys.stdin); r=d.get('result', d); print($1)"; }
asked() { grep -c "^$1" "$tmp/dux.log" || true; }
three='{"tracks":[{"videoId":"aaaaaaaaaaa"},{"videoId":"bbbbbbbbbbb"},{"videoId":"ccccccccccc"}],"index":1}'
expect "player: Dux Music not installed, said at once" "1 True" "$(
  set +e
  got=$(ytm play-tracks <<<"$three")
  echo "$? $(j '"installed" in r["error"]' <<<"$got")"
)"
# What nixbook's own player left: a kept playlist, its downloads, its Last.fm.
old="$tmp/cache/nixbook-ytmusic/offline"
mkdir -p "$old"
echo '{"limitMB": 4096, "auto": true, "kept": {"PLkeep": {"title": "Keep me"}}}' >"$tmp/state/nixbook-ytmusic/offline.json"
echo '{"songs": {"keep1111111": {"file": "keep1111111.webm", "size": 1}, "evil": {"file": "../../../outside"}}}' >"$old/index.json"
touch "$old/keep1111111.webm" "$tmp/cache/outside" "$tmp/outside"
echo '{}' >"$tmp/keyring/lastfm"
expect "old player: nothing touched while Dux Music can't take over" "1 kept" "$(
  set +e
  printf '{"cookie": "SAPISID=x; __Secure-3PAPISID=x"}' >"$tmp/keyring/session"
  ytm offline status >/dev/null
  echo "$? $([ -e "$old/keep1111111.webm" ] && [ -e "$tmp/keyring/lastfm" ] && echo kept)"
)"
rm "$tmp/no-dux"
expect "old player: its kept playlist kept by Dux Music" "3 [{'id': 'PLkeep', 'title': 'Keep me', 'total': 4, 'cached': 3}]" \
  "$(yd offline status | j 'r["count"], r["kept"]')"
expect "old player: its downloads, settings and Last.fm session gone, nothing outside its folder" "gone" "$(
  [ ! -e "$old/keep1111111.webm" ] && [ ! -e "$old/index.json" ] && [ ! -e "$tmp/state/nixbook-ytmusic/offline.json" ] &&
    [ ! -e "$tmp/keyring/lastfm" ] && [ -e "$tmp/cache/outside" ] && [ -e "$tmp/outside" ] && echo gone
)"
expect "dux: signed in with the session, once" "1 1" "$(asked 'libraries.importSession .*SAPISID=x') $(asked 'libraries.add .*ticket1')"
expect "dux: Discord and similar songs left off the first time" "1" "$(asked 'settings.set {"autoContinue": "off", "discordPresence": false}')"
expect "play: a queue from the song asked" "Playing 1 3 bbbbbbbbbbb" \
  "$(ytm play-tracks <<<"$three" | j 'r["status"], r["index"], r["count"], r["track"]["videoId"]')"
expect "play: the history setting told" "1" "$(asked 'settings.set {"reportPlays": false}')"
expect "play: a playlist by its id, its name told" "Playing 1" \
  "$(yd play PLkeep | j 'r["status"]') $(asked 'player.play .*"name": "Keep me"')"
expect "control: pause, toggle, next, previous" "Paused Playing 1 0" "$(
  echo "$(ytm control pause | j 'r["status"]')" "$(ytm control toggle | j 'r["status"]')" \
    "$(ytm control next | j 'r["index"]')" "$(ytm control previous | j 'r["index"]')"
)"
expect "control: seek, volume, shuffle, repeat in turn" "42.0 25 True Playlist Track" "$(
  echo "$(ytm control seek 42 | j 'r["position"]')" "$(ytm control volume 25 | j 'r["volume"]')" \
    "$(ytm control shuffle | j 'r["shuffle"]')" "$(ytm control repeat | j 'r["loop"]')" "$(ytm control repeat | j 'r["loop"]')"
)"
expect "control volume: over 100 refused" "volume: 0 to 100" "$(ytm control volume 120 | j 'r["error"]' || true)"
expect "control: stop, nothing loaded" "Stopped None" "$(ytm control stop | j 'r["status"], r["track"]')"
expect "offline: a playlist's songs flagged as on this computer" "[True, True, True, False] True" \
  "$(yd playlist PLkeep | j '[t["cached"] for t in r["tracks"]], r["kept"]')"
expect "playlists: 'on this computer' listed, the kept one flagged" "[('_offline', False), ('PLkeep', True)]" \
  "$(yd playlists | j '[(p["id"], p["kept"]) for p in r["playlists"]]')"
touch "$tmp/down.empty"
expect "playlists: an empty answer asked again, then the last copy (stale)" "['_offline', 'PLkeep'] True xx" \
  "$(yd playlists | j '[p["id"] for p in r["playlists"]], r.get("stale", False)') $(cat "$tmp/down.asked")"
rm "$tmp/down.empty"
expect "playlists: an empty answer doesn't overwrite the copy" "['PLkeep']" \
  "$(j '[p["id"] for p in r["playlists"]]' <"$old/playlists.json")"
touch "$tmp/down"
expect "offline: no network, the last copy of the playlists" "['_offline', 'PLkeep'] True" \
  "$(yd playlists | j '[p["id"] for p in r["playlists"]], r.get("offline", False)')"
expect "offline: no network, a playlist from its copy" "4 3 True" \
  "$(yd playlist PLkeep | j 'len(r["tracks"]), sum(t["cached"] for t in r["tracks"]), r["offline"]')"
expect "playlist: --cached, its last copy said as one; none of one never opened" "True True 0" \
  "$(yd playlist PLkeep --cached | j 'len(r["tracks"]) > 0, r["copy"]') $(yd playlist PLnever --cached | j 'len(r["tracks"])')"
expect "offline: 'on this computer', every song kept" "3 True" \
  "$(yd playlist _offline | j 'len(r["tracks"]), all(t["cached"] for t in r["tracks"])')"
rm "$tmp/down"
expect "offline: unkeep, a limit under 256 MB is 256 MB, songs played kept or not" "[] 256 True False" "$(
  echo "$(ytm offline unkeep PLkeep | j 'r["kept"]')" "$(ytm offline set limit 1 | j 'r["limitMB"]')" \
    "$(ytm offline set auto on | j 'r["auto"]')" "$(ytm offline set auto off | j 'r["auto"]')"
)"
expect "lastfm: the page to allow it, then signed in, then out" "https://www.last.fm/api/auth/?token=t True someone False" "$(
  echo "$(ytm lastfm start | j 'r["url"]')" "$(ytm lastfm finish | j 'r["on"], r["user"]')" "$(ytm lastfm forget | j 'r["on"]')"
)"
# The music plays on, for `watch` to pause below.
ytm play-tracks <<<"$three" >/dev/null

# -- YouTube's videos (the YouTube tab): yt-dlp's flat lists, and watch --------
# A yt-dlp answering --flat-playlist -J per target (videos, a duplicate, a
# channel, another site's entry, a live stream), logging its arguments and
# whether the cookie file it was given exists while it runs.
cat >"$tmp/bin/yt-dlp-feeds" <<'EOF'
#!/usr/bin/env bash
cookies=""; prev=""; target=""
for a in "$@"; do [ "$prev" = --cookies ] && cookies=$a; prev=$a; target=$a; done
{ printf '%s' "$*"; [ -n "$cookies" ] && [ -s "$cookies" ] && printf ' [cookies there]'; echo; } >>"$FEEDS_LOG"
case "$target" in
  :ytrec) cat <<'J'
{"entries": [
 {"_type": "url", "ie_key": "Youtube", "id": "home1111111", "title": "First", "channel": "Chan A", "channel_url": "https://www.youtube.com/channel/UCaaaaaaaaaaaaaaaaaaaaaa", "duration": 146, "view_count": 1200},
 {"_type": "url", "ie_key": "Youtube", "id": "home1111111", "title": "First again"},
 {"_type": "url", "ie_key": "YoutubeTab", "id": "UCchannel00000000000000", "title": "A channel"},
 {"_type": "url", "ie_key": "Youtube", "id": "live2222222", "title": "Live", "uploader": "Chan B", "live_status": "is_live"},
 {"_type": "url", "ie_key": "Vimeo", "id": "vimeo333333", "title": "Elsewhere"}]}
J
  ;;
  :ytsubs)
    if [ -z "$FAKE_SUBS" ]; then echo 'ERROR: [youtube:tab] Unable to download webpage: HTTP Error 500' >&2; exit 1; fi
    now=$(date +%s)
    cat <<J
{"entries": [
 {"_type": "url", "ie_key": "Youtube", "id": "subnew11111", "title": "Fresh", "channel": "Chan B", "channel_id": "UCbbbbbbbbbbbbbbbbbbbbbb", "timestamp": $((now - 3600))},
 {"_type": "url", "ie_key": "Youtube", "id": "subwatched1", "title": "Watched on YouTube", "channel": "Chan B", "timestamp": $((now - 7200))},
 {"_type": "url", "ie_key": "Youtube", "id": "subnew22222", "title": "Fresh too", "channel": "Chan A", "channel_id": "not-an-id"},
 {"_type": "url", "ie_key": "Youtube", "id": "subold11111", "title": "Months old", "channel": "Chan A", "timestamp": $((now - 90 * 86400))}]}
J
    ;;
  :ythis)
    if [ -n "$FAKE_NO_HISTORY" ]; then echo 'ERROR: [youtube:tab] HTTP Error 500' >&2; exit 1; fi
    echo '{"entries": [{"_type": "url", "ie_key": "Youtube", "id": "subwatched1", "title": "Watched on YouTube"}]}' ;;
  ytsearch*) echo '{"entries": [{"_type": "url", "ie_key": "Youtube", "id": "found111111", "title": "Found", "channel": "C"}]}' ;;
  https://www.youtube.com/feed/channels)
    echo '{"entries": [{"_type": "url", "ie_key": "YoutubeTab", "id": "UCbbbbbbbbbbbbbbbbbbbbbb", "title": "Chan B", "channel_url": "https://www.youtube.com/channel/UCbbbbbbbbbbbbbbbbbbbbbb", "channel_follower_count": 4200, "thumbnails": [{"url": "//yt3.example/b=s88", "width": 88}, {"url": "//yt3.example/b=s176", "width": 176}]}, {"_type": "url", "id": "not-a-channel", "title": "Odd"}]}' ;;
  https://www.youtube.com/playlist?list=UULPbbbbbbbbbbbbbbbbbbbbbb)
    echo '{"title": "Popular videos", "channel": "Chan B", "entries": [{"_type": "url", "ie_key": "Youtube", "id": "popular1111", "title": "Most viewed", "view_count": 9000000}]}' ;;
  https://www.youtube.com/@chan/shorts | https://www.youtube.com/@chan/streams | "https://www.youtube.com/@chan/search?query=two%20words")
    echo '{"channel": "Chan B", "entries": [{"_type": "url", "ie_key": "Youtube", "id": "'"$(basename "$target" | tr -dc a-z | head -c 11 | sed 's/$/xxxxxxxxxxx/' | head -c 11)"'", "title": "From '"${target##*/}"'"}]}' ;;
  https://www.youtube.com/@chan/playlists)
    echo '{"channel": "Chan B", "entries": [{"_type": "url", "ie_key": "YoutubeTab", "id": "PLplaylist01", "title": "A playlist", "thumbnails": [{"url": "https://i.ytimg.com/vi/x/hq.jpg", "width": 480}]}, {"_type": "url", "ie_key": "Youtube", "id": "notalist11", "title": "x"}]}' ;;
  https://www.youtube.com/playlist?list=PLplaylist01)
    echo '{"title": "A playlist", "playlist_count": 2, "entries": [{"_type": "url", "ie_key": "Youtube", "id": "inlist11111", "title": "In it"}]}' ;;
  https://www.youtube.com/@chan/videos | https://www.youtube.com/channel/UCbbbbbbbbbbbbbbbbbbbbbb/videos)
    echo '{"channel": "Chan B", "channel_url": "https://www.youtube.com/channel/UCbbbbbbbbbbbbbbbbbbbbbb", "channel_follower_count": 4200, "entries": [{"_type": "url", "ie_key": "Youtube", "id": "newest11111", "title": "Newest", "duration": 60}, {"_type": "url", "ie_key": "Youtube", "id": "older111111", "title": "Older"}]}' ;;
esac
EOF
chmod +x "$tmp/bin/yt-dlp-feeds"
export FEEDS_LOG="$tmp/feeds.log"
yv() { NIXBOOK_YTMUSIC_YT_DLP="$tmp/bin/yt-dlp-feeds" ytm videos "$@"; }
rm -f "$tmp/keyring/session"
expect "videos: signed out, your pages refused, saying so" "1 True" \
  "$(
    set +e
    a=$(yv home)
    echo "$? $(printf '%s' "$a" | "$py" -c 'import json,sys; print(json.load(sys.stdin).get("signedOut"))')"
  )"
expect "videos: a search answers signed out (no cookies given)" "found111111 ytsearch3:two words" \
  "$(yv search two words --count 3 | "$py" -c 'import json,sys; print(" ".join(i["id"] for i in json.load(sys.stdin)["items"]))') $(tail -1 "$FEEDS_LOG" | sed 's/.* \(ytsearch\)/\1/')"
printf '{"cookie": "SAPISID=x; __Secure-3PAPISID=x"}' >"$tmp/keyring/session"
expect "videos: home, each video once, channels and other sites out" \
  '[{"id": "home1111111", "title": "First", "channel": "Chan A", "channelUrl": "https://www.youtube.com/channel/UCaaaaaaaaaaaaaaaaaaaaaa", "channelId": "", "published": 0, "duration": 146, "views": 1200, "live": false, "upcoming": false, "thumb": "https://i.ytimg.com/vi/home1111111/mqdefault.jpg"}, {"id": "live2222222", "title": "Live", "channel": "Chan B", "channelUrl": "", "channelId": "", "published": 0, "duration": 0, "views": 0, "live": true, "upcoming": false, "thumb": "https://i.ytimg.com/vi/live2222222/mqdefault.jpg"}]' \
  "$(yv home --count 500 | "$py" -c 'import json,sys; print(json.dumps(json.load(sys.stdin)["items"], ensure_ascii=False))')"
expect "videos: the session given as a cookie file, gone after; the count capped" "--playlist-end 150 :ytrec [cookies there] none left" \
  "$(tail -1 "$FEEDS_LOG" | grep -o -- '--playlist-end 150 :ytrec \[cookies there\]') $(ls "$tmp/run/nixbook-ytmusic"/videos-cookies-* >/dev/null 2>&1 && echo left || echo none left)"
expect "videos: every list asks yt-dlp for each video's date (YouTube's \"3 days ago\")" "2" \
  "$(grep -c -- '--extractor-args youtubetab:approximate_date' "$FEEDS_LOG")"
expect "videos: --cached, the last copy at once (yt-dlp not asked)" "2 $(wc -l <"$FEEDS_LOG")" \
  "$(NIXBOOK_YTMUSIC_YT_DLP=/nonexistent ytm videos home --cached | "$py" -c 'import json,sys; print(len(json.load(sys.stdin)["items"]))') $(wc -l <"$FEEDS_LOG")"
expect "videos: --cached without a copy, empty" '{"feed": "subscriptions", "items": [], "at": 0, "none": true}' \
  "$(ytm videos subscriptions --cached)"
expect "videos: yt-dlp's error said, without its prefix" "1 YouTube didn't give your subscriptions page: [youtube:tab] Unable to download webpage: HTTP Error 500" \
  "$(
    set +e
    a=$(yv subscriptions)
    echo "$? $(printf '%s' "$a" | "$py" -c 'import json,sys; print(json.load(sys.stdin)["error"])')"
  )"
expect "videos: an unknown feed refused" "1" "$(
  set +e
  yv trending >/dev/null
  echo $?
)"
expect "videos channel: its latest videos from its Videos tab, the channel's name and link on each" \
  'Chan B 4200 newest11111,older111111 Chan B https://www.youtube.com/channel/UCbbbbbbbbbbbbbbbbbbbbbb' \
  "$(yv channel https://www.youtube.com/@chan | "$py" -c 'import json,sys; d=json.load(sys.stdin); c=d["channel"]; i=d["items"]; print(c["name"], c["followers"], ",".join(v["id"] for v in i), i[0]["channel"], i[0]["channelUrl"])')"
expect "videos channel --tab popular: YouTube's Popular videos list (UULP + the id, found from an @name)" "popular1111 Chan B" \
  "$(yv channel https://www.youtube.com/@chan --tab popular | jq -r '"\(.items[0].id) \(.channel.name)"')"
expect "videos channel --tab shorts / live: their tabs" "shorts streams" \
  "$(yv channel https://www.youtube.com/@chan --tab shorts | jq -r '.items[0].title | ltrimstr("From ")') $(yv channel https://www.youtube.com/@chan --tab live | jq -r '.items[0].title | ltrimstr("From ")')"
expect "videos channel --tab playlists: its playlists, nothing else" '[{"id":"PLplaylist01","title":"A playlist","count":0,"thumb":"https://i.ytimg.com/vi/x/hq.jpg"}]' \
  "$(yv channel https://www.youtube.com/@chan --tab playlists | jq -c .items)"
expect "videos channel --query: a search in the channel" "search?query=two%20words" \
  "$(yv channel https://www.youtube.com/@chan --query two words | jq -r '.items[0].title | ltrimstr("From ")')"
expect "videos channel --tab: an unknown tab refused" "1" "$(
  set +e
  yv channel https://www.youtube.com/@chan --tab trending >/dev/null
  echo $?
)"
expect "videos playlist: its videos, its title and size" "inlist11111 A playlist 2" \
  "$(yv playlist PLplaylist01 | jq -r '"\(.items[0].id) \(.playlist.title) \(.playlist.count)"')"
expect "videos channel: not a YouTube channel's link, refused" "1" "$(
  set +e
  yv channel https://example.com/@chan >/dev/null
  echo $?
)"
expect "videos channels: the channels you're subscribed to, their picture's largest size" \
  '[{"id": "UCbbbbbbbbbbbbbbbbbbbbbb", "name": "Chan B", "url": "https://www.youtube.com/channel/UCbbbbbbbbbbbbbbbbbbbbbb", "followers": 4200, "avatar": "https://yt3.example/b=s176"}]' \
  "$(yv channels | "$py" -c 'import json,sys; print(json.dumps(json.load(sys.stdin)["channels"]))')"
expect "videos channels: --cached, the last copy at once" "1" \
  "$(NIXBOOK_YTMUSIC_YT_DLP=/nonexistent ytm videos channels --cached | "$py" -c 'import json,sys; print(len(json.load(sys.stdin)["channels"]))')"
# Subscribing to a channel (the fake ytmusicapi logs it); the kept list follows.
subs() { PYTHONPATH="$tmp/fakeapi" FAKE_YTM_SUBS="$tmp/subs.log" ytm videos "$@"; }
expect "videos subscribe: a channel id only" "1" "$(
  set +e
  subs subscribe https://www.youtube.com/@chan >/dev/null 2>&1
  echo $?
)"
expect "videos subscribe: through ytmusicapi, the kept list has it first" "true subscribe UCcccccccccccccccccccccc UCcccccccccccccccccccccc" \
  "$(subs subscribe UCcccccccccccccccccccccc 2>/dev/null | jq -r .subscribed) $(tail -n1 "$tmp/subs.log") $(ytm videos channels --cached | jq -r '.channels[0].id')"
expect "videos unsubscribe: through ytmusicapi, out of the kept list" "false unsubscribe UCcccccccccccccccccccccc 0" \
  "$(subs unsubscribe UCcccccccccccccccccccccc 2>/dev/null | jq -r .subscribed) $(tail -n1 "$tmp/subs.log") $(ytm videos channels --cached | jq '[.channels[] | select(.id == "UCcccccccccccccccccccccc")] | length')"
# New: the subscriptions' videos not seen yet (not in the watch history, not
# opened with watch, not marked seen), the last 30 days.
expect "videos new: signed out, refused" "1 true" \
  "$(
    set +e
    mv "$tmp/keyring/session" "$tmp/session.away"
    a=$(FAKE_SUBS=1 yv new)
    echo "$? $(printf '%s' "$a" | jq -r .signedOut)"
    mv "$tmp/session.away" "$tmp/keyring/session"
  )"
expect "videos new: watched on YouTube and months-old videos out; dates asked for; the channel's id" \
  "subnew11111,subnew22222 UCbbbbbbbbbbbbbbbbbbbbbb| true --playlist-end 300 :ythis" \
  "$(FAKE_SUBS=1 yv new | jq -r '"\([.items[].id] | join(",")) \(.items[0].channelId)|\(.items[1].channelId)"') $(grep -q 'approximate_date --playlist-end 60 :ytsubs' "$FEEDS_LOG" && echo true) $(grep -o -- '--playlist-end 300 :ythis' "$FEEDS_LOG" | tail -1)"
expect "videos new: the watch history remembered (seen once it scrolls out of it)" "subnew11111,subnew22222" \
  "$(FAKE_SUBS=1 FAKE_NO_HISTORY=1 yv new | jq -r '[.items[].id] | join(",")')"
expect "videos new: without the history, said" "true" \
  "$(FAKE_SUBS=1 FAKE_NO_HISTORY=1 yv new | jq '.historyError != null')"
expect "videos seen: out of New, the kept copy too (--cached)" "1 subnew22222" \
  "$(ytm videos seen subnew11111 | jq -r .seen) $(NIXBOOK_YTMUSIC_YT_DLP=/nonexistent ytm videos new --cached | jq -r '[.items[].id] | join(",")')"
expect "videos seen: not a video id, refused" "1" "$(
  set +e
  ytm videos seen 'bad id' >/dev/null
  echo $?
)"
expect "videos seen --all: every video New shows" "1 0" \
  "$(ytm videos seen --all | jq -r .seen) $(ytm videos new --cached | jq '.items | length')"

# One video (a pasted link) through oEmbed (urlopen stubbed: no network here).
expect "videos video: a pasted link's title and channel through oEmbed; its id alone when unknown" \
  "Found It|Chan B|https://www.youtube.com/@chan|True |False" \
  "$("$py" -c "
import importlib.util, io, json, sys, contextlib
s = importlib.util.spec_from_file_location('y', '$script'); y = importlib.util.module_from_spec(s); s.loader.exec_module(y)
def answer(req, timeout=0):
    if 'nobody00000' in req.full_url: raise OSError('404')
    return io.BytesIO(json.dumps({'title': 'Found It', 'author_name': 'Chan B', 'author_url': 'https://www.youtube.com/@chan'}).encode())
y.urllib.request.urlopen = answer
res = []
for vid in ('home1111111', 'nobody00000'):
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf):
        try: y.cmd_videos(['video', vid])
        except SystemExit: pass
    d = json.loads(buf.getvalue()); i = d['items'][0]
    res.append(f\"{i['title']}|{i['channel']}|{i['channelUrl']}|{d['found']}\" if i['title'] else f\"|{d['found']}\")
print(' '.join(res))
")"
# A video's channel through oEmbed (urlopen stubbed: no network here).
expect "videos channel: a video's channel found through oEmbed; nothing when it can't say" \
  "https://www.youtube.com/@chan|" \
  "$("$py" -c "
import importlib.util, io, json
s = importlib.util.spec_from_file_location('y', '$script'); y = importlib.util.module_from_spec(s); s.loader.exec_module(y)
def answer(req, timeout=0):
    if 'nobody00000' in req.full_url: raise OSError('404')
    return io.BytesIO(json.dumps({'author_url': 'https://www.youtube.com/@chan'}).encode())
y.urllib.request.urlopen = answer
print(y.channel_of_video('home1111111') + '|' + y.channel_of_video('nobody00000'))
")"
# watch: the mpv on PATH (the user's, their config), its yt-dlp hook given
# this yt-dlp; a bad id refused before anything starts.
cat >"$tmp/bin/mpv" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >"$tmp/mpv-argv"
EOF
chmod +x "$tmp/bin/mpv"
PATH="$tmp/bin:$PATH" NIRI_SOCKET='' ytm watch home1111111 --start 42 --volume 35 >/dev/null
expect "watch: the user's mpv, the video, from the time and at the volume asked" \
  "--script-opts-append=ytdl_hook-ytdl_path=$tmp/bin/yt-dlp --script-opts-append=ytdl_hook-force_all_formats=no --curl-enabled=no --demuxer-lavf-probe-info=no --force-window=immediate --window-maximized=yes --start=42 --volume=35 --input-ipc-server=$tmp/run/nixbook-ytmusic/video-PID.sock https://www.youtube.com/watch?v=home1111111" \
  "$(sed 's/video-[0-9]*\.sock/video-PID.sock/' "$tmp/mpv-argv")"
expect "watch: the music paused for the video" "paused" "$(ytm status | j 'r["player"]["status"].lower()')"
# What mpv asks YouTube with (scripts/ytdl.sh): one client first, yt-dlp's own
# way when that gives nothing; ready ahead, then served once, only to the same
# question; anything but a YouTube video goes to yt-dlp as it is.
cat >"$tmp/bin/yt-dlp-video" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >>"$tmp/ytdl.log"
case "\$*" in *player_client*agelocked11*) echo nope >&2; exit 1;; esac
# (Direct links beside the HLS ones, a sound without its codec.)
echo '{"id": "x", "formats": [{"format_id": "251", "protocol": "https"}, {"format_id": "234", "protocol": "m3u8_native", "vcodec": "none"}], "requested_formats": [{"format_id": "234", "protocol": "m3u8_native", "vcodec": "none"}]}'
EOF
chmod +x "$tmp/bin/yt-dlp-video"
ytdl() { NIXBOOK_YTMUSIC_YT_DLP="$tmp/bin/yt-dlp-video" bash "$here/../scripts/ytdl.sh" "$@"; }
n() { wc -l <"$tmp/ytdl.log"; }
w="https://www.youtube.com/watch?v="
: >"$tmp/ytdl.log"
ytdl --ready early111111
expect "ytdl: nothing asked ahead before mpv's own question is known" "0" "$(n)"
expect "ytdl: its HLS streams alone, the sound's codec said" '["234"] mp4a.40.2' \
  "$(ytdl -J --format best -- "${w}video111111" | jq -r '"\([.formats[].format_id]) \(.requested_formats[0].acodec)"')"
expect "ytdl: one client asked, for HLS" "--extractor-args youtube:player_client=visionos -J --format bv*[protocol^=m3u8]+ba[protocol^=m3u8] -- ${w}video111111" "$(cat "$tmp/ytdl.log")"
ytdl -J --format best -- "${w}agelocked11" >/dev/null
expect "ytdl: yt-dlp's own way when that client gives nothing" "-J --format best -- ${w}agelocked11" "$(tail -1 "$tmp/ytdl.log")"
before=$(n)
ytdl --ready video222222
ytdl --ready video222222
expect "ytdl: ready ahead, asked once" "1" "$(($(n) - before))"
expect "ytdl: served as it was, yt-dlp not asked" "x 0" \
  "$(ytdl -J --format best -- "${w}video222222" | jq -r .id) $(($(n) - before - 1))"
ytdl -J --format best -- "${w}video222222" >/dev/null
expect "ytdl: once only, then asked anew" "2" "$(($(n) - before))"
ytdl --ready video333333
ytdl -J --format worst -- "${w}video333333" >/dev/null
expect "ytdl: another question isn't given that answer" "1" "$(($(grep -c video333333 "$tmp/ytdl.log") - 1))"
ytdl -J -- https://vimeo.com/1 >/dev/null
expect "ytdl: another site as it is" "-J -- https://vimeo.com/1" "$(tail -1 "$tmp/ytdl.log")"
# Where a video was left: resumed there unless told where to start.
printf '{"videos": {"home1111111": {"pos": 125.4, "len": 600, "at": %s}}}' "$(date +%s)" \
  >"$tmp/state/nixbook-ytmusic/video-positions.json"
PATH="$tmp/bin:$PATH" NIRI_SOCKET='' ytm watch home1111111 >/dev/null
expect "watch: resumed where it was left" "1" "$(grep -c -- '--start=125 ' "$tmp/mpv-argv")"
PATH="$tmp/bin:$PATH" NIRI_SOCKET='' ytm watch home1111111 --start 0 >/dev/null
expect "watch: --start wins over where it was left" "0" "$(grep -c -- '--start=' "$tmp/mpv-argv")"
expect "watch: the video seen (out of New)" "true" \
  "$(jq '.seen | has("home1111111")' "$tmp/state/nixbook-ytmusic/videos-seen.json")"
expect "watch: not a video id, refused" "1" "$(
  set +e
  PATH="$tmp/bin:$PATH" ytm watch 'bad id' >/dev/null
  echo $?
)"

# video-window: under niri, the column of each window the process opens is
# maximized (Mod+Z's action), once; not a window already there, a floating
# one or another process's. A stand-in for niri's socket: the first
# connection gets the events, the others' requests are kept.
niri_sock="$tmp/niri.sock"
sleep 30 &
video_pid=$!
python3 - "$niri_sock" "$video_pid" "$tmp/niri-requests" <<'EOF' &
import json, socket, sys, time
path, pid, log = sys.argv[1], int(sys.argv[2]), sys.argv[3]
s = socket.socket(socket.AF_UNIX); s.bind(path); s.listen(4)
c, _ = s.accept()
assert c.makefile().readline().strip() == '"EventStream"'
def say(event): c.sendall(json.dumps(event).encode() + b"\n")
c.sendall(b'{"Ok":"Handled"}\n')
say({"WindowsChanged": {"windows": [{"id": 1, "pid": pid, "is_focused": True, "is_floating": False}]}})
say({"WindowOpenedOrChanged": {"window": {"id": 1, "pid": pid, "is_focused": True, "is_floating": False}}})   # already there
say({"WindowOpenedOrChanged": {"window": {"id": 2, "pid": 1, "is_focused": True, "is_floating": False}}})     # not its window
say({"WindowOpenedOrChanged": {"window": {"id": 3, "pid": pid, "is_focused": True, "is_floating": True}}})    # floating
say({"WindowOpenedOrChanged": {"window": {"id": 4, "pid": pid, "is_focused": True, "is_floating": False}}})   # maximized
say({"WindowOpenedOrChanged": {"window": {"id": 4, "pid": pid, "is_focused": True, "is_floating": False}}})   # once
say({"WindowOpenedOrChanged": {"window": {"id": 5, "pid": pid, "is_focused": False, "is_floating": False}}})  # when it gets the focus
say({"WindowFocusChanged": {"id": 5}})
s.settimeout(3)
with open(log, "w") as out:
    try:
        while True:
            r, _ = s.accept()
            out.write(r.makefile().readline()); out.flush()
            r.sendall(b'{"Ok":"Handled"}\n'); r.close()
    except TimeoutError:
        pass
EOF
niri_pid=$!
for _ in $(seq 1 100); do
  [ -S "$niri_sock" ] && break
  sleep 0.05
done
NIRI_SOCKET=$niri_sock ytm video-window "$video_pid" &
window_pid=$!
wait "$niri_pid"
expect "video-window: its new tiled windows' columns maximized, each once" \
  '{"Action":{"MaximizeColumn":{}}} {"Action":{"MaximizeColumn":{}}}' "$(paste -sd' ' "$tmp/niri-requests")"
kill "$video_pid" 2>/dev/null || true
wait "$window_pid" 2>/dev/null
expect "video-window: ends with the process (or niri)" "0" "$?"
# watch under niri: mpv isn't asked to maximize (niri's maximize-to-edges).
PATH="$tmp/bin:$PATH" NIRI_SOCKET="$tmp/no-such.sock" ytm watch home1111111 >/dev/null
expect "watch under niri: the column is maximized instead of mpv's own request" "0" \
  "$(grep -c -- '--window-maximized' "$tmp/mpv-argv")"

# The account's history (WatchHistory): the player answer's tracking links,
# the playback ping once it really played, the stretch heard since the last
# ping, `final=1` (YouTube: the whole video watched) only past 90 %.
cat >"$tmp/history-test.py" <<'PY'
import importlib.util, os, sys, time, urllib.parse
spec = importlib.util.spec_from_file_location("ytm", sys.argv[1])
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
sent = []
m.session = lambda: "SAPISID=x; __Secure-3PAPISID=y"
TRACKING = {"videostatsPlaybackUrl": {"baseUrl": "https://s.youtube.com/api/stats/playback?docid={}"},
            "videostatsWatchtimeUrl": {"baseUrl": "https://s.youtube.com/api/stats/watchtime?docid={}"}}


asked = []


def player(vid, cookie):
    asked.append(vid)
    return {"videoDetails": {"lengthSeconds": "200"},
            "playbackTracking": {k: {"baseUrl": v["baseUrl"].format(vid)} for k, v in TRACKING.items()}}


def ping(url, cookie):
    q = urllib.parse.parse_qs(urllib.parse.urlparse(url).query)
    sent.append(url.split("?")[0].rsplit("/", 1)[1] + ":" + ",".join(
        f"{k}={q[k][0]}" for k in ("docid", "st", "et", "final") if k in q))


m.youtube_player, m.youtube_ping = player, ping
h = m.WatchHistory()
if sys.argv[2] == "off":
    h.begin("vidAAAAAAAA")
    h.progress(30, final=True)
    time.sleep(0.5)
    print("asked" if asked or sent else "never asked")
    sys.exit(0)
for step in (lambda: h.begin("vidAAAAAAAA"),
             lambda: h.progress(3, final=True),     # too short: nothing
             lambda: h.progress(30, final=True),    # a pause: played, 0 → 30
             lambda: h.progress(40),                # within a minute: nothing
             lambda: h.progress(90, final=True),    # stopped: 30 → 90, not watched
             lambda: h.begin("vidBBBBBBBB"),
             lambda: h.progress(185, final=True)):  # past 90 %: watched
    step()
    time.sleep(0.3)
print(" ".join(sent))
# A video left before HISTORY_MIN: its player answer never asked. One that
# played to its end without a ping: asked then, and watched.
sent.clear()
for step in (lambda: h.begin("vidCCCCCCCC"), lambda: h.progress(3, final=True),
             lambda: h.begin("vidDDDDDDDD"), lambda: h.progress(200, final=True)):
    step()
    time.sleep(0.3)
print(" ".join(asked), "|", " ".join(sent))
# Tracking links: the session goes only to YouTube's own hosts.
print(" ".join(str(bool(m.youtube_link(u))) for u in (
    "https://s.youtube.com/api/stats/playback?x=1", "https://music.youtube.com/api/stats/watchtime",
    "https://youtube.com/api/stats/x", "https://s.youtube.com.evil.example/api", "http://s.youtube.com/api",
    "https://evil.example/?u=https://s.youtube.com/", "https://notyoutube.com/api")))
# Turned off while a video plays: nothing more is sent for it.
sent.clear()
h.begin("vidEEEEEEEE")
h.progress(30, final=True)
time.sleep(0.3)
before = len(sent)
os.environ["NIXBOOK_YTMUSIC_HISTORY"] = "0"
h.progress(60, final=True)
time.sleep(0.3)
print(before, len(sent))
m.save_position("vidAAAAAAAA", 90, 200)
m.save_position("vidBBBBBBBB", 190, 200)
m.save_position("vidCCCCCCCC", 4, 200)
print(m.saved_position("vidAAAAAAAA"), m.saved_position("vidBBBBBBBB"), m.saved_position("vidCCCCCCCC"),
      m.saved_position("vidDDDDDDDD"))
PY
history="$(NIXBOOK_YTMUSIC_HISTORY=1 "$py" -P "$tmp/history-test.py" "$script" on)"
expect "history: played once heard, the stretch since the last ping, watched only near the end" \
  "playback:docid=vidAAAAAAAA watchtime:docid=vidAAAAAAAA,st=0.000,et=30.000 watchtime:docid=vidAAAAAAAA,st=30.000,et=90.000 playback:docid=vidBBBBBBBB watchtime:docid=vidBBBBBBBB,st=0.000,et=185.000,final=1" \
  "$(head -1 <<<"$history")"
expect "history: the player answer asked only once something is sent; a video played to its end without a ping, watched" \
  "vidAAAAAAAA vidBBBBBBBB vidDDDDDDDD | playback:docid=vidDDDDDDDD watchtime:docid=vidDDDDDDDD,st=0.000,et=199.000,final=1" \
  "$(sed -n 2p <<<"$history")"
expect "history: tracking links kept only for YouTube's hosts (the session goes with them)" \
  "True True True False False False False" "$(sed -n 3p <<<"$history")"
expect "history: turned off while a video plays, nothing more sent" "2 2" "$(sed -n 4p <<<"$history")"
expect "positions: resumed where left, not finished nor barely started ones" "90 0 0 0" "$(tail -1 <<<"$history")"
expect "history off: YouTube never asked" "never asked" \
  "$(NIXBOOK_YTMUSIC_HISTORY=0 "$py" -P "$tmp/history-test.py" "$script" off 2>/dev/null)"

# watch's video followed (video_history): every request of a look sent at
# once, only `path` and `pause` while it is paused, its position saved every
# POSITION_EVERY s of playing, at once on a pause, and at the end.
cat >"$tmp/video-history-test.py" <<'PY'
import importlib.util, json, os, socket, sys, threading
spec = importlib.util.spec_from_file_location("ytm", sys.argv[1])
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
m.VIDEO_POLL = 0.02
saves, asked = [], []
m.save_position = lambda vid, pos, length: saves.append(f"{vid}@{pos:g}")
# (paused, time-pos) per look; the connection closed after the last.
frames = [(False, 10), (False, 30), (False, 75), (True, 80), (True, 80), (True, 80), (False, 85), (False, 100)]
path = os.path.join(sys.argv[2], "mpv.sock")
srv = socket.socket(socket.AF_UNIX)
srv.bind(path)
srv.listen(1)


def serve():
    conn, _ = srv.accept()
    frame, buf = -1, b""
    while True:
        chunk = conn.recv(65536)
        if not chunk:
            return
        buf += chunk
        while b"\n" in buf:
            line, buf = buf.split(b"\n", 1)
            msg = json.loads(line)
            prop = msg["command"][1]
            if prop == "path":
                frame += 1
                if frame == len(frames):
                    conn.close()
                    return
            asked.append(prop)
            paused, pos = frames[frame]
            data = {"path": "https://www.youtube.com/watch?v=vidAAAAAAAA", "pause": paused, "time-pos": pos,
                    "duration": 200, "eof-reached": False}[prop]
            conn.sendall(json.dumps({"request_id": msg["request_id"], "error": "success", "data": data}).encode() + b"\n")


threading.Thread(target=serve, daemon=True).start()
m.video_history("vidAAAAAAAA", path)
print(" ".join(saves), "|", asked.count("time-pos"), asked.count("pause"))
PY
mkdir -p "$tmp/vh"
expect "video_history: saved after a minute played, at a pause and at the end; only pause asked while paused" \
  "vidAAAAAAAA@75 vidAAAAAAAA@80 vidAAAAAAAA@100 | 6 8" \
  "$(NIXBOOK_YTMUSIC_HISTORY=0 "$py" -P "$tmp/video-history-test.py" "$script" "$tmp/vh" 2>&1)"

# -- Pictures ------------------------------------------------------------------------
covers=$("$py" -P - "$script" <<'EOF'
import importlib.util, sys, time
spec = importlib.util.spec_from_file_location("ytm", sys.argv[1])
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)

class Reply:
    def __enter__(self): return self
    def __exit__(self, *a): pass
    def read(self, n): time.sleep(0.05); return b"jpg"
m.urllib.request.urlopen = lambda *a, **k: Reply()
got = m.with_thumbs([{"_art": "https://x.example/a=w1-h1"} for _ in range(6)])
print(sum(1 for t in got if t["thumb"]))
EOF
)
expect "pictures: one shared by six songs, had by each" "6" "$covers"

# -- Kept warm ------------------------------------------------------------------------
warm=$(
  printf '%s\n' '{"id": 1, "args": ["status"]}' 'not json' '{"id": 2, "args": ["nope"]}' \
    '{"id": 3, "args": ["videos", "search"]}' | "$py" -P "$script" warm 2>/dev/null | jq -cs \
      '[.[0].ready, (.[1:] | sort_by(.id) | map([.id, .code, (.out | (fromjson? // {}) | has("signedIn"), has("error"))]))]'
)
expect "warm: each request answered by itself, its code kept, the rest left out" \
  '[true,[[1,0,true,false],[2,2,false,false],[3,1,false,true]]]' "$warm"

if [ "$failures" -gt 0 ]; then
  echo "$failures failure(s)"
  exit 1
fi
echo "all nixbook-ytmusic tests passed"
