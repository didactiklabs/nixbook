#!/usr/bin/env python3
"""nixbook-ytmusic: your YouTube Music library and YouTube's videos.

Your library from your browser's YouTube Music session, played by Dux Music
(dux_music.py: its player goes on without its window, keeps songs for
offline listening and scrobbles to Last.fm). nixbook-shell's side panel
lists your playlists with it.

  nixbook-ytmusic browsers             the browsers with a YouTube login
  nixbook-ytmusic login-from-browser [BROWSER]
                                       a browser's YouTube session (its
                                       cookies) into the keyring, checked:
                                       the most recent login, or BROWSER's
                                       (Zen, Firefox, LibreWolf, Floorp,
                                       Waterfox, Mullvad Browser, Chrome,
                                       Chromium, Brave, Vivaldi, Edge, Opera,
                                       Thorium; Flatpak and Snap ones too),
                                       or the YouTube Music app's own
  nixbook-ytmusic status               signed in as whom, the player, Last.fm
  nixbook-ytmusic forget               the session out of the keyring
  nixbook-ytmusic playlists            your playlists (Liked Music first), JSON
  nixbook-ytmusic playlist ID          its songs, JSON
  nixbook-ytmusic search WORDS...      songs and videos found on YouTube
                                       Music, JSON
  nixbook-ytmusic lyrics VIDEO         YouTube Music's own timed lyrics of a
                                       song, JSON {timed, source, lines:
                                       [{time, text}]} (no sign-in needed;
                                       timed ones are kept)
  nixbook-ytmusic add PLAYLIST VIDEO   a song into one of your playlists
                                       (LM, Liked Music: the song liked)
  nixbook-ytmusic remove PLAYLIST VIDEO [SET_VIDEO]
                                       a song out of one of your playlists
                                       (LM: the like taken back)
  nixbook-ytmusic remove PLAYLIST [--] VIDEO VIDEO...
                                       several songs out, every copy of each
  nixbook-ytmusic delete PLAYLIST...   your playlists deleted (no undo)
  nixbook-ytmusic rename PLAYLIST TITLE...
                                       one of your playlists renamed
  nixbook-ytmusic create TITLE... [VIDEO]
                                       a new private playlist (with a song)
  nixbook-ytmusic play ID [--index N] [--shuffle]
                                       a playlist, from its song N
  nixbook-ytmusic play-tracks          {tracks, index, shuffle} on stdin
  nixbook-ytmusic play-id VIDEO [--start SECONDS]
  nixbook-ytmusic control play|pause|toggle|next|previous|stop|seek S|volume 0-100
                       shuffle [on|off|toggle]  repeat [none|playlist|track|cycle]
  nixbook-ytmusic offline status|keep ID|unkeep ID|set limit MB|
                       set auto on|off|clear [--all]
                                       songs kept on this computer, by Dux
                                       Music: a playlist kept whole, the
                                       songs played (auto), up to the limit
  nixbook-ytmusic lastfm start|finish|status|forget
                                       Dux Music's Last.fm sign-in: start
                                       gives the page where you allow it,
                                       finish once allowed
  nixbook-ytmusic videos home|subscriptions [--count N] [--cached]
  nixbook-ytmusic videos new [--count N] [--cached]
                                       your subscriptions' videos you haven't
                                       seen yet (not in YouTube's watch
                                       history, not opened with watch, not
                                       marked seen), newest first, the last
                                       30 days ({published}: approximate)
  nixbook-ytmusic videos seen ID...|--all
                                       out of New (--all: every one it shows)
  nixbook-ytmusic videos search WORDS... [--count N]
  nixbook-ytmusic videos channel URL|VIDEO [--tab latest|popular|shorts|live|playlists]
                       [--query WORDS...] [--count N]
                                       a channel's tab (latest: its Videos,
                                       popular: its most viewed, shorts,
                                       live: its streams, playlists: its
                                       playlists {id, title, thumb}), or a
                                       search in the channel (--query)
  nixbook-ytmusic videos playlist ID [--count N]
                                       a playlist's videos
  nixbook-ytmusic videos channels [--cached]
  nixbook-ytmusic videos video ID      one video (a pasted link): its title
                                       and channel, through YouTube's oEmbed
  nixbook-ytmusic videos subscribe|unsubscribe CHANNEL_ID
                                       subscribe to a channel (UC…), or no
                                       longer (the same subscriptions as
                                       YouTube's own)
                                       YouTube's videos (www.youtube.com, the
                                       same session): your home page, your
                                       subscriptions' latest, a search; JSON
                                       ({feed, items: [{id, title, channel,
                                       channelUrl, duration, views, live,
                                       thumb}]}), a channel's latest videos
                                       (newest first; {channel: {name, url,
                                       followers}}), the channels you're
                                       subscribed to ({channels: [{id, name,
                                       url, followers, avatar}]}); --cached:
                                       the last copy, at once
  nixbook-ytmusic watch VIDEO [--start SECONDS] [--volume 0-100]
                                       a YouTube video in mpv (yours: your
                                       config), the music paused;
                                       its window as wide as the work area;
                                       from where it was left unless --start;
                                       in your YouTube history (the shell
                                       setting media.youtubeHistory)
  nixbook-ytmusic video-ready VIDEO    what mpv will ask YouTube for that
                                       video asked now (20 minutes): it
                                       opens at once
  nixbook-ytmusic video-window PID     under niri, until process PID ends:
                                       the column of each window it opens is
                                       maximized (what Mod+Z does)

The session lives in the keyring (secret-tool, service=nixbook-ytmusic, kind
session), never in a file but the cookie file yt-dlp reads while it lists
your videos ($XDG_RUNTIME_DIR, 0600, removed after). Dux Music is given it
the first time something plays.
"""

import concurrent.futures
import contextlib
import glob
import hashlib
import json
import os
import random
import re
import shutil
import socket
import sqlite3
import subprocess
import sys
import tempfile
import threading
import time
import urllib.parse
import urllib.request

APP = "nixbook-ytmusic"
SECRET_TOOL = os.environ.get("NIXBOOK_YTMUSIC_SECRET_TOOL", "secret-tool")
MPV = os.environ.get("NIXBOOK_YTMUSIC_MPV", "mpv")
YT_DLP = os.environ.get("NIXBOOK_YTMUSIC_YT_DLP", "yt-dlp")
# The same for a video mpv opens, sooner (ytdl.sh).
YTDL = os.environ.get("NIXBOOK_YTMUSIC_YTDL", YT_DLP)
# YouTube signs a stream's link for the address that asked for it. yt-dlp
# (Python) connects in the system's address order, which puts IPv4 before a
# private (ULA, NAT66) IPv6 address; mpv's libcurl stream prefers IPv6 all
# the same, and YouTube answered its requests 403: mpv quit at once. ffmpeg's
# HTTP follows the system's order, as yt-dlp does.
MPV_NETWORK = ["--curl-enabled=no"]
VIDEO_ID = re.compile(r"^[A-Za-z0-9_-]{11}$")
PLAYLIST_ID = re.compile(r"^[A-Za-z0-9_-]{2,64}$")
UA = ("Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) "
      "Chrome/140.0.0.0 Safari/537.36")
MAX_TRACKS = 1000


class Error(Exception):
    pass


# -- paths ------------------------------------------------------------------
def runtime_dir():
    base = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
    d = os.path.join(base, APP)
    os.makedirs(d, mode=0o700, exist_ok=True)
    os.chmod(d, 0o700)
    return d


def state_dir():
    base = os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state")
    d = os.path.join(base, APP)
    os.makedirs(d, mode=0o700, exist_ok=True)
    return d


def cache_dir(*sub):
    base = os.environ.get("XDG_CACHE_HOME") or os.path.join(os.path.expanduser("~"), ".cache")
    d = os.path.join(base, APP, *sub)
    os.makedirs(d, exist_ok=True)
    return d


def read_json(path, default=None):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return default


def write_private(path, payload):
    tmp = f"{path}.{os.getpid()}.tmp"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(payload, f)
    os.replace(tmp, path)


def out(obj, code=0):
    print(json.dumps(obj, ensure_ascii=False))
    sys.exit(code)


# -- keyring ----------------------------------------------------------------
def keyring_get(kind):
    try:
        got = subprocess.run([SECRET_TOOL, "lookup", "service", APP, "kind", kind], capture_output=True,
                             text=True, timeout=15, stdin=subprocess.DEVNULL)
    except (OSError, subprocess.TimeoutExpired):
        return None
    if got.returncode != 0 or not got.stdout.strip():
        return None
    try:
        return json.loads(got.stdout)
    except ValueError:
        return None


def keyring_set(kind, label, value):
    secret = json.dumps(value)
    try:
        stored = subprocess.run([SECRET_TOOL, "store", f"--label={label}", "service", APP, "kind", kind],
                                input=secret, text=True, capture_output=True, timeout=30)
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise Error(f"couldn't save it in the keyring: {exc}") from None
    if stored.returncode != 0:
        raise Error("couldn't save it in the keyring: " + stored.stderr.strip()[:200])


def keyring_clear(kind):
    try:
        subprocess.run([SECRET_TOOL, "clear", "service", APP, "kind", kind], capture_output=True, timeout=15,
                       stdin=subprocess.DEVNULL)
    except (OSError, subprocess.TimeoutExpired):
        pass


# -- the browser's YouTube session ------------------------------------------
# Where the browsers keep their cookies (under the home), Zen first. The
# Firefox family stores them in clear; the Chromium family encrypts them with
# a key from the keyring. (As seerr-mcp's login-from-browser, which reads one
# site's session cookie; here every cookie of YouTube's, one login's set.)
FIREFOX_DBS = [("Zen", ".zen/*/cookies.sqlite"), ("Zen", ".config/zen/*/cookies.sqlite"),
               ("Zen", ".var/app/app.zen_browser.zen/.zen/*/cookies.sqlite"),
               ("Firefox", ".mozilla/firefox/*/cookies.sqlite"),
               ("Firefox", ".config/mozilla/firefox/*/cookies.sqlite"),
               ("Firefox", ".var/app/org.mozilla.firefox/.mozilla/firefox/*/cookies.sqlite"),
               ("Firefox", "snap/firefox/common/.mozilla/firefox/*/cookies.sqlite"),
               ("LibreWolf", ".librewolf/*/cookies.sqlite"),
               ("LibreWolf", ".var/app/io.gitlab.librewolf-community/.librewolf/*/cookies.sqlite"),
               ("Floorp", ".floorp/*/cookies.sqlite"), ("Waterfox", ".waterfox/*/cookies.sqlite"),
               ("Mullvad Browser", ".mullvad-browser/*/cookies.sqlite")]
CHROMIUM_DIRS = [("Chrome", ".config/google-chrome", ["chrome"]),
                 ("Chrome Beta", ".config/google-chrome-beta", ["chrome"]),
                 ("Chrome Dev", ".config/google-chrome-unstable", ["chrome"]),
                 ("Chrome", ".var/app/com.google.Chrome/config/google-chrome", ["chrome"]),
                 ("Chromium", ".config/chromium", ["chromium"]),
                 ("Chromium", ".var/app/org.chromium.Chromium/config/chromium", ["chromium"]),
                 ("Chromium", "snap/chromium/common/chromium", ["chromium"]),
                 ("Brave", ".config/BraveSoftware/Brave-Browser", ["brave"]),
                 ("Brave", ".var/app/com.brave.Browser/config/BraveSoftware/Brave-Browser", ["brave"]),
                 ("Vivaldi", ".config/vivaldi", ["chrome", "vivaldi"]),
                 ("Edge", ".config/microsoft-edge", ["chromium", "microsoft-edge"]),
                 ("Opera", ".config/opera", ["chromium", "opera"]),
                 ("Thorium", ".config/thorium", ["chromium", "thorium"])]
# Electron apps keep one profile at the top of their folder: the YouTube Music
# app (pear-desktop) is signed in to YouTube already (and on a desktop whose
# browser sends music.youtube.com links to the app, it's where a login made
# from a link lands).
ELECTRON_DIRS = [("YouTube Music app", ".config/YouTube Music", ["chromium", "YouTube Music", "pear-desktop"])]
CHROME_EPOCH_US = 11644473600 * 1_000_000
YOUTUBE_HOSTS = (".youtube.com", "youtube.com", "music.youtube.com", ".music.youtube.com")
# The cookie that says a Google login is there, and the one ytmusicapi signs
# its requests with.
LOGIN_COOKIES = ("__Secure-3PAPISID", "SAPISID")


