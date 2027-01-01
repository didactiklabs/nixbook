#!/usr/bin/env python3
"""A stand-in for Dux Music's daemon (`dmusic daemon`) for tests/ytmusic.sh:
its socket, and the answers scripts/dux_music.py reads, the shapes the real
one gives (tests/dux-music.sh runs that one). No sound. What it is asked goes
to $FAKE_DMUSIC_LOG, a line `method params` each."""
import json
import os
import socket
import threading

libraries, rules, songs = [], [], []
settings = {"limit": 10_000_000_000}
state = {"state": "stopped", "track": None, "index": 0, "length": 0, "position": 0.0, "volume": 100, "loading": False,
         "shuffle": False, "repeat": "off"}
queue = []
lastfm = {"connected": False, "user": ""}


def song(vid):
    return {"id": vid, "library": "lib1", "title": "Song " + vid, "artist": "Artist", "album": "", "duration": 100,
            "coverId": "https://img.example/" + vid}


def at(i):
    state.update(index=i, track=song(queue[i]), state="playing", position=0.0)


def answer(method, p):
    if method == "libraries.list":
        return libraries
    if method == "libraries.importSession":
        return {"ticket": "ticket1"}
    if method == "libraries.add":
        libraries.append({"id": "lib1", "kind": p["kind"], "name": p["name"]})
        return libraries[-1]
    if method == "libraries.update":
        return libraries[0]
    if method == "player.play":
        queue[:] = [t["id"] for t in p["tracks"]]
        state.update(length=len(queue), shuffle=bool(p.get("shuffle")))
        at(p.get("index", 0))
    elif method in ("player.next", "player.previous"):
        at(max(0, min(len(queue) - 1, state["index"] + (1 if method == "player.next" else -1))))
    elif method == "player.pause":
        if state["state"] == "playing":
            state["state"] = "paused"
    elif method in ("player.resume", "player.toggle"):
        state["state"] = "paused" if state["state"] == "playing" else "playing"
    elif method == "player.stop":
        state.update(state="stopped")
    elif method == "player.seek":
        state["position"] = p["position"]
    elif method == "player.volume":
        state["volume"] = p["level"]
    elif method == "player.shuffle":
        state["shuffle"] = p["on"]
    elif method == "player.repeat":
        state["repeat"] = p["mode"]
    elif method == "player.status":
        return state
    elif method == "cache.addRule":
        rules.append({"kind": p["kind"], "library": p.get("library"), "id": p.get("id", ""), "name": "Keep me",
                      "tracks": 4, "cached": 3})
        if p["kind"] == "playlist":
            songs[:] = ["keep1111111", "keep2222222", "keep3333333"]
    elif method == "cache.removeRule":
        rules[:] = [r for r in rules if (r["kind"], r["id"]) != (p["kind"], p.get("id", ""))]
    elif method == "cache.setLimit":
        settings["limit"] = p["mb"] * 1_000_000
    elif method == "cache.clear":
        songs.clear()
    elif method == "cache.list":
        return [song(v) for v in songs]
    elif method == "cache.status":
        return {"limit": settings["limit"], "used": 1000 * len(songs), "count": len(songs), "rules": rules,
                "downloading": None, "queued": 0, "full": False}
    elif method == "scrobble.connect":
        return {"authUrl": "https://www.last.fm/api/auth/?token=t"}
    elif method == "scrobble.finishAuth":
        lastfm.update(connected=True, user="someone")
    elif method == "scrobble.disconnect":
        lastfm.update(connected=False, user="")
    elif method == "scrobble.status":
        return {"lastfm": lastfm}
    elif method not in ("settings.set", "catalog.playlist"):
        raise ValueError("unknown method " + method)
    return {}


lock = threading.Lock()


def client(conn):
    with conn, conn.makefile("rw", encoding="utf-8") as f:
        f.write('{"capabilities": []}\n')
        f.flush()
        for line in f:
            req = json.loads(line)
            with lock:
                with open(os.environ["FAKE_DMUSIC_LOG"], "a", encoding="utf-8") as log:
                    log.write(req["method"] + " " + json.dumps(req.get("params") or {}, sort_keys=True) + "\n")
                try:
                    got = {"id": req["id"], "result": answer(req["method"], req.get("params") or {})}
                except (ValueError, KeyError, IndexError) as exc:
                    got = {"id": req["id"], "error": repr(exc)}
            f.write(json.dumps(got) + "\n")
            f.flush()


server = socket.socket(socket.AF_UNIX)
server.bind(os.path.join(os.environ["XDG_RUNTIME_DIR"], f"dmusic-{os.getpid()}.sock"))
server.listen(8)
while True:
    threading.Thread(target=client, args=(server.accept()[0],), daemon=True).start()
