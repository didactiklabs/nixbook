"""nixbook-ytmusic's player when Dux Music plays (the shell setting
media.duxMusic): every command the player's own socket takes, answered by
Dux Music's daemon (`dmusic daemon`, the nixbook-dux-music user unit). The
library (playlists, search, lyrics, edits) stays ytmusic.py's; the song ids
are the same, YouTube's.

All that nixbook knows of Dux Music is here: its socket (a JSON request a
line, `dmusic ipc list` names the methods) and the answers' fields. Upstream
is packaged as it is; after an update, tests/dux-music.sh runs the real one.
"""
import glob
import hashlib
import json
import os
import socket
import subprocess
import time

UNIT = "nixbook-dux-music"
# A song Dux Music hasn't met is looked up alone, slowly when they are many:
# it is told of a playlist first, whose page has them all.
KNOWN_AFTER = 20


class DuxError(Exception):
    pass


def socket_path():
    """The running daemon's socket, or ""."""
    base = os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}"
    for path in glob.glob(os.path.join(base, "dmusic-*.sock")):
        pid = path.rsplit("-", 1)[1][:-5]
        if pid.isdigit() and os.path.isdir(f"/proc/{pid}"):
            return path
    return ""


def start():
    """The daemon, started when it isn't there (the window starts its own)."""
    if not socket_path():
        command = os.environ.get("NIXBOOK_DUX_MUSIC_START", "").split() or ["systemctl", "--user", "start", UNIT]
        subprocess.run(command, capture_output=True, timeout=20)
        for _ in range(100):
            if socket_path():
                break
            time.sleep(0.1)


def call(method, timeout=40, **params):
    path = socket_path()
    if not path:
        raise DuxError("Dux Music isn't running")
    try:
        with socket.socket(socket.AF_UNIX) as s:
            s.settimeout(timeout)
            s.connect(path)
            s.sendall((json.dumps({"id": 1, "method": method, "params": params}) + "\n").encode())
            # The first line says what the daemon can do.
            for line in s.makefile("r", encoding="utf-8"):
                answer = json.loads(line)
                if answer.get("id") == 1:
                    if answer.get("error"):
                        raise DuxError(str(answer["error"]))
                    return answer.get("result")
    except (OSError, ValueError) as exc:
        raise DuxError(f"Dux Music didn't answer: {exc}") from None
    raise DuxError("Dux Music closed the connection")


def quietly(method, **params):
    try:
        return call(method, **params)
    except DuxError:
        return None