def cookie_dbs():
    """[(path, browser, keyring apps)]; NIXBOOK_YTMUSIC_COOKIE_DBS (":"-separated)
    instead in tests."""
    if os.environ.get("NIXBOOK_YTMUSIC_COOKIE_DBS"):
        return [(p, "", []) for p in os.environ["NIXBOOK_YTMUSIC_COOKIE_DBS"].split(":") if p]
    home = os.path.expanduser("~")
    found = []
    for name, pattern in FIREFOX_DBS:
        found += [(p, name, []) for p in sorted(glob.glob(os.path.join(home, pattern)),
                                                key=lambda p: -os.path.getmtime(p))]
    for name, base, apps in CHROMIUM_DIRS:
        paths = glob.glob(os.path.join(home, base, "*", "Network", "Cookies")) + \
            glob.glob(os.path.join(home, base, "*", "Cookies"))
        found += [(p, name, apps) for p in sorted(paths, key=lambda p: -os.path.getmtime(p))]
    for name, base, apps in ELECTRON_DIRS:
        for rel in ("Network/Cookies", "Cookies"):
            path = os.path.join(home, base, rel)
            if os.path.exists(path):
                found.append((path, name, apps))
                break
    return found


def _chromium_key(password):
    return hashlib.pbkdf2_hmac("sha1", password.encode(), b"saltysalt", 1, 16)


def chromium_decrypt(blob, host_key, apps):
    """A Chromium cookie's value (v10: the "peanuts" key; v11: the keyring's
    password). AES-128-CBC through openssl (no Python crypto in the stdlib)."""
    blob = bytes(blob or b"")
    if blob[:3] not in (b"v10", b"v11"):
        return None
    keys = [_chromium_key("peanuts")] if blob[:3] == b"v10" else []
    for app in apps:
        try:
            got = subprocess.run([SECRET_TOOL, "lookup", "application", app], capture_output=True,
                                 text=True, timeout=15, stdin=subprocess.DEVNULL)
            if got.returncode == 0 and got.stdout.strip():
                keys.append(_chromium_key(got.stdout.strip()))
        except (OSError, subprocess.TimeoutExpired):
            pass
    keys.append(_chromium_key(""))
    for key in keys:
        try:
            got = subprocess.run(["openssl", "enc", "-d", "-aes-128-cbc", "-K", key.hex(), "-iv", "20" * 16],
                                 input=blob[3:], capture_output=True, timeout=10)
        except (OSError, subprocess.TimeoutExpired):
            return None
        if got.returncode != 0:
            continue
        plain = got.stdout
        if len(plain) > 32 and plain[:32] == hashlib.sha256(host_key.encode()).digest():
            plain = plain[32:]
        try:
            text = plain.decode("ascii")
        except UnicodeDecodeError:
            continue
        if text.isprintable():
            return text
    return None


def browser_logins():
    """YouTube's cookies of each browser login (a profile, and in Zen/Firefox
    a container), the most recently used Google login first:
    [(cookie dict, browser)]. Each file is read from a private copy."""
    groups = []
    with tempfile.TemporaryDirectory(prefix="nixbook-ytmusic-") as tmp:
        os.chmod(tmp, 0o700)
        for i, (db, browser, apps) in enumerate(cookie_dbs()):
            copy = os.path.join(tmp, f"{i}.sqlite")
            try:
                shutil.copyfile(db, copy)
                for extra in ("-wal", "-journal"):
                    if os.path.exists(db + extra):
                        shutil.copyfile(db + extra, copy + extra)
                con = sqlite3.connect(copy)
                tables = {r[0] for r in con.execute("SELECT name FROM sqlite_master WHERE type = 'table'")}
                marks = ",".join("?" * len(YOUTUBE_HOSTS))
                by = {}
                if "moz_cookies" in tables:
                    rows = con.execute(f"SELECT name, value, lastAccessed, originAttributes, expiry FROM moz_cookies "
                                       f"WHERE host IN ({marks})", YOUTUBE_HOSTS).fetchall()
                    for name, value, used, origin, expiry in rows:
                        g = by.setdefault(origin or "", {"cookies": {}, "used": 0})
                        if value and (not expiry or expiry > time.time()):
                            g["cookies"][name] = value
                            if name in LOGIN_COOKIES:
                                g["used"] = max(g["used"], used or 0)
                elif "cookies" in tables:
                    rows = con.execute(f"SELECT name, value, encrypted_value, host_key, last_access_utc FROM cookies "
                                       f"WHERE host_key IN ({marks})", YOUTUBE_HOSTS).fetchall()
                    g = by.setdefault("", {"cookies": {}, "used": 0})
                    for name, value, blob, host_key, used in rows:
                        value = value or chromium_decrypt(blob, host_key, apps)
                        if value:
                            g["cookies"][name] = value
                            if name in LOGIN_COOKIES:
                                g["used"] = max(g["used"], (used or 0) - CHROME_EPOCH_US)
                con.close()
            except (OSError, sqlite3.Error):
                continue
            for g in by.values():
                if any(n in g["cookies"] for n in LOGIN_COOKIES):
                    groups.append((g["used"], g["cookies"], browser or "Firefox"))
    return [(c, b) for _, c, b in sorted(groups, key=lambda g: g[0], reverse=True)]


def cookie_header(cookies):
    return "; ".join(f"{k}={v}" for k, v in cookies.items())


def auth_headers(cookie):
    """ytmusicapi's browser authentication: the cookie, and an authorization
    it recomputes on every request (SAPISIDHASH from __Secure-3PAPISID)."""
    return {"user-agent": UA, "accept": "*/*", "accept-language": "en-US,en;q=0.9",
            "content-type": "application/json", "x-goog-authuser": "0",
            "x-origin": "https://music.youtube.com", "origin": "https://music.youtube.com",
            "authorization": "SAPISIDHASH 0_0", "cookie": cookie}


def session():
    got = keyring_get("session")
    return got.get("cookie") if isinstance(got, dict) and got.get("cookie") else None


def ytmusic(cookie=None, signed_in=True):
    try:
        from ytmusicapi import YTMusic
    except ImportError as exc:
        raise Error(f"ytmusicapi is missing: {exc}") from None
    if not signed_in:
        return YTMusic()
    cookie = cookie or session()
    if not cookie:
        raise Error("not signed in: Settings > Apps & accounts > YouTube Music > Use my browser's session")
    return YTMusic(auth=auth_headers(cookie))


def account_of(yt):
    try:
        info = yt.get_account_info() or {}
    except Exception as exc:  # noqa: BLE001 — ytmusicapi raises many kinds
        raise Error(f"YouTube Music refused the session: {exc}") from None
    name = info.get("accountName") or info.get("channelHandle") or ""
    if not name:
        raise Error("YouTube Music didn't say who is signed in: the session has probably ended")
    return name


def login_path():
    return os.path.join(state_dir(), "login.json")


# Google rotates a signed-in browser's cookies; the copy kept here then stops
# working: YouTube Music answers 401 "not authorized to edit this playlist",
# or an empty library (2026-11-11: every add refused, the playlists stale).
REFUSED = re.compile(r"\b40[13]\b|unauthori[sz]ed|not authorized|login required|sign(ed)? ?in", re.I)


def session_changed():
    """Dux Music signed in with the new one, when it runs (else at the next
    song)."""
    ask_player({"cmd": "reload"}, start=False)


def renew_session():
    """The session copied again from the browser it came from (login.json),
    when that browser still has a working login of the same account: the
    new cookie kept and returned, else None."""
    login = read_json(login_path(), {}) or {}
    browser, account = login.get("browser"), login.get("account")
    if not browser:
        return None
    old = session()
    for cookies, b in browser_logins():
        cookie = cookie_header(cookies)
        if b != browser or cookie == old:
            continue
        try:
            name = account_of(ytmusic(cookie))
        except Error:
            continue
        if account and name != account:
            continue
        keyring_set("session", f"YouTube Music session of {name} ({APP})", {"cookie": cookie})
        write_private(login_path(), {**login, "account": name, "at": int(time.time())})
        session_changed()
        return cookie
    return None


def signed_in(fn, refused=None):
    """fn(yt) on the kept session; when YouTube Music refuses it (an error
    saying so, or refused(answer): an empty library), once more on the
    session renewed from the browser (renew_session)."""
    try:
        answer = fn(ytmusic())
    except Error:
        raise
    except Exception as exc:  # noqa: BLE001 — ytmusicapi raises many kinds
        if not REFUSED.search(str(exc)) or not renew_session():
            raise
        return fn(ytmusic())
    if refused and refused(answer) and renew_session():
        return fn(ytmusic())
    return answer


def cmd_browsers(_args):
    """The browsers with a YouTube login (names only), the most recent first."""
    seen = []
    for _, browser in browser_logins():
        if browser not in seen:
            seen.append(browser)
    out({"browsers": seen})


def cmd_login(args):
    logins = browser_logins()
    want = " ".join(args).strip().lower()
    if want:
        logins = [lg for lg in logins if lg[1].lower() == want]
        if not logins:
            out({"error": f"no YouTube login in {' '.join(args)}: open music.youtube.com there, sign in, "
                          "then try again"}, 1)
    if not logins:
        out({"error": "no YouTube login in your browser: open music.youtube.com in Zen (or Chrome), sign in, "
                      "then try again"}, 1)
    last = ""
    for cookies, browser in logins:
        cookie = cookie_header(cookies)
        try:
            name = account_of(ytmusic(cookie))
        except Error as exc:
            last = str(exc)
            continue
        try:
            keyring_set("session", f"YouTube Music session of {name} ({APP})", {"cookie": cookie})
        except Error as exc:
            out({"error": str(exc)}, 1)
        write_private(login_path(), {"account": name, "browser": browser, "at": int(time.time())})
        session_changed()
        out({"signedIn": True, "account": name, "browser": browser})
    out({"error": "your browser's YouTube login didn't work here (" + last + "): sign in again on "
                  "music.youtube.com, then try again"}, 1)


def cmd_forget(_args):
    keyring_clear("session")
    try:
        os.remove(login_path())
    except OSError:
        pass
    session_changed()
    out({"signedIn": False})


def cmd_status(_args):
    login = read_json(login_path(), {}) or {}
    signed = bool(session())
    player = ask_player({"cmd": "status"}, start=False)
    out({"signedIn": signed, "account": login.get("account") if signed else None,
         "browser": login.get("browser") if signed else None,
         "player": player.get("result") if player.get("ok") else None,
         "lastfm": {"on": bool((player.get("result") or {}).get("lastfm"))}})


# -- the library ------------------------------------------------------------
def thumb(url, size=226):
    """A picture cached by its URL ($XDG_CACHE_HOME/nixbook-ytmusic/thumbs),
    its path, or "" (none, or it couldn't be fetched)."""
    if not url or not url.startswith("https://"):
        return ""
    url = re.sub(r"=w\d+-h\d+", f"=w{size}-h{size}", url)
    path = os.path.join(cache_dir("thumbs"), hashlib.sha1(url.encode()).hexdigest()[:24] + ".jpg")
    if os.path.exists(path):
        return path
    try:
        req = urllib.request.Request(url, headers={"User-Agent": UA})
        with urllib.request.urlopen(req, timeout=15) as r:
            data = r.read(4 * 1024 * 1024)
        # The thread too: the songs of an album ask for one picture together.
        tmp = f"{path}.{os.getpid()}.{threading.get_ident()}.tmp"
        with open(tmp, "wb") as f:
            f.write(data)
        os.replace(tmp, path)
        return path
    except (OSError, ValueError):
        return ""


def best(thumbs):
    thumbs = [t for t in (thumbs or []) if isinstance(t, dict) and t.get("url")]
    return max(thumbs, key=lambda t: t.get("width") or 0)["url"] if thumbs else ""


def with_thumbs(items, key="thumb", size=226):
    with concurrent.futures.ThreadPoolExecutor(6) as pool:
        paths = list(pool.map(lambda it: thumb(it.pop("_art", ""), size), items))
    for it, p in zip(items, paths):
        it[key] = p
    return items


def track_of(t):
    """A song as the shell and the player know it, or None (unavailable)."""
    vid = t.get("videoId") or ""
    if not VIDEO_ID.match(vid) or t.get("isAvailable") is False:
        return None
    artists = ", ".join(a.get("name", "") for a in (t.get("artists") or []) if a.get("name"))
    album = (t.get("album") or {}).get("name", "") if isinstance(t.get("album"), dict) else ""
    track = {"videoId": vid, "title": t.get("title") or "", "artist": artists, "album": album,
             "duration": int(t.get("duration_seconds") or 0), "art": best(t.get("thumbnails"))}
    # A playlist item's own id (in your playlists): what removing it takes.
    if PLAYLIST_ID.match(t.get("setVideoId") or ""):
        track["setVideoId"] = t["setVideoId"]
    return track


def offline_card():
    n = len(dux().cached_songs())
    return [{"id": OFFLINE_PLAYLIST, "title": "", "count": str(n), "author": "", "thumb": ""}] if n else []


def with_kept(playlists):
    kept = dux().kept_playlists()
    for p in playlists:
        p["kept"] = p.get("id") in kept
    return playlists


def cmd_playlists(_args):
    copy = os.path.join(offline_dir(), "playlists.json")
    def library(yt):
        raw = yt.get_library_playlists(limit=None) or []
        # YouTube Music sometimes answers an empty library, no error (a
        # signed-in library always holds Liked Music): asked once more.
        if not raw:
            time.sleep(1.5)
            raw = yt.get_library_playlists(limit=None) or []
        return raw

    try:
        # Still empty: the session may have gone stale, renewed from the
        # browser.
        raw = signed_in(library, refused=lambda raw: not raw)
    except Error:
        raise
    except Exception as exc:  # noqa: BLE001
        # No network (or YouTube Music not answering): the last copy.
        last = read_json(copy, {}) or {}
        if last.get("playlists"):
            out({"playlists": with_kept(offline_card() + last["playlists"]), "offline": True,
                 "why": f"{exc}"[:200]})
        out({"error": f"YouTube Music didn't list your playlists: {exc}"}, 1)
    items = []
    for p in raw:
        pid = p.get("playlistId") or ""
        if not PLAYLIST_ID.match(pid) or pid == OFFLINE_PLAYLIST:
            continue
        # own: songs can be added to it (Liked Music: by liking them).
        items.append({"id": pid, "title": p.get("title") or "", "count": p.get("count") or "",
                      "own": pid == "LM" or bool(p.get("owned")),
                      "author": ", ".join(a.get("name", "") for a in (p.get("author") or []) if isinstance(a, dict)),
                      "_art": best(p.get("thumbnails"))})
    items.sort(key=lambda p: p["id"] != "LM")  # Liked Music first
    if not items:
        # Still empty: the last copy, kept (it used to be overwritten with
        # nothing, and the tab showed no playlist but "On this computer").
        last = read_json(copy, {}) or {}
        if last.get("playlists"):
            out({"playlists": with_kept(with_offline_card(last["playlists"])), "stale": True,
                 "why": "YouTube Music answered an empty library"})
    items = with_thumbs(items)
    if items:
        write_private(copy, {"playlists": items, "at": int(time.time())})
    out({"playlists": with_kept(with_offline_card(items))})


def with_offline_card(items):
    """The songs on this computer right after Liked Music."""
    n = 1 if items and items[0]["id"] == "LM" else 0
    return items[:n] + offline_card() + items[n:]


def playlist_tracks(pid, yt=None):
    if not PLAYLIST_ID.match(pid or ""):
        raise Error(f"not a playlist id: {pid!r}")
    try:
        if yt:
            raw = yt.get_playlist(pid, limit=MAX_TRACKS) or {}
        else:
            raw = signed_in(lambda yt: yt.get_playlist(pid, limit=MAX_TRACKS)) or {}
    except Error:
        raise
    except Exception as exc:  # noqa: BLE001
        raise Error(f"YouTube Music didn't give that playlist: {exc}") from None
    tracks = [t for t in (track_of(t) for t in raw.get("tracks") or []) if t]
    return raw.get("title") or "", tracks


def save_playlist_copy(pid, title, tracks):
    write_private(playlist_copy_path(pid), {"id": pid, "title": title, "tracks": tracks, "at": int(time.time())})


def cmd_playlist(args):
    copy_only = "--cached" in args
    args = [a for a in args if a != "--cached"]
    if len(args) != 1:
        out({"error": "usage: nixbook-ytmusic playlist ID [--cached]"}, 1)
    pid = args[0]
    if pid == OFFLINE_PLAYLIST:
        out({"id": pid, "title": "", "tracks": with_cached(dux().cached_songs()), "offline": True, "kept": False})
    kept = pid in dux().kept_playlists()
    if copy_only:
        # What it was last time, while it is asked for.
        last = read_json(playlist_copy_path(pid), {}) or {}
        out({"id": pid, "title": last.get("title") or "", "tracks": with_cached(last.get("tracks") or []),
             "copy": True, "kept": kept})
    try:
        title, tracks = playlist_tracks(pid)
    except Error as exc:
        last = read_json(playlist_copy_path(pid), {}) or {}
        if last.get("tracks"):
            out({"id": pid, "title": last.get("title") or "", "tracks": with_cached(last["tracks"]),
                 "offline": True, "kept": kept})
        out({"error": str(exc)}, 1)
    for t in tracks:
        t["_art"] = t["art"]
    tracks = with_thumbs(tracks, size=120)
    save_playlist_copy(pid, title, tracks)
    out({"id": pid, "title": title, "tracks": with_cached(tracks), "kept": kept})


def edit_status(answer):
    """ytmusicapi's answer to a playlist edit: "added", "already" (the song
    is in it: duplicates refused) or None (refused)."""
    if isinstance(answer, dict) and "SUCCEEDED" in str(answer.get("status") or ""):
        return "added"
    text = json.dumps(answer, default=str).lower() if answer else ""
    if "duplicate" in text or "already" in text:
        return "already"
    return None


ADD_MAX = 200


def add_many(pid, vids):
    """Several songs into one of your playlists in one go: what it already
    holds is read once and left out (YouTube Music refuses a whole request
    that holds one duplicate), the rest added together."""
    vids = list(dict.fromkeys(vids))

    def add(yt):
        if pid == "LM":
            for vid in vids:
                yt.rate_song(vid, "LIKE")
            return vids, [], []
        raw = yt.get_playlist(pid, limit=MAX_TRACKS) or {}
        there = {t.get("videoId") for t in raw.get("tracks") or []}
        new = [v for v in vids if v not in there]
        already = [v for v in vids if v in there]
        if not new:
            return [], already, []
        answer = yt.add_playlist_items(pid, new, duplicates=True)
        return (new, already, []) if edit_status(answer) == "added" else ([], already, new)

    try:
        added, already, failed = signed_in(add)
    except Error:
        raise
    except Exception as exc:  # noqa: BLE001
        out({"error": f"YouTube Music didn't add them: {exc}"[:300]}, 1)
    if failed and not added and not already:
        out({"error": "YouTube Music didn't add them (is the playlist yours?)"}, 1)
    out({"ok": True, "playlist": pid, "added": added, "already": already, "failed": failed})


def cmd_add(args):
    """A song into one of your playlists (Liked Music: the song liked);
    several songs: add_many."""
    if len(args) > 2 and len(args) <= ADD_MAX + 1 and PLAYLIST_ID.match(args[0]) \
            and all(VIDEO_ID.match(v) for v in args[1:]):
        add_many(args[0], args[1:])
    if len(args) != 2 or not PLAYLIST_ID.match(args[0]) or not VIDEO_ID.match(args[1]):
        out({"error": f"usage: nixbook-ytmusic add PLAYLIST VIDEO... (up to {ADD_MAX})"}, 1)
    pid, vid = args

    def add(yt):
        if pid == "LM":
            yt.rate_song(vid, "LIKE")
            return "added"
        return edit_status(yt.add_playlist_items(pid, [vid], duplicates=False))

    try:
        status = signed_in(add)
    except Error:
        raise
    except Exception as exc:  # noqa: BLE001
        out({"error": f"YouTube Music didn't add it: {exc}"[:300]}, 1)
    if not status:
        out({"error": "YouTube Music didn't add it (is the playlist yours?)"}, 1)
    out({"ok": True, "playlist": pid, "videoId": vid, "status": status})


def edited(answer):
    """A playlist edit or deletion YouTube Music says it did."""
    return "SUCCEEDED" in str(answer.get("status") if isinstance(answer, dict) else answer)


def drop_from_copy(pid, vids):
    """The playlist's last copy (offline) without those songs."""
    copy = read_json(playlist_copy_path(pid), {}) or {}
    if copy.get("tracks"):
        save_playlist_copy(pid, copy.get("title") or "",
                           [t for t in copy["tracks"] if t.get("videoId") not in vids])


def remove_many(pid, vids):
    """Several songs out of one of your playlists in one go, every copy of
    each: the playlist read once, one request (Liked Music: the likes taken
    back)."""
    vids = list(dict.fromkeys(vids))

    def remove(yt):
        if pid == "LM":
            for vid in vids:
                yt.rate_song(vid, "INDIFFERENT")
            return vids, [], []
        raw = yt.get_playlist(pid, limit=MAX_TRACKS) or {}
        items = [{"videoId": t["videoId"], "setVideoId": t["setVideoId"]} for t in raw.get("tracks") or []
                 if t.get("videoId") in vids and t.get("setVideoId")]
        there = list(dict.fromkeys(i["videoId"] for i in items))
        absent = [v for v in vids if v not in there]
        if not items:
            return [], absent, []
        ok = edited(yt.remove_playlist_items(pid, items))
        return (there, absent, []) if ok else ([], absent, there)

    try:
        removed, absent, failed = signed_in(remove)
    except Error:
        raise
    except Exception as exc:  # noqa: BLE001
        out({"error": f"YouTube Music didn't remove them: {exc}"[:300]}, 1)
    if failed and not removed:
        out({"error": "YouTube Music didn't remove them (is the playlist yours?)"}, 1)
    drop_from_copy(pid, set(removed))
    out({"ok": True, "playlist": pid, "removed": removed, "absent": absent, "failed": failed})


def cmd_remove(args):
    """A song out of one of your playlists (Liked Music: the like taken
    back). SET_VIDEO is the playlist item's own id (a song can be in a
    playlist twice); without it, the song's first item is looked up.
    Several songs (VIDEO VIDEO…: an item id is never 11 characters):
    remove_many, every copy of each; `PLAYLIST -- VIDEO...` too (one song
    answered the same way as several)."""
    vids = args[2:] if len(args) >= 3 and args[1] == "--" else args[1:]
    if len(args) >= 3 and len(vids) <= ADD_MAX \
            and PLAYLIST_ID.match(args[0]) and vids and all(VIDEO_ID.match(v) for v in vids):
        remove_many(args[0], vids)
    if len(args) not in (2, 3) or not PLAYLIST_ID.match(args[0]) or not VIDEO_ID.match(args[1]) \
            or (len(args) == 3 and not PLAYLIST_ID.match(args[2])):
        out({"error": "usage: nixbook-ytmusic remove PLAYLIST VIDEO [SET_VIDEO]"}, 1)
    pid, vid = args[0], args[1]
    set_vid = args[2] if len(args) == 3 else ""

    def remove(yt):
        if pid == "LM":
            yt.rate_song(vid, "INDIFFERENT")
            return "removed"
        item = set_vid
        if not item:
            raw = yt.get_playlist(pid, limit=MAX_TRACKS) or {}
            item = next((t.get("setVideoId") for t in raw.get("tracks") or []
                         if t.get("videoId") == vid and t.get("setVideoId")), "")
            if not item:
                return "absent"
        answer = yt.remove_playlist_items(pid, [{"videoId": vid, "setVideoId": item}])
        return "removed" if edited(answer) else None

    try:
        status = signed_in(remove)
    except Error:
        raise
    except Exception as exc:  # noqa: BLE001
        out({"error": f"YouTube Music didn't remove it: {exc}"[:300]}, 1)
    if not status:
        out({"error": "YouTube Music didn't remove it (is the playlist yours?)"}, 1)
    # The playlist's last copy (offline) without it.
    copy = read_json(playlist_copy_path(pid), {}) or {}
    if status == "removed" and copy.get("tracks"):
        tracks = copy["tracks"]
        at = next((i for i, t in enumerate(tracks) if t.get("videoId") == vid
                   and (not set_vid or t.get("setVideoId") in (None, set_vid))), None)
        if at is not None:
            save_playlist_copy(pid, copy.get("title") or "", tracks[:at] + tracks[at + 1:])
    out({"ok": True, "playlist": pid, "videoId": vid, "status": status})