# -- the YouTube Music source ------------------------------------------------
def library(session, state_file):
    """The id of Dux Music's YouTube Music source: signed in with the session
    nixbook-ytmusic has (again when that one was renewed), without an account
    when there is none. One signed in in Dux Music itself is left alone."""
    found = next((s for s in call("libraries.list") or [] if s.get("kind") == "ytmusic"), None)
    mark = hashlib.sha256(session.encode()).hexdigest() if session else ""
    try:
        with open(state_file, encoding="utf-8") as f:
            ours = json.load(f)
    except (OSError, ValueError):
        ours = {}
    if found and (ours.get("library") != found["id"] or ours.get("session") == mark or not session):
        return found["id"]
    if session:
        ticket = call("libraries.importSession", kind="ytmusic", cookies=session,
                      **({"library": found["id"]} if found else {}))["ticket"]
        made = call("libraries.update", library=found["id"], session=ticket) if found \
            else call("libraries.add", kind="ytmusic", name="YouTube Music", session=ticket)
    else:
        made = call("libraries.add", kind="ytmusic", name="YouTube Music", anonymous=True)
    lib = (made or found)["id"]
    if not ours:
        # The first time: what it would show on Discord, and the songs it adds
        # once a list is over, stay the user's to turn on.
        quietly("settings.set", discordPresence=False, autoContinue="off")
    tmp = f"{state_file}.new"
    with open(os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w", encoding="utf-8") as f:
        json.dump({"library": lib, "session": mark}, f)
    os.replace(tmp, state_file)
    return lib


# -- the player ----------------------------------------------------------------
LOOPS = {"off": "None", "all": "Playlist", "one": "Track"}
REPEATS = {"none": "off", "playlist": "all", "track": "one", "all": "all", "one": "one", "off": "off"}


def track(t):
    """A song of Dux Music's as nixbook-ytmusic says one (a file of this
    computer has no videoId)."""
    if not t:
        return None
    cover = str(t.get("coverId") or "")
    return {"videoId": t["id"] if len(t.get("id") or "") == 11 else "", "title": t.get("title") or "",
            "artist": t.get("artist") or "", "album": t.get("album") or "", "duration": int(t.get("duration") or 0),
            "art": cover if cover.startswith("https://") else ""}


def summary(s=None):
    s = s or call("player.status")
    on = s["state"] in ("playing", "paused") and s.get("track")
    return {"status": s["state"].capitalize() if on else "Stopped", "track": track(s["track"]) if on else None,
            "index": s["index"] if on else -1, "count": s["length"] if on else 0, "playlist": "",
            "position": round(s["position"], 1) if on else 0, "volume": round(s["volume"]),
            "loading": bool(s["loading"]), "shuffle": bool(s["shuffle"]), "loop": LOOPS.get(s["repeat"], "None"),
            "lastfm": bool(((quietly("scrobble.status") or {}).get("lastfm") or {}).get("connected"))}


def play(lib, req):
    tracks = [t["videoId"] for t in req.get("tracks") or []]
    if not tracks:
        raise DuxError("nothing to play")
    playlist = str(req.get("playlist") or "")
    origin = None
    if playlist and not playlist.startswith("_"):
        origin = {"kind": "playlist", "library": lib, "id": playlist, "name": req.get("title") or ""}
        # Liked Music is in the library it keeps.
        if len(tracks) > KNOWN_AFTER and playlist != "LM":
            quietly("catalog.playlist", library=lib, id=playlist)
    call("player.play", tracks=[{"library": lib, "id": v} for v in tracks],
         index=max(0, min(int(req.get("index") or 0), len(tracks) - 1)), shuffle=bool(req.get("shuffle")),
         **({"origin": origin} if origin else {}))
    return summary()


def play_id(lib, req):
    call("player.play", tracks=[{"library": lib, "id": req["videoId"]}])
    if float(req.get("start") or 0) >= 1:
        call("player.seek", position=float(req["start"]))
    return summary()


def control(action, value):
    status = call("player.status")
    if action in ("play", "pause", "toggle"):
        # A queue kept from the last time plays from where it stood.
        call("player.resume" if action == "play" and status["state"] == "stopped" else f"player.{action}")
    elif action in ("next", "previous"):
        call(f"player.{action}")
    elif action == "stop":
        call("player.stop")
    elif action == "seek":
        call("player.seek", position=float(value or 0))
    elif action == "volume":
        call("player.volume", level=float(value or 0))
    elif action == "shuffle":
        call("player.shuffle", on=not status["shuffle"] if value in (None, "toggle") else value in (True, "on", "true", 1))
    elif action == "repeat":
        order = ["off", "all", "one"]
        mode = REPEATS.get(str(value or "cycle").lower()) or order[(order.index(status["repeat"]) + 1) % 3]
        call("player.repeat", mode=mode)
    else:
        raise DuxError(f"unknown action {action!r}")
    return summary()


def ask(req, session, state_file, begin=True, history=False):
    """What ytmusic.py's ask_player answers: {ok, result} or {ok, error}.
    `history`: what plays goes in the account's YouTube history."""
    try:
        if begin:
            start()
        elif not socket_path():
            return {"ok": False, "error": "the player isn't running"}
        cmd = req.get("cmd")
        if cmd == "status":
            return {"ok": True, "result": summary()}
        if cmd == "control":
            return {"ok": True, "result": control(req.get("action"), req.get("value"))}
        lib = library(session(), state_file)
        quietly("settings.set", reportPlays=bool(history))
        if cmd == "play":
            return {"ok": True, "result": play(lib, req)}
        if cmd == "playId":
            return {"ok": True, "result": play_id(lib, req)}
        return {"ok": True, "result": summary()}  # reload, offlineSync: nothing more to do
    except DuxError as exc:
        return {"ok": False, "error": str(exc)}


# -- offline: Dux Music's own copies --------------------------------------------
# Its rules: a playlist kept, Liked Music ("favorites"), the songs played.
def rule_of(pid):
    return {"kind": "favorites"} if pid == "LM" else {"kind": "playlist", "id": pid}


def offline(args, session, state_file):
    start()
    lib = library(session(), state_file)
    what = args[0] if args else "status"
    if what == "keep" and len(args) >= 2:
        call("cache.addRule", library=lib, **rule_of(args[1]))
    elif what == "unkeep" and len(args) == 2:
        call("cache.removeRule", library=lib, **rule_of(args[1]))
    elif what == "set" and len(args) == 3 and args[1] == "limit":
        call("cache.setLimit", mb=max(256, int(args[2])))
    elif what == "set" and len(args) == 3 and args[1] == "auto":
        if args[2] == "on":
            limit = call("cache.status")["limit"]
            call("cache.addRule", kind="played", limit={"bytes": limit})
        else:
            call("cache.removeRule", kind="played")
    elif what == "clear":
        if "--all" in args:
            for r in call("cache.status")["rules"]:
                if r["kind"] in ("playlist", "favorites") and r.get("library") == lib:
                    call("cache.removeRule", library=lib, kind=r["kind"], **({"id": r["id"]} if r.get("id") else {}))
        call("cache.clear")
    elif what not in ("status", "sync", "gc"):
        raise DuxError("usage: nixbook-ytmusic offline status|keep ID [TITLE]|unkeep ID|set limit MB|"
                       "set auto on|off|clear [--all]")
    s = call("cache.status")
    now = track(s.get("downloading"))
    return {"limitMB": s["limit"] // 1000000, "auto": any(r["kind"] == "played" for r in s["rules"]), "used": s["used"],
            "count": s["count"],
            "kept": [{"id": "LM" if r["kind"] == "favorites" else r["id"], "title": r.get("name") or "",
                      "total": r["tracks"], "cached": r["cached"]}
                     for r in s["rules"] if r["kind"] in ("playlist", "favorites") and r.get("library") == lib],
            "downloading": now, "left": s["queued"], "full": bool(s["full"]), "error": ""}


def cached_songs():
    """The YouTube songs kept on this computer, the last played first."""
    start()
    got = quietly("cache.list") or []
    got = got if isinstance(got, list) else got.get("items") or got.get("tracks") or []
    return [t for t in (track(t.get("track") or t) for t in got) if t and t["videoId"]]


def kept_playlists():
    start()
    return ["LM" if r["kind"] == "favorites" else r["id"] for r in (quietly("cache.status") or {}).get("rules") or []
            if r["kind"] in ("playlist", "favorites")]


# -- Last.fm: its own sign-in --------------------------------------------------
def lastfm(what, keys):
    start()
    if what == "start":
        answer = call("scrobble.connect", service="lastfm",
                      **({"apiKey": keys["apiKey"], "apiSecret": keys["secret"]} if keys.get("apiKey") else {}))
        return {"url": answer["authUrl"]}
    if what == "finish":
        call("scrobble.finishAuth")
    elif what == "forget":
        call("scrobble.disconnect", service="lastfm")
    s = call("scrobble.status")
    return {"on": bool(s["lastfm"]["connected"]), "user": s["lastfm"].get("user"), "fromApp": False,
            "appKey": bool(s.get("lastfmBuiltIn", True)), "newKey": "https://www.last.fm/api/account/create"}