def cmd_create(args):
    """A new (private) playlist, with a song in it; after `--`, several
    songs (and a title's last word is then never taken for one)."""
    vids = []
    if "--" in args:
        at = args.index("--")
        args, vids = args[:at], list(dict.fromkeys(args[at + 1:]))
        if len(vids) > ADD_MAX or not all(VIDEO_ID.match(v) for v in vids):
            out({"error": f"usage: nixbook-ytmusic create TITLE... -- VIDEO... (up to {ADD_MAX})"}, 1)
        vid = vids[0] if vids else ""
    else:
        vid = args[-1] if args and VIDEO_ID.match(args[-1]) else ""
        args = args[:-1] if vid else args
        vids = [vid] if vid else []
    title = " ".join(args).strip()[:150]
    if not title:
        out({"error": "usage: nixbook-ytmusic create TITLE... [VIDEO | -- VIDEO...]"}, 1)
    try:
        answer = signed_in(lambda yt: yt.create_playlist(title, "", video_ids=vids or None))
    except Error:
        raise
    except Exception as exc:  # noqa: BLE001
        out({"error": f"YouTube Music didn't make the playlist: {exc}"[:300]}, 1)
    if not isinstance(answer, str) or not PLAYLIST_ID.match(answer):
        out({"error": "YouTube Music didn't make the playlist"}, 1)
    out({"ok": True, "playlist": answer, "title": title, "videoId": vid or None,
         **({"videos": len(vids)} if len(vids) > 1 else {})})


def fixed_playlist(pid):
    """Not playlists anyone deletes or renames: Liked Music, the songs on
    this computer."""
    return pid in ("LM", OFFLINE_PLAYLIST)


def forget_playlist(pid):
    """A deleted playlist out of what is kept here: its copy, the library's
    copy, kept-offline (its songs then go as any others)."""
    try:
        os.remove(playlist_copy_path(pid))
    except OSError:
        pass
    copy = os.path.join(offline_dir(), "playlists.json")
    lib = read_json(copy, {}) or {}
    if lib.get("playlists"):
        write_private(copy, {**lib, "playlists": [p for p in lib["playlists"] if p.get("id") != pid]})
    if pid in dux().kept_playlists():
        with contextlib.suppress(dux().DuxError):
            dux().offline(["unkeep", pid], session, dux_state())


def library_ids():
    """The playlists the library lists, by id (asked again once: YouTube
    Music can answer an empty library); None when it stays empty."""
    for attempt in range(2):
        raw = signed_in(lambda yt: yt.get_library_playlists(limit=None)) or []
        if raw:
            return {p.get("playlistId") for p in raw}
        if attempt == 0:
            time.sleep(1.5)
    return None


def cmd_delete(args):
    """Playlists of yours deleted (YouTube Music has no undo): `delete PID…`,
    several in one process, the library read once at the end. One id
    answers {ok, playlist, status}; several {ok, deleted, failed}."""
    if not args or not all(PLAYLIST_ID.match(a) and not fixed_playlist(a) for a in args):
        out({"error": "usage: nixbook-ytmusic delete PLAYLIST... (yours; not Liked Music)"}, 1)
    pids = list(dict.fromkeys(args))
    done, unsure, failed = [], [], {}
    for pid in pids:
        try:
            answer = signed_in(lambda yt, pid=pid: yt.delete_playlist(pid))
        except Error as exc:
            failed[pid] = str(exc)[:300]
            continue
        except Exception as exc:  # noqa: BLE001
            failed[pid] = f"YouTube Music didn't delete it: {exc}"[:300]
            continue
        if edited(answer):
            done.append(pid)
        # playlist/delete answers no `status` when it deleted (only its
        # responseContext; a refusal is an HTTP error, raised): checked by
        # the library, which no longer lists it.
        elif isinstance(answer, dict) and not {"status", "error"} & answer.keys():
            unsure.append(pid)
        else:
            failed[pid] = "YouTube Music didn't delete it (is the playlist yours?)"
    if unsure:
        try:
            listed = library_ids()
        except Exception as exc:  # noqa: BLE001 — Error too: these are left unsure
            listed, why = set(unsure), f"YouTube Music didn't delete it: {exc}"[:300]
        else:
            why = "YouTube Music didn't delete it (is the playlist yours?)"
        for pid in unsure:
            if listed is not None and pid in listed:
                failed[pid] = why
            else:
                done.append(pid)
    for pid in done:
        forget_playlist(pid)
    done = [p for p in pids if p in done]
    if len(pids) == 1:
        if failed:
            out({"error": failed[pids[0]]}, 1)
        out({"ok": True, "playlist": pids[0], "status": "deleted"})
    if not done:
        out({"error": "; ".join(f"{p}: {e}" for p, e in failed.items())[:500], "failed": failed}, 1)
    out({"ok": not failed, "deleted": done, **({"failed": failed} if failed else {})})


def cmd_rename(args):
    """One of your playlists given another name."""
    title = " ".join(args[1:]).strip()[:150]
    if len(args) < 2 or not PLAYLIST_ID.match(args[0]) or fixed_playlist(args[0]) or not title:
        out({"error": "usage: nixbook-ytmusic rename PLAYLIST TITLE... (one of yours; not Liked Music)"}, 1)
    pid = args[0]
    try:
        ok = edited(signed_in(lambda yt: yt.edit_playlist(pid, title=title)))
    except Error:
        raise
    except Exception as exc:  # noqa: BLE001
        out({"error": f"YouTube Music didn't rename it: {exc}"[:300]}, 1)
    if not ok:
        out({"error": "YouTube Music didn't rename it (is the playlist yours?)"}, 1)
    copy = read_json(playlist_copy_path(pid), {}) or {}
    if copy.get("tracks"):
        save_playlist_copy(pid, title, copy["tracks"])
    lib_path = os.path.join(offline_dir(), "playlists.json")
    lib = read_json(lib_path, {}) or {}
    if lib.get("playlists"):
        write_private(lib_path, {**lib, "playlists": [dict(p, title=title) if p.get("id") == pid else p
                                                      for p in lib["playlists"]]})
    out({"ok": True, "playlist": pid, "title": title})


SEARCH_LIMIT = 20


def search_results(raw, kinds=("song", "video"), limit=SEARCH_LIMIT):
    """The songs (and videos) of a search's answer, each once, as the player
    knows them; `kind` says which."""
    seen, found = set(), []
    for r in raw or []:
        if not isinstance(r, dict) or r.get("resultType") not in kinds:
            continue
        t = track_of(r)
        if t and t["videoId"] not in seen:
            seen.add(t["videoId"])
            t["kind"] = r["resultType"]
            found.append(t)
        if len(found) >= limit:
            break
    return found


def cmd_search(args):
    query = " ".join(args).strip()[:200]
    if not query:
        out({"error": "usage: nixbook-ytmusic search WORDS..."}, 1)
    try:
        yt = ytmusic()
    except Error:
        yt = ytmusic(signed_in=False)  # the catalogue answers signed out too

    def find(kind):
        return yt.search(query, filter=kind + "s", limit=SEARCH_LIMIT) or []

    # Songs and videos (covers, live versions, what isn't released as a song),
    # asked together.
    try:
        with concurrent.futures.ThreadPoolExecutor(2) as pool:
            songs, videos = pool.map(find, ("song", "video"))
    except Exception as exc:  # noqa: BLE001
        out({"error": f"YouTube Music didn't answer the search: {exc}"}, 1)
    # The pictures stay links: the panel loads them as they come, so the
    # answer doesn't wait for 40 downloads.
    out({"query": query, "songs": search_results(songs, ("song",)),
         "videos": search_results(videos, ("video",))})


def cmd_lyrics(args):
    """YouTube Music's own lyrics of a song, with their times when it has
    them (Musixmatch and the like, made for this very recording: lrclib's
    entries for a title often belong to another cut, tens of seconds off).
    Timed answers are kept: a song's lyrics don't change, and a song kept
    offline has them without the network."""
    if not args or not VIDEO_ID.match(args[0]):
        out({"error": "usage: nixbook-ytmusic lyrics VIDEO"}, 1)
    vid = args[0]
    kept = os.path.join(cache_dir("lyrics"), f"{vid}.json")
    saved = read_json(kept)
    if isinstance(saved, dict) and saved.get("timed") and saved.get("lines"):
        out(saved)
    try:
        yt = ytmusic(signed_in=False)
        browse = (yt.get_watch_playlist(vid) or {}).get("lyrics")
        found = yt.get_lyrics(browse, timestamps=True) if browse else None
    except Exception as exc:  # noqa: BLE001 — ytmusicapi raises many kinds
        out({"error": f"YouTube Music didn't answer for the lyrics: {exc}"}, 1)
    lines = []
    if found and found.get("hasTimestamps") and isinstance(found.get("lyrics"), list):
        for line in found["lyrics"]:
            start, text = getattr(line, "start_time", None), getattr(line, "text", "")
            if isinstance(start, (int, float)):
                lines.append({"time": round(start / 1000, 2), "text": str(text or "").strip()})
        lines.sort(key=lambda l: l["time"])
    answer = {"videoId": vid, "timed": bool(lines), "source": str((found or {}).get("source") or ""), "lines": lines}
    if lines:
        write_private(kept, answer)
    out(answer)


def song(vid):
    """A song's details from its id (no sign-in needed)."""
    if not VIDEO_ID.match(vid or ""):
        raise Error(f"not a song id: {vid!r}")
    try:
        d = (ytmusic(signed_in=False).get_song(vid) or {}).get("videoDetails") or {}
    except Error:
        raise
    except Exception:  # noqa: BLE001
        d = {}
    return {"videoId": vid, "title": d.get("title") or "", "artist": d.get("author") or "", "album": "",
            "duration": int(d.get("lengthSeconds") or 0), "art": best((d.get("thumbnail") or {}).get("thumbnails"))}


# -- Dux Music, the player ------------------------------------------------------
# `dmusic` plays, keeps songs for offline listening and scrobbles;
# dux_music.py drives it. Kept here: the last copy of each playlist opened
# (offline/playlists.json, playlist-<id>.json), which answers when YouTube
# Music doesn't (no network): the panel lists them from there and plays what
# is kept.
OFFLINE_PLAYLIST = "_offline"  # the virtual playlist of every song kept


def dux():
    if "dux_music" not in sys.modules:
        import importlib.util
        path = os.environ.get("NIXBOOK_DUX_MUSIC_PY") or os.path.join(os.path.dirname(os.path.realpath(__file__)),
                                                                      "dux_music.py")
        spec = importlib.util.spec_from_file_location("dux_music", path)
        sys.modules["dux_music"] = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(sys.modules["dux_music"])
    return sys.modules["dux_music"]


def dux_state():
    return os.path.join(state_dir(), "dux-music.json")


def offline_dir():
    return cache_dir("offline")


def playlist_copy_path(pid):
    return os.path.join(offline_dir(), f"playlist-{pid}.json")


def with_cached(tracks):
    here = {t["videoId"] for t in dux().cached_songs()}
    for t in tracks:
        t["cached"] = t.get("videoId") in here
    return tracks


def leave_old_player():
    """Once, where nixbook's own player was used before Dux Music: the
    playlists it kept offline are kept by Dux Music (not when that one was
    already in use), then its songs, its settings and its Last.fm session go."""
    settings, index = os.path.join(state_dir(), "offline.json"), os.path.join(offline_dir(), "index.json")
    if not os.path.exists(settings) and not os.path.exists(index):
        return
    kept = (read_json(settings, {}) or {}).get("kept")
    if isinstance(kept, dict) and kept and not os.path.exists(dux_state()):
        if not session():
            return  # once signed in
        for pid in kept:
            if PLAYLIST_ID.match(pid) and pid != OFFLINE_PLAYLIST:
                dux().offline(["keep", pid], session, dux_state())
    songs = (read_json(index, {}) or {}).get("songs")
    names = [os.path.basename(str(s.get("file") or "")) for s in songs.values() if isinstance(s, dict)] \
        if isinstance(songs, dict) else []
    for path in [os.path.join(offline_dir(), n) for n in names if n] + [
            os.path.join(offline_dir(), n) for n in ("status.json", ".lock")] + [
            os.path.join(state_dir(), "volume.json"), settings, index]:
        with contextlib.suppress(OSError):
            os.remove(path)
    keyring_clear("lastfm")


def cmd_offline(args):
    try:
        leave_old_player()
        out(dux().offline(args, session, dux_state()))
    except (dux().DuxError, ValueError) as exc:
        out({"error": str(exc)}, 1)


def ask_player(req, start=True):
    return dux().ask(req, session, dux_state(), start, history_on())



def reply(r):
    out(r, 0 if r.get("ok") else 1)


def cmd_play(args):
    if not args:
        out({"error": "usage: nixbook-ytmusic play ID [--index N] [--shuffle]"}, 1)
    index = int(args[args.index("--index") + 1]) if "--index" in args else 0
    try:
        title, tracks = playlist_tracks(args[0])
    except Error as exc:
        out({"error": str(exc)}, 1)
    reply(ask_player({"cmd": "play", "tracks": tracks, "index": index, "shuffle": "--shuffle" in args,
                      "playlist": args[0], "title": title}))


def cmd_play_tracks(_args):
    try:
        req = json.loads(sys.stdin.read() or "{}")
    except ValueError:
        out({"error": "a JSON object on stdin: {tracks, index, shuffle}"}, 1)
    tracks = [t for t in (req.get("tracks") or []) if isinstance(t, dict) and VIDEO_ID.match(t.get("videoId") or "")]
    reply(ask_player({"cmd": "play", "tracks": tracks[:MAX_TRACKS], "index": int(req.get("index") or 0),
                      "shuffle": bool(req.get("shuffle")), "playlist": str(req.get("playlist") or "")}))


def cmd_play_id(args):
    if not args:
        out({"error": "usage: nixbook-ytmusic play-id VIDEO [--start SECONDS]"}, 1)
    start = float(args[args.index("--start") + 1]) if "--start" in args else 0.0
    reply(ask_player({"cmd": "playId", "videoId": args[0], "start": start}))


def cmd_control(args):
    if not args:
        out({"error": "usage: nixbook-ytmusic control play|pause|toggle|next|previous|stop|seek S|volume N|"
                      "shuffle [on|off|toggle]|repeat [none|playlist|track|cycle]"}, 1)
    req = {"cmd": "control", "action": args[0]}
    if args[0] in ("seek", "volume") and len(args) > 1:
        try:
            req["value"] = float(args[1])
        except ValueError:
            out({"error": f"{args[0]}: a number"}, 1)
        if args[0] == "volume" and not 0 <= req["value"] <= 100:
            out({"error": "volume: 0 to 100"}, 1)
    elif args[0] in ("shuffle", "repeat") and len(args) > 1:
        req["value"] = args[1]
    reply(ask_player(req, start=args[0] in ("play", "toggle")))



# -- YouTube's videos: the side panel's YouTube tab -------------------------
# The same YouTube session as the music (Google's cookies are youtube.com's,
# music. and www. alike), read through yt-dlp: it follows YouTube's pages as
# they change, so nothing here names YouTube's own structures. Home is
# yt-dlp's :ytrec (the recommendations of your home page), Subscriptions its
# :ytsubs (your subscriptions' latest videos), a search ytsearchN:. Each
# answer is kept (videos-<feed>.json in the cache) so the tab shows the last
# one at once while the next comes (2-3 s for 30 videos).
VIDEO_FEEDS = {"home": ":ytrec", "subscriptions": ":ytsubs"}
VIDEO_PAGE = 30
VIDEO_MAX = 150
YOUTUBE_WATCH = "https://www.youtube.com/watch?v={}"
# A channel's page: its id, its @handle, or the older /c/ and /user/ names.
CHANNEL_URL = re.compile(r"^https://(?:www\.|m\.)?youtube\.com/(?:channel/UC[A-Za-z0-9_-]{22}|@[^/?#\s]{1,100}"
                         r"|c/[^/?#\s]{1,100}|user/[^/?#\s]{1,100})")


def channel_url(e):
    """The channel page of an entry (or of a list), "" when unknown."""
    for url in (e.get("channel_url"), e.get("uploader_url")):
        m = CHANNEL_URL.match(str(url or ""))
        if m:
            return m.group(0).replace("://m.", "://www.")
    cid = str(e.get("channel_id") or "")
    return f"https://www.youtube.com/channel/{cid}" if re.fullmatch(r"UC[A-Za-z0-9_-]{22}", cid) else ""


def video_of(e):
    """A video as the tab shows it, or None (a channel, a playlist, a short
    without an id)."""
    vid = str(e.get("id") or "")
    if not VIDEO_ID.match(vid) or e.get("_type") not in (None, "url", "video"):
        return None
    if e.get("ie_key") not in (None, "Youtube"):
        return None
    live = e.get("live_status") in ("is_live", "is_upcoming")
    cid = str(e.get("channel_id") or "")
    return {"id": vid, "title": str(e.get("title") or ""),
            "channel": str(e.get("channel") or e.get("uploader") or ""), "channelUrl": channel_url(e),
            "channelId": cid if re.fullmatch(r"UC[A-Za-z0-9_-]{22}", cid) else "",
            # When it came out (approximate: YouTube's "3 days ago"), 0 when
            # the list doesn't say (shorts).
            "published": int(e.get("timestamp") or 0),
            "duration": int(e.get("duration") or 0), "views": int(e.get("view_count") or 0),
            "live": live, "upcoming": e.get("live_status") == "is_upcoming",
            # A small picture every video has (320x180), loaded by the panel.
            "thumb": f"https://i.ytimg.com/vi/{vid}/mqdefault.jpg"}


def subscribed_channel(e):
    """A channel of your subscriptions list, or None."""
    cid = str(e.get("channel_id") or e.get("id") or "")
    if not re.fullmatch(r"UC[A-Za-z0-9_-]{22}", cid):
        return None
    pics = [t for t in (e.get("thumbnails") or []) if isinstance(t, dict) and t.get("url")]
    avatar = str(max(pics, key=lambda t: t.get("width") or 0)["url"]) if pics else ""
    if avatar.startswith("//"):
        avatar = "https:" + avatar
    return {"id": cid, "name": str(e.get("title") or e.get("channel") or ""),
            "url": channel_url(e) or f"https://www.youtube.com/channel/{cid}",
            "followers": int(e.get("channel_follower_count") or 0),
            "avatar": avatar if avatar.startswith("https://") else ""}


def channel_playlist(e):
    """A playlist of a channel's Playlists tab, or None."""
    pid = str(e.get("id") or "")
    if not re.fullmatch(r"[A-Za-z0-9_-]{10,64}", pid) or e.get("ie_key") not in (None, "YoutubeTab"):
        return None
    pics = [t for t in (e.get("thumbnails") or []) if isinstance(t, dict) and str(t.get("url") or "").startswith("https://")]
    return {"id": pid, "title": str(e.get("title") or ""), "count": int(e.get("playlist_count") or 0),
            "thumb": str(max(pics, key=lambda t: t.get("width") or 0)["url"]) if pics else ""}


CHANNEL_TABS = {"latest": "/videos", "shorts": "/shorts", "live": "/streams", "playlists": "/playlists"}


def videos_copy_path(feed):
    return os.path.join(cache_dir(), f"videos-{feed}.json")


def oembed(vid):
    """YouTube's oEmbed answer about a video (~0.1 s, no sign-in), {} when
    it can't say (private, removed, no network)."""
    url = "https://www.youtube.com/oembed?format=json&url=" + urllib.parse.quote(YOUTUBE_WATCH.format(vid), safe="")
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": UA}), timeout=10) as r:
            answer = json.loads(r.read(65536))
    except (OSError, ValueError):
        return {}
    return answer if isinstance(answer, dict) else {}


def channel_of_video(vid):
    """A video's channel page through YouTube's oEmbed (~0.1 s; yt-dlp's
    flat lists leave it out for some videos), "" when it can't say."""
    m = CHANNEL_URL.match(str(oembed(vid).get("author_url") or ""))
    return m.group(0).replace("://m.", "://www.") if m else ""


def yt_dlp_run(argv):
    """yt-dlp with these arguments: its code, stdout, stderr. In this very
    process where the warm helper loaded it already (cmd_warm: half a second
    less), its own program otherwise, and for two at once."""
    if "yt_dlp" not in sys.modules or threading.current_thread() is not threading.main_thread():
        return subprocess.run(argv, capture_output=True, text=True, timeout=90)
    import io
    import signal
    import yt_dlp

    def late(_signum, _frame):
        raise subprocess.TimeoutExpired(argv[0], 90)

    said, errors, code = io.StringIO(), io.StringIO(), 0
    signal.signal(signal.SIGALRM, late)
    signal.alarm(90)
    try:
        with contextlib.redirect_stdout(said), contextlib.redirect_stderr(errors):
            try:
                yt_dlp.main(argv[1:])
            except SystemExit as stop:
                code = stop.code if isinstance(stop.code, int) else int(bool(stop.code))
    finally:
        signal.alarm(0)
    return subprocess.CompletedProcess(argv, code, said.getvalue(), errors.getvalue())


def run_video_feed(target, count, cookie, top=None, parse=None, extra=()):
    """yt-dlp's flat list of `target` (count at most): (videos, error), each
    entry read by `parse` (video_of); the list's own fields (a channel's
    name…) into `top` when given; `extra`: more yt-dlp arguments."""
    parse = parse or video_of
    # Each video's date from YouTube's "3 days ago" (no extra request: every
    # list but shorts says it; the panel shows it, New keeps the last 30 days).
    argv = [YT_DLP, "--flat-playlist", "-J", "--no-warnings", "--extractor-args", "youtubetab:approximate_date",
            *extra, "--playlist-end", str(count), target]
    # The session as a cookie file only while yt-dlp reads it (one per run:
    # two feeds may be asked at once).
    cookies = write_cookies_file(cookie, f"videos-cookies-{os.getpid()}.txt") if cookie else None
    if cookies:
        argv[1:1] = ["--cookies", cookies]
    try:
        r = yt_dlp_run(argv)
    except (OSError, subprocess.TimeoutExpired) as exc:
        return None, f"yt-dlp didn't answer ({exc})"
    finally:
        if cookies:
            with contextlib.suppress(OSError):
                os.unlink(cookies)
    if r.returncode != 0:
        lines = [ln for ln in r.stderr.strip().splitlines() if ln.startswith("ERROR")] or r.stderr.strip().splitlines()
        return None, (lines[-1] if lines else f"yt-dlp failed ({r.returncode})").removeprefix("ERROR: ")
    try:
        answer = json.loads(r.stdout or "{}")
        entries = answer.get("entries") or []
    except (ValueError, AttributeError):
        return None, "yt-dlp's answer wasn't readable"
    if top is not None:
        top.update({k: v for k, v in answer.items() if k != "entries"})
    seen, items = set(), []
    for e in entries:
        v = parse(e) if isinstance(e, dict) else None
        if v and v["id"] not in seen:
            seen.add(v["id"])
            items.append(v)
    return items, None


# -- New: your subscriptions' videos you haven't seen yet ---------------------
# Seen = in YouTube's watch history (:ythis, its latest NEW_HISTORY, kept
# here too so they stay seen once they scroll out of it), opened from the tab
# (`watch`), or marked seen (`videos seen`). Kept SEEN_KEEP days, SEEN_MAX
# videos at most, in videos-seen.json beside the session's who.
SEEN_KEEP = 120 * 86400
SEEN_MAX = 5000
NEW_HISTORY = 300
# Older than this (when YouTube says when it came out): not new any more.
NEW_MAX_AGE = 30 * 86400


def seen_path():
    return os.path.join(state_dir(), "videos-seen.json")


def seen_ids():
    data = read_json(seen_path(), {})
    seen = data.get("seen") if isinstance(data, dict) else None
    return set(seen) if isinstance(seen, dict) else set()


def mark_seen(ids):
    """The videos `ids` seen now; how many weren't yet."""
    import fcntl
    ids = [i for i in ids if VIDEO_ID.match(str(i))]
    with open(os.path.join(state_dir(), "videos-seen.lock"), "a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        data = read_json(seen_path(), {})
        seen = data.get("seen") if isinstance(data, dict) and isinstance(data.get("seen"), dict) else {}
        now = int(time.time())
        added = sum(1 for i in ids if i not in seen)
        for i in ids:
            seen[i] = now
        kept = sorted(((k, v) for k, v in seen.items() if VIDEO_ID.match(str(k)) and isinstance(v, (int, float))
                       and now - v < SEEN_KEEP), key=lambda kv: -kv[1])[:SEEN_MAX]
        write_private(seen_path(), {"seen": dict(kept)})
    return added


def unseen(items, seen, now=None):
    now = now or time.time()
    return [v for v in items if v["id"] not in seen and not (v.get("published") and now - v["published"] > NEW_MAX_AGE)]


def new_videos(count, cookie):
    """(videos, error, history error): the subscriptions' latest you haven't
    seen, newest first, `count` at most."""
    want = min(300, max(60, count * 2))
    with concurrent.futures.ThreadPoolExecutor(2) as pool:
        subs = pool.submit(run_video_feed, ":ytsubs", want, cookie)
        history = pool.submit(run_video_feed, ":ythis", NEW_HISTORY, cookie)
        items, error = subs.result()
        watched, history_error = history.result()
    if error:
        return None, error, history_error
    if watched:
        mark_seen([v["id"] for v in watched])
    return unseen(items, seen_ids())[:count], None, history_error


def cmd_videos(args):
    usage = ("usage: nixbook-ytmusic videos home|subscriptions|new [--count N] [--cached] | videos seen ID...|--all"
             " | videos search WORDS... [--count N]"
             " | videos channel URL|VIDEO [--count N] | videos channels [--cached]")
    if not args:
        out({"error": usage}, 1)
    count = VIDEO_PAGE
    if "--count" in args:
        i = args.index("--count")
        try:
            count = max(1, min(VIDEO_MAX, int(args[i + 1])))
        except (IndexError, ValueError):
            out({"error": usage}, 1)
        args = args[:i] + args[i + 2:]
    feed = args[0]
    if feed in ("subscribe", "unsubscribe"):
        # The account's subscriptions (YouTube Music's artists are YouTube's
        # channels: one list), with the session; the kept list follows.
        cid = args[1] if len(args) > 1 else ""
        if not re.fullmatch(r"UC[A-Za-z0-9_-]{22}", cid):
            out({"error": f"videos {feed}: a channel id (UC…)"}, 1)
        if not session():
            out({"error": "not signed in: Settings > Apps & accounts > YouTube Music > Use my browser's session",
                 "signedOut": True}, 1)
        try:
            if feed == "subscribe":
                signed_in(lambda yt: yt.subscribe_artist(cid))
            else:
                signed_in(lambda yt: yt.unsubscribe_artists([cid]))
        except Error:
            raise
        except Exception as exc:  # noqa: BLE001 — ytmusicapi raises many kinds
            out({"error": f"YouTube didn't {feed}: {exc}"}, 1)
        copy = read_json(videos_copy_path("channels"), None)
        if isinstance(copy, dict) and isinstance(copy.get("channels"), list):
            chans = [c for c in copy["channels"] if c.get("id") != cid]
            if feed == "subscribe":
                # Its name and picture come with the next refresh.
                chans.insert(0, {"id": cid, "name": "", "url": f"https://www.youtube.com/channel/{cid}",
                                 "followers": 0, "avatar": ""})
            write_private(videos_copy_path("channels"), dict(copy, channels=chans))
        out({"ok": True, "channel": cid, "subscribed": feed == "subscribe"})
    if feed == "seen":
        # Videos marked seen (out of New); --all: every one New shows.
        ids = [a for a in args[1:] if a != "--all"]
        copy = read_json(videos_copy_path("new"), None)
        if "--all" in args and isinstance(copy, dict):
            ids += [v.get("id") for v in copy.get("items") or [] if isinstance(v, dict)]
        if not ids or any(not VIDEO_ID.match(str(i)) for i in ids):
            out({"error": "videos seen: video ids, or --all"}, 1)
        added = mark_seen(ids)
        if isinstance(copy, dict) and isinstance(copy.get("items"), list):
            write_private(videos_copy_path("new"), dict(copy, items=unseen(copy["items"], set(ids))))
        out({"ok": True, "seen": added})
    if feed == "new":
        # Your subscriptions' videos you haven't seen yet.
        if "--cached" in args:
            copy = read_json(videos_copy_path("new"), None)
            if not isinstance(copy, dict):
                out({"feed": "new", "items": [], "at": 0, "none": True})
            out(dict(copy, items=unseen(copy.get("items") or [], seen_ids())))
        cookie = session()
        if not cookie:
            out({"error": "not signed in: Settings > Apps & accounts > YouTube Music > Use my browser's session",
                 "signedOut": True}, 1)
        items, error, history_error = new_videos(count, cookie)
        if any(e and REFUSED.search(e) for e in (error, history_error)):
            renewed = renew_session()
            if renewed:
                items, error, history_error = new_videos(count, renewed)
        if error:
            out({"error": f"YouTube didn't give your subscriptions' videos: {error}"}, 1)
        answer = {"feed": "new", "items": items, "at": int(time.time())}
        if history_error:
            # Without it, only what you opened here or marked counts as seen.
            answer["historyError"] = history_error
        write_private(videos_copy_path("new"), answer)
        out(answer)
    if feed == "video":
        # One video by its id (a link pasted in the tab's search field).
        vid = args[1] if len(args) > 1 else ""
        if not VIDEO_ID.match(vid):
            out({"error": "videos video: a YouTube video id"}, 1)
        info = oembed(vid)
        m = CHANNEL_URL.match(str(info.get("author_url") or ""))
        out({"feed": "video", "items": [{
            "id": vid, "title": str(info.get("title") or ""), "channel": str(info.get("author_name") or ""),
            "channelUrl": m.group(0).replace("://m.", "://www.") if m else "", "channelId": "", "published": 0,
            "duration": 0, "views": 0,
            "live": False, "upcoming": False, "thumb": f"https://i.ytimg.com/vi/{vid}/mqdefault.jpg"}],
             "found": bool(info), "at": int(time.time())})
    if feed == "channels":
        # The channels you're subscribed to (YouTube's feed/channels page).
        if "--cached" in args:
            copy = read_json(videos_copy_path("channels"), None)
            out(copy if isinstance(copy, dict) else {"feed": "channels", "channels": [], "at": 0, "none": True})
        cookie = session()
        if not cookie:
            out({"error": "not signed in: Settings > Apps & accounts > YouTube Music > Use my browser's session",
                 "signedOut": True}, 1)
        target, most = "https://www.youtube.com/feed/channels", 2000
        channels, error = run_video_feed(target, most, cookie, parse=subscribed_channel)
        if (error and REFUSED.search(error)) or (not error and not channels):
            renewed = renew_session()
            if renewed:
                channels, error = run_video_feed(target, most, renewed, parse=subscribed_channel)
        if error:
            out({"error": f"YouTube didn't give your subscriptions: {error}"}, 1)
        answer = {"feed": "channels", "channels": channels, "at": int(time.time())}
        write_private(videos_copy_path("channels"), answer)
        out(answer)
    if feed == "playlist":
        # A playlist's videos (a channel's Playlists tab), signed in or not.
        pid = args[1] if len(args) > 1 else ""
        if not re.fullmatch(r"[A-Za-z0-9_-]{10,64}", pid):
            out({"error": "videos playlist: a playlist id"}, 1)
        top = {}
        items, error = run_video_feed(f"https://www.youtube.com/playlist?list={pid}", count, session(), top)
        if error:
            out({"error": f"YouTube didn't give this playlist: {error}"}, 1)
        out({"feed": "playlist", "playlist": {"id": pid, "title": str(top.get("title") or ""),
                                              "count": int(top.get("playlist_count") or 0)},
             "items": items, "at": int(time.time())})
    if feed == "channel":
        # A channel's tab (its latest videos by default, newest first), or a
        # search in it; signed in or not.
        tab = "latest"
        if "--tab" in args:
            i = args.index("--tab")
            tab = args[i + 1] if i + 1 < len(args) else ""
            args = args[:i] + args[i + 2:]
        query = ""
        if "--query" in args:
            i = args.index("--query")
            query = " ".join(args[i + 1:]).strip()[:200]
            args = args[:i]
            if not query:
                out({"error": "videos channel --query: the words to search for"}, 1)
        if tab not in CHANNEL_TABS and tab != "popular":
            out({"error": "videos channel --tab: latest, popular, shorts, live or playlists"}, 1)
        url = (args[1] if len(args) > 1 else "").strip()
        # A video's id: its channel (a feed entry without the channel's link).
        if VIDEO_ID.match(url):
            url = channel_of_video(url)
            if not url:
                out({"error": "YouTube didn't say whose video it is"}, 1)
        m = CHANNEL_URL.match(url)
        if not m:
            out({"error": "videos channel: a YouTube channel's link (youtube.com/channel/UC…, /@name…) or a video id"}, 1)
        page = m.group(0).replace("://m.", "://www.")
        top = {}
        if query:
            target = page + "/search?query=" + urllib.parse.quote(query)
        elif tab == "popular":
            # YouTube's own "Popular videos" list of the channel (UULP + the
            # id: its videos by views); the id from its page when the link is
            # an @name.
            cid = (re.search(r"/channel/UC([A-Za-z0-9_-]{22})", page) or [None, ""])[1]
            if not cid:
                run_video_feed(page + "/videos", 1, session(), top)
                cid = (re.search(r"/channel/UC([A-Za-z0-9_-]{22})", channel_url(top)) or [None, ""])[1]
                if not cid:
                    out({"error": "YouTube didn't say which channel that is"}, 1)
            target = f"https://www.youtube.com/playlist?list=UULP{cid}"
        else:
            target = page + CHANNEL_TABS[tab]
        parse = channel_playlist if tab == "playlists" and not query else None
        list_top = {}
        items, error = run_video_feed(target, count, session(), list_top, parse=parse)
        if error:
            out({"error": f"YouTube didn't give this channel's videos: {error}"}, 1)
        # The channel's own name and link (the popular list is a playlist:
        # its owner's).
        top = top or list_top
        page = channel_url(top) or channel_url(list_top) or page
        name = str(top.get("channel") or top.get("uploader") or list_top.get("channel") or "")
        if parse is None:
            for v in items:
                v["channel"] = v["channel"] or name
                v["channelUrl"] = v["channelUrl"] or page
        out({"feed": "channel", "tab": tab, "query": query,
             "channel": {"name": name, "url": page, "followers": int(top.get("channel_follower_count") or 0)},
             "items": items, "at": int(time.time())})
    if feed == "search":
        query = " ".join(a for a in args[1:] if a != "--cached").strip()[:200]
        if not query:
            out({"error": usage}, 1)
        # Signed in or not: a search answers either way (signed in, as on
        # youtube.com: what you watch counts).
        items, error = run_video_feed(f"ytsearch{count}:{query}", count, session())
        if error:
            out({"error": f"YouTube didn't answer the search: {error}"}, 1)
        out({"feed": "search", "query": query, "items": items, "at": int(time.time())})
    if feed not in VIDEO_FEEDS:
        out({"error": usage}, 1)
    if "--cached" in args:
        copy = read_json(videos_copy_path(feed), None)
        out(copy if isinstance(copy, dict) else {"feed": feed, "items": [], "at": 0, "none": True})
    cookie = session()
    if not cookie:
        out({"error": "not signed in: Settings > Apps & accounts > YouTube Music > Use my browser's session",
             "signedOut": True}, 1)
    items, error = run_video_feed(VIDEO_FEEDS[feed], count, cookie)
    # Google rotates a browser's cookies: the copy kept here can stop
    # working (refused, or an empty feed); renewed once from the browser.
    if (error and REFUSED.search(error)) or (not error and not items):
        renewed = renew_session()
        if renewed:
            items, error = run_video_feed(VIDEO_FEEDS[feed], count, renewed)
    if error:
        out({"error": f"YouTube didn't give your {feed} page: {error}"}, 1)
    answer = {"feed": feed, "items": items, "at": int(time.time())}
    write_private(videos_copy_path(feed), answer)
    out(answer)


def video_window(pid, path):
    """Under niri, the windows process `pid` opens (a video's mpv) get their
    column maximized, what Mod+Z does: the whole width of the work area,
    gaps and bar kept, where mpv's own --window-maximized is niri's
    maximize-to-edges. niri has no such rule for one window only and its
    action is for the focused column, so this follows niri's events until the
    process ends: a new tiled window of it that is focused (or gets the focus
    within 3 s of opening) is maximized, once."""
    def alive():
        try:
            os.kill(pid, 0)
        except ProcessLookupError:
            return False
        except OSError:
            pass
        return True

    def maximize():
        with contextlib.suppress(OSError):
            with socket.socket(socket.AF_UNIX) as s:
                s.settimeout(3)
                s.connect(path)
                s.sendall(b'{"Action":{"MaximizeColumn":{}}}\n')
                s.recv(4096)

    seen, waiting, buf = set(), {}, b""
    with socket.socket(socket.AF_UNIX) as s:
        s.connect(path)
        s.sendall(b'"EventStream"\n')
        while alive():
            if b"\n" not in buf:
                s.settimeout(2)
                try:
                    chunk = s.recv(65536)
                except TimeoutError:
                    continue
                if not chunk:
                    return
                buf += chunk
                continue
            line, buf = buf.split(b"\n", 1)
            try:
                event = json.loads(line)
            except ValueError:
                continue
            if not isinstance(event, dict):
                continue
            if "WindowsChanged" in event:
                # The windows already there: not ours to touch.
                seen.update(w.get("id") for w in event["WindowsChanged"].get("windows", []))
            elif "WindowOpenedOrChanged" in event:
                w = event["WindowOpenedOrChanged"].get("window", {})
                wid = w.get("id")
                if w.get("pid") != pid or wid in seen:
                    continue
                seen.add(wid)
                if w.get("is_floating"):
                    continue
                if w.get("is_focused"):
                    maximize()
                else:
                    waiting[wid] = time.monotonic()
            elif "WindowFocusChanged" in event:
                wid = event["WindowFocusChanged"].get("id")
                if wid in waiting and time.monotonic() - waiting.pop(wid) < 3:
                    maximize()


def mpv_ask(conn, *props):
    """Properties of the mpv at the other end of conn (its JSON IPC), asked
    together (one round trip), as a list; one mpv hasn't (nothing loaded
    yet): None."""
    conn.sendall(b"".join(json.dumps({"command": ["get_property", prop], "request_id": i + 1}).encode() + b"\n"
                          for i, prop in enumerate(props)))
    got, buf = {}, b""
    while len(got) < len(props):
        chunk = conn.recv(65536)
        if not chunk:
            raise OSError("mpv went away")
        buf += chunk
        while b"\n" in buf:
            line, buf = buf.split(b"\n", 1)
            with contextlib.suppress(ValueError, AttributeError):
                msg = json.loads(line)
                rid = msg.get("request_id")
                if isinstance(rid, int) and 1 <= rid <= len(props):
                    got[rid] = msg.get("data")
    return [got[i + 1] for i in range(len(props))]


# Where each video was left (`watch` resumes it there): this computer's own,
# YouTube not telling an outside player where it resumes.
POSITIONS_MAX = 500
POSITIONS_KEEP = 120 * 86400


def positions_path():
    return os.path.join(state_dir(), "video-positions.json")


def saved_position(vid):
    """Where vid was left, if it is worth resuming (not at its start, not
    finished): seconds, else 0."""
    got = (read_json(positions_path(), {}) or {}).get("videos") or {}
    e = got.get(vid) if isinstance(got, dict) else None
    if not isinstance(e, dict):
        return 0
    pos, length = e.get("pos") or 0, e.get("len") or 0
    if not isinstance(pos, (int, float)) or pos < 10 or (length and pos > length - 30):
        return 0
    return int(pos)


def save_position(vid, pos, length):
    import fcntl
    with open(os.path.join(state_dir(), "video-positions.lock"), "a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        got = (read_json(positions_path(), {}) or {}).get("videos") or {}
        now = int(time.time())
        got = got if isinstance(got, dict) else {}
        got[vid] = {"pos": round(pos, 1), "len": round(length or 0), "at": now}
        kept = sorted(((k, v) for k, v in got.items() if VIDEO_ID.match(str(k)) and isinstance(v, dict)
                       and now - (v.get("at") or 0) < POSITIONS_KEEP), key=lambda kv: -kv[1]["at"])[:POSITIONS_MAX]
        write_private(positions_path(), {"videos": dict(kept)})


VIDEO_POLL = 5      # seconds between two looks at the video's mpv
POSITION_EVERY = 60  # seconds of playing between two saves of the position


def video_history(vid, path, start=0):
    """`watch`'s video followed: mpv's position read every VIDEO_POLL s over
    its IPC socket (path), kept here (where it resumes: every POSITION_EVERY
    s of playing, at once on a pause and at the end) and told to the
    account's history (WatchHistory: played, and watched once at its end);
    a link mpv moved on to (a playlist, OpenUri) is followed by its id.
    While it is paused only `path` and `pause` are asked: nothing else
    moves."""
    history = WatchHistory()
    tell = history_on() and bool(session())
    if tell:
        history.begin(vid, start)
    conn = None
    for _ in range(120):  # mpv's window comes up in a few seconds
        try:
            conn = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            conn.connect(path)
            break
        except OSError:
            conn.close()
            conn = None
            time.sleep(0.5)
    if conn is None:
        return
    conn.settimeout(10)
    pos, length, current, saved, paused = None, 0.0, vid, 0.0, False

    def keep(final=False):
        nonlocal saved
        # Not every few seconds: each save rewrites the positions file,
        # which would keep the disk awake while mpv plays from its cache.
        if pos is not None and (final or abs(pos - saved) >= POSITION_EVERY):
            saved = pos
            with contextlib.suppress(OSError, ValueError):
                save_position(current, pos, length)
        if tell:
            history.progress(pos, final=final)

    try:
        while True:
            moving = ("time-pos", "duration", "eof-reached")
            got = mpv_ask(conn, "path", "pause", *(() if paused else moving))
            url, now_paused = got[0] or "", got[1] is True
            m = re.search(r"(?:[?&]v=|youtu\.be/)([A-Za-z0-9_-]{11})", str(url))
            if m and m.group(1) != current:
                keep(final=True)
                current, pos, length, saved = m.group(1), None, 0.0, 0.0
                if tell:
                    history.begin(current)
            if paused and now_paused:
                time.sleep(VIDEO_POLL)
                continue
            p, d, eof = got[2:] if not paused else mpv_ask(conn, *moving)
            if isinstance(p, (int, float)):
                pos = float(p)
                length = float(d) if isinstance(d, (int, float)) else length
                if eof is True and length:
                    pos = length
                # A pause: kept (and told) at once.
                keep(final=now_paused)
            paused = now_paused
            time.sleep(VIDEO_POLL)
    except OSError:
        pass
    finally:
        conn.close()
    keep(final=True)
    if tell:
        # The last pings run on threads: given time before this process ends.
        time.sleep(8)


def cmd_video_window(args):
    """`video-window PID`: see video_window (used by `watch`, and by the
    Jellyfin player's mpv, which nixbook starts through a wrapper)."""
    path = os.environ.get("NIRI_SOCKET")
    if not args or not args[0].isdigit():
        out({"error": "usage: nixbook-ytmusic video-window PID"}, 1)
    if path:
        with contextlib.suppress(OSError):
            video_window(int(args[0]), path)


def cmd_video_ready(args):
    if not args or not VIDEO_ID.match(args[0]):
        out({"error": "usage: nixbook-ytmusic video-ready VIDEO"}, 1)
    with contextlib.suppress(OSError, subprocess.TimeoutExpired):
        subprocess.run([YTDL, "--ready", args[0]], timeout=40, stdin=subprocess.DEVNULL)
    out({"ok": True})


def cmd_watch(args):
    """A video in mpv, on its own (the shell starts this through niri, so it
    outlives the shell): the user's mpv first, for their configuration, its
    yt-dlp hook given this package's yt-dlp in case theirs has none."""
    if not args or not VIDEO_ID.match(args[0]):
        out({"error": "usage: nixbook-ytmusic watch VIDEO [--start SECONDS] [--volume 0-100]"}, 1)
    vid, start, volume = args[0], 0, None
    if "--start" in args:
        try:
            start = max(0, int(float(args[args.index("--start") + 1])))
        except (IndexError, ValueError):
            out({"error": "--start: seconds"}, 1)
    if "--volume" in args:
        # The volume the tab's slider was last left at.
        try:
            volume = max(0, min(100, int(float(args[args.index("--volume") + 1]))))
        except (IndexError, ValueError):
            out({"error": "--volume: 0 to 100"}, 1)
    # Where it was left, unless told where to start.
    if "--start" not in args:
        with contextlib.suppress(OSError, ValueError):
            start = saved_position(vid)
    # Seen: out of New (never in the way of watching).
    with contextlib.suppress(OSError, ValueError):
        mark_seen([vid])
    # The music in the background stops for the video (not started if it
    # isn't running).
    ask_player({"cmd": "control", "action": "pause"}, start=False)
    mpv = shutil.which("mpv") or MPV
    # Every format of the video is a track (mpv's all_formats), but not those
    # yt-dlp gives no codec for (YouTube's HLS audio, 233/234): picked in the
    # audio menu, they played silence.
    argv = [mpv, f"--script-opts-append=ytdl_hook-ytdl_path={YTDL}",
            "--script-opts-append=ytdl_hook-force_all_formats=no", *MPV_NETWORK,
            # Nothing looked for in the streams before playing: YouTube says
            # what they are (1 to 2 s less for a 4K one).
            "--demuxer-lavf-probe-info=no",
            "--force-window=immediate"]
    # The window takes the whole width, as Mod+Z would make it (beside a
    # pinned side panel, gaps kept): under niri a child of this process, which
    # mpv replaces, maximizes its column when it opens (video_window);
    # elsewhere mpv asks the compositor itself.
    niri = os.environ.get("NIRI_SOCKET")
    if not niri:
        argv.append("--window-maximized=yes")
    if start:
        argv.append(f"--start={start}")
    if volume is not None:
        argv.append(f"--volume={volume}")
    # Its socket, for what follows it into the account's history.
    ipc = os.path.join(runtime_dir(), f"video-{os.getpid()}.sock")
    argv.append(f"--input-ipc-server={ipc}")
    argv.append(YOUTUBE_WATCH.format(vid))
    sys.stdout.flush()
    # Followed by a process of its own, twice forked: not left a zombie
    # under mpv, which won't reap it.
    child = os.fork()
    if child == 0:
        with contextlib.suppress(Exception):
            os.setsid()
            if os.fork() == 0:
                null = os.open(os.devnull, os.O_RDWR)
                for fd in (0, 1):
                    os.dup2(null, fd)
                video_history(vid, ipc, start)
                with contextlib.suppress(OSError):
                    os.remove(ipc)
        os._exit(0)
    with contextlib.suppress(ChildProcessError):
        os.waitpid(child, 0)
    if niri:
        pid = os.getpid()
        if os.fork() == 0:
            with contextlib.suppress(Exception):
                os.setsid()
                null = os.open(os.devnull, os.O_RDWR)
                for fd in (0, 1, 2):
                    os.dup2(null, fd)
                video_window(pid, niri)
            os._exit(0)
    os.execv(mpv, argv)

# -- Last.fm: Dux Music's own sign-in ----------------------------------------
def cmd_lastfm(args):
    try:
        out(dux().lastfm(args[0] if args else "status"))
    except dux().DuxError as exc:
        out({"error": str(exc)}, 1)


# -- your YouTube history ---------------------------------------------------
# What plays here goes in the account's history as it would from YouTube's
# own player: the video added when it starts (its player answer's
# videostatsPlaybackUrl, what ytmusicapi's add_history_item sends), and how
# far it went (videostatsWatchtimeUrl with st 0 → et the position, which is
# what yt-dlp's --mark-watched sends with the length): YouTube's red bar
# under a video and where it resumes. For the videos `watch` opens (Dux Music
# tells of its songs itself). The shell setting media.youtubeHistory (default
# on) turns it off; NIXBOOK_YTMUSIC_HISTORY=0/1 overrides it.
HISTORY_EVERY = 60     # seconds between two progress pings while playing
HISTORY_MIN = 5        # less than that heard: not in the history
CPN_ALPHABET = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_"


def shell_config():
    base = os.environ.get("XDG_CONFIG_HOME") or os.path.join(os.path.expanduser("~"), ".config")
    return read_json(os.path.join(base, "nixbook-shell", "config.json"), {}) or {}


def history_on():
    env = os.environ.get("NIXBOOK_YTMUSIC_HISTORY")
    if env in ("0", "1"):
        return env == "1"
    return (shell_config().get("media") or {}).get("youtubeHistory", True) is not False


def stats_url(base, params):
    """A videostats link with its own query kept and ours over it."""
    parsed = urllib.parse.urlparse(base)
    qs = urllib.parse.parse_qs(parsed.query)
    qs.update({k: [str(v)] for k, v in params.items()})
    return parsed._replace(query=urllib.parse.urlencode(qs, True)).geturl()


YOUTUBE_ORIGIN = "https://www.youtube.com"
YOUTUBE_WEB_VERSION = "2.20260708.00.00"  # yt-dlp's WEB client's


def youtube_headers(cookie, json_body=True):
    """The session as youtube.com's own pages send it (SAPISIDHASH for that
    origin: YouTube Music's is for music.youtube.com)."""
    sapisid = (re.search(r"__Secure-3PAPISID=([^;]+)", cookie) or [None, ""])[1]
    stamp = str(int(time.time()))
    digest = hashlib.sha1(f"{stamp} {sapisid} {YOUTUBE_ORIGIN}".encode()).hexdigest()
    h = {"user-agent": UA, "accept-language": "en-US,en;q=0.9", "x-goog-authuser": "0",
         "origin": YOUTUBE_ORIGIN, "x-origin": YOUTUBE_ORIGIN,
         "authorization": f"SAPISIDHASH {stamp}_{digest}", "cookie": cookie}
    if json_body:
        h["content-type"] = "application/json"
    return h


def youtube_player(vid, cookie):
    """youtube.com's player answer for a video (what an ordinary video's
    tracking links come from: YouTube Music's player says "unavailable")."""
    body = {"context": {"client": {"clientName": "WEB", "clientVersion": YOUTUBE_WEB_VERSION, "hl": "en"}},
            "videoId": vid}
    req = urllib.request.Request(f"{YOUTUBE_ORIGIN}/youtubei/v1/player?prettyPrint=false",
                                 data=json.dumps(body).encode(), headers=youtube_headers(cookie))
    with urllib.request.urlopen(req, timeout=20) as r:
        return json.loads(r.read() or b"{}")


def youtube_link(url):
    """A tracking link from a player's answer, kept only when it goes to
    YouTube (youtube.com or one of its hosts: s.youtube.com,
    music.youtube.com…): the whole Google session goes with it
    (youtube_ping). Else ""."""
    try:
        parsed = urllib.parse.urlparse(str(url or ""))
        host = (parsed.hostname or "").lower()
    except ValueError:
        return ""
    if parsed.scheme != "https" or not (host == "youtube.com" or host.endswith(".youtube.com")):
        return ""
    return str(url)


def youtube_ping(url, cookie):
    if not youtube_link(url):
        raise Error("not a YouTube link: the session isn't sent there")
    req = urllib.request.Request(url, headers=youtube_headers(cookie, json_body=False))
    with urllib.request.urlopen(req, timeout=20) as r:
        r.read()
        return r.status


class _Play:
    """One video's history (WatchHistory): kept by the pings still running
    for it after the next one began."""

    def __init__(self, vid, start):
        self.vid, self.start = vid, float(start or 0)
        # urls: None = not asked yet, False = none (signed out, no
        # tracking), else the two links.
        self.cookie, self.urls, self.length = None, None, 0.0
        self.cpn = "".join(random.choice(CPN_ALPHABET) for _ in range(16))
        self.sent_at = self.t0 = time.monotonic()
        self.sent_pos, self.started, self.finished = -1.0, False, False
        # While its links are asked: what to send once they are there.
        self.asking, self.pending = False, None


class WatchHistory:
    """One video at a time: begin(vid) when it starts, progress(pos) as it
    plays (sent at most every HISTORY_EVERY seconds; final: now). The player answer with the tracking links is asked
    only when there is something to send (a video left before
    HISTORY_MIN costs no request). Every request runs on a thread of its
    own; a failure is logged, never in the way of playing. The shell's
    setting is read again before each ping: turned off, it stops the video
    already playing too."""

    def __init__(self):
        self.lock, self.play = threading.Lock(), None

    def begin(self, vid, start=0.0):
        """start: where it starts playing (a resume, a link's &t=)."""
        with self.lock:
            if self.play is not None and self.play.vid == vid:
                return
            self.play = _Play(vid, start)

    def _ask(self, play):
        """The player answer's tracking links for play (on its thread), then
        what waited for them sent."""
        if not history_on():
            with self.lock:
                # Asked again at the next ping's time, if turned on again.
                play.asking, play.pending, play.sent_at = False, None, time.monotonic()
            return
        vid, video, cookie, urls = play.vid, {}, session(), False
        try:
            if not cookie:
                raise Error("signed out")
            video = youtube_player(vid, cookie)
            tracking = video.get("playbackTracking") or {}
            urls = {k: youtube_link((tracking.get(k) or {}).get("baseUrl")) for k in
                    ("videostatsPlaybackUrl", "videostatsWatchtimeUrl")}
            if not urls["videostatsPlaybackUrl"]:
                print(f"{APP}: history: {vid}: no playback tracking (signed out?)", file=sys.stderr, flush=True)
                urls = False
        except Exception as exc:  # noqa: BLE001 — signed out, no network…
            print(f"{APP}: history: {vid}: {exc}", file=sys.stderr, flush=True)
            urls = False
        try:
            length = float((video.get("videoDetails") or {}).get("lengthSeconds") or 0)
        except (TypeError, ValueError):
            length = 0.0
        with self.lock:
            play.cookie, play.urls, play.length = cookie, urls, length
            play.asking, pending, play.pending = False, play.pending, None
        if urls and pending:
            self._progress(play, *pending)

    def progress(self, pos, final=False):
        """final: sent now (a pause, a stop, another video); when it is past
        90 % of the length, as watched: YouTube's `final=1`, which marks the
        whole video watched whatever the position, so never sent before."""
        with self.lock:
            play = self.play
        if play is not None:
            self._progress(play, pos, final)

    def _progress(self, play, pos, final):
        with self.lock:
            if play.urls is False or not isinstance(pos, (int, float)) or pos < HISTORY_MIN:
                return
            now = time.monotonic()
            if not final and now - play.sent_at < HISTORY_EVERY:
                return
            if abs(pos - play.sent_pos) < 1:
                return
            if play.urls is None:
                # The links asked now, once; the latest of what comes
                # meanwhile is sent when they are there.
                play.pending = (pos, final)
                if play.asking:
                    return
                play.asking = True
                threading.Thread(target=self._ask, args=(play,), daemon=True).start()
                return
            vid, cookie, urls, length, cpn = play.vid, play.cookie, play.urls, play.length, play.cpn
            # Near its end: watched (yt-dlp's way, a second before the end).
            finished = final and bool(length) and pos >= length * 0.9
            if length and pos >= length - 3:
                pos = max(0.0, length - 1)
            # Its end is said once: the next song's start tells it again.
            if play.finished and abs(pos - play.sent_pos) < 1:
                return
            play.finished = finished
            # The stretch played since the last ping (a seek back or a
            # resume: from where it is now).
            since = play.sent_pos if 0 <= play.sent_pos < pos else \
                play.start if play.start < pos else max(0.0, pos - (now - play.sent_at))
            first, play.started, play.sent_at, play.sent_pos = not play.started, True, now, pos
            rt = now - play.t0
        base = {"ver": 2, "cpn": cpn, "el": "detailpage", "cmt": f"{pos:.3f}"}
        # As YouTube's own player says it: real time since the start,
        # playing or stopped, and the last one marked final.
        watch = dict(base, st=f"{since:.3f}", et=f"{pos:.3f}", rt=f"{rt:.3f}",
                     state="paused" if final else "playing", **({"final": 1} if finished else {}))

        def go():
            # The setting again (at most once a minute while playing):
            # turned off, nothing more is sent.
            if not history_on():
                return
            try:
                # Into the history once it really played (the watchtime
                # alone, without it in the same cpn, moves nothing), then
                # how far.
                if first:
                    youtube_ping(stats_url(urls["videostatsPlaybackUrl"], base), cookie)
                if urls["videostatsWatchtimeUrl"]:
                    youtube_ping(stats_url(urls["videostatsWatchtimeUrl"], watch), cookie)
            except Exception as exc:  # noqa: BLE001
                print(f"{APP}: history: {vid}: {exc}", file=sys.stderr, flush=True)
        threading.Thread(target=go, daemon=True).start()


def write_cookies_file(cookie, name="cookies.txt"):
    """The session as a Netscape cookie file for yt-dlp (0600, runtime dir)."""
    path = os.path.join(runtime_dir(), name)
    lines = ["# Netscape HTTP Cookie File"]
    for part in cookie.split("; "):
        if "=" in part:
            k, v = part.split("=", 1)
            lines.append("\t".join([".youtube.com", "TRUE", "/", "TRUE", "0", k, v]))
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        f.write("\n".join(lines) + "\n")
    return path


# -- Kept warm while a tab is open --------------------------------------------
WARM_IDLE = 180  # seconds without a request


def warm_child(args, text, write):
    """One request in a copy of the helper, its answer into `write`."""
    import io
    sys.stdin = io.StringIO(text)
    said, code = io.StringIO(), 0
    with contextlib.redirect_stdout(said):
        try:
            code = main(args)
        except SystemExit as stop:
            code = stop.code if isinstance(stop.code, int) else int(bool(stop.code))
        except BaseException as exc:  # noqa: BLE001 — said, as a traceback would
            print(f"nixbook-ytmusic: {exc!r}", file=sys.stderr)
            code = 1
    with os.fdopen(write, "wb") as pipe:
        pipe.write(json.dumps({"code": code or 0, "out": said.getvalue()}).encode())


def cmd_warm(_args):
    """For the shell: requests as JSON lines on stdin ({id, args, input}), an
    answer a line ({id, code, out}) as each is done. What takes time to load is
    loaded once, and each request runs in a fork of it: as apart from the
    others as a program of its own. Ends after WARM_IDLE, or with stdin."""
    import selectors
    import signal
    with contextlib.suppress(ImportError):
        import ytmusicapi  # noqa: F401
    with contextlib.suppress(ImportError):
        import yt_dlp
        import yt_dlp.extractor.youtube  # noqa: F401
        yt_dlp.parse_options([])
    watched = selectors.DefaultSelector()
    watched.register(0, selectors.EVENT_READ)
    running, pending, open_ = {}, b"", True
    os.set_blocking(0, False)
    print(json.dumps({"ready": True}), flush=True)
    while open_ or running:
        ready = watched.select(None if running else WARM_IDLE)
        if not ready:
            break
        for key, _ in ready:
            if key.fd != 0:
                request, pid, parts = running[key.fd]
                part = os.read(key.fd, 1 << 16)
                if part:
                    parts.append(part)
                    continue
                watched.unregister(key.fd)
                os.close(key.fd)
                del running[key.fd]
                os.waitpid(pid, 0)
                try:
                    answer = json.loads(b"".join(parts))
                except ValueError:
                    answer = {"code": 1, "out": ""}
                print(json.dumps({"id": request, **answer}, ensure_ascii=False), flush=True)
                continue
            part = os.read(0, 1 << 16)
            if not part:
                watched.unregister(0)
                open_ = False
                continue
            *lines, pending = (pending + part).split(b"\n")
            for line in lines:
                try:
                    asked = json.loads(line)
                    request, args = asked["id"], [str(a) for a in asked["args"]]
                except (ValueError, KeyError, TypeError):
                    continue
                read, write = os.pipe()
                pid = os.fork()
                if pid == 0:
                    status = 1
                    try:
                        os.close(read)
                        for fd in running:
                            os.close(fd)
                        null = os.open(os.devnull, os.O_RDWR)
                        os.dup2(null, 0)
                        os.dup2(null, 1)
                        signal.signal(signal.SIGINT, signal.SIG_DFL)
                        warm_child(args, str(asked.get("input") or ""), write)
                        status = 0
                    finally:
                        sys.stderr.flush()
                        os._exit(status)
                os.close(write)
                running[read] = (request, pid, [])
                watched.register(read, selectors.EVENT_READ)


COMMANDS = {"warm": cmd_warm, "browsers": cmd_browsers, "login-from-browser": cmd_login, "forget": cmd_forget, "status": cmd_status,
            "playlists": cmd_playlists, "playlist": cmd_playlist, "search": cmd_search, "lyrics": cmd_lyrics, "add": cmd_add, "remove": cmd_remove, "create": cmd_create, "delete": cmd_delete, "rename": cmd_rename, "play": cmd_play,
            "play-tracks": cmd_play_tracks, "play-id": cmd_play_id, "control": cmd_control,
            "lastfm": cmd_lastfm, "offline": cmd_offline, "videos": cmd_videos,
            "watch": cmd_watch, "video-ready": cmd_video_ready, "video-window": cmd_video_window}


def main(argv):
    if not argv or argv[0] not in COMMANDS:
        print(__doc__.strip(), file=sys.stderr)
        return 2
    try:
        COMMANDS[argv[0]](argv[1:])
    except Error as exc:
        out({"error": str(exc)}, 1)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
