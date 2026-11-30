"""nixbook-anki: the shell's own Anki client (services/Anki.qml), with no Anki
app: Anki's library (its Rust core and scheduler, no window) on a collection
of the shell's own, synced with the user's AnkiWeb account like Anki's phone
apps and desktop app.

  nixbook-anki serve   one JSON request per line on stdin
                       ({"id": n, "cmd": ..., ...}), one reply per line on
                       stdout ({"id": n, "ok": true, "result": ...} or
                       {"id": n, "ok": false, "error": "..."})

Commands: status, decks, next, answer, undo, recent, addNotes,
importPackage (a shared deck's .apkg: its notes, sounds and pictures, cards
new), login (the password on its own next line of stdin, never in a
request), logout, sync, fullSync. The collection is $NIXBOOK_ANKI_DIR/collection.anki2 (default
$XDG_DATA_HOME/nixbook-shell/anki), opened when needed and closed after two
idle minutes; after ten the client leaves. AnkiWeb: the sync key (never the password) is kept in the
keyring (secret-tool, service nixbook-anki); the account name and endpoint
in $XDG_STATE_HOME/nixbook-shell/anki-account.json.
"""

import json
import os
import re
import select
import subprocess
import sys
import threading
import time

IDLE_CLOSE = 120
# Ten minutes without a request: the client leaves (the shell starts it
# again when needed).
IDLE_EXIT = 600


def data_dir():
    d = os.environ.get("NIXBOOK_ANKI_DIR") or os.path.join(
        os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share"), "nixbook-shell", "anki")
    os.makedirs(d, mode=0o700, exist_ok=True)
    return d


def account_path():
    d = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "nixbook-shell")
    os.makedirs(d, exist_ok=True)
    return os.path.join(d, "anki-account.json")


def secret_tool(*args, stdin=None):
    tool = os.environ.get("NIXBOOK_ANKI_SECRET_TOOL", "secret-tool")
    try:
        r = subprocess.run([tool, *args], input=stdin, capture_output=True, text=True, timeout=20)
    except (OSError, subprocess.TimeoutExpired):
        return None
    return r.stdout.strip() if r.returncode == 0 else None


class Account:
    def load(self):
        try:
            with open(account_path(), encoding="utf-8") as f:
                a = json.load(f)
        except (OSError, ValueError):
            return None
        return a if isinstance(a, dict) and a.get("user") else None

    def save(self, user, endpoint):
        path = account_path()
        tmp = path + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump({"user": user, "endpoint": endpoint or ""}, f)
        os.replace(tmp, path)

    def clear(self):
        try:
            os.remove(account_path())
        except OSError:
            pass
        secret_tool("clear", "service", "nixbook-anki", "kind", "hkey")

    def auth(self):
        from anki.sync import SyncAuth
        a = self.load()
        if not a:
            return None
        hkey = secret_tool("lookup", "service", "nixbook-anki", "kind", "hkey")
        if not hkey:
            return None
        return SyncAuth(hkey=hkey, endpoint=a.get("endpoint") or None)


# ---------------------------------------------------------------- cards

STYLE = re.compile(r"<(style|script)[^>]*>[\s\S]*?</\1>", re.I)
PLAY = re.compile(r"\[anki:play:[qa]:(\d+)\]")


def html_for_shell(html, tags):
    """Anki's rendered card for Qt's rich text: no stylesheet or script; a
    [anki:play:q:0] sound marker becomes a ♪ link (nixbook-play:N)."""
    html = STYLE.sub("", html)
    names = [getattr(t, "filename", "") for t in tags]

    def play(m):
        i = int(m.group(1))
        name = names[i] if i < len(names) else ""
        return f'<a href="nixbook-play:{i}">♪ {name}</a>' if name else ""

    return PLAY.sub(play, html).strip()


def plain(html):
    t = STYLE.sub(" ", html or "")
    t = re.sub(r"\[sound:[^\]]*\]|\[anki:play:[^\]]*\]", " ", t)
    t = re.sub(r"<br\s*/?>|</div>|</p>|</li>", " ", t, flags=re.I)
    t = re.sub(r"<[^>]*>", "", t)
    for a, b in (("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", '"'), ("&#39;", "'"), ("&amp;", "&")):
        t = t.replace(a, b)
    return re.sub(r"\s+", " ", t).strip()


class Client:
    def __init__(self):
        self.col = None
        self.last = time.time()
        self.current = None  # (card, states) shown in the reviewer
        self.account = Account()
        self.media = {"active": False, "error": ""}
        self.lock = threading.RLock()

    # -- collection
    def open(self):
        if self.col is None:
            from anki.collection import Collection
            self.col = Collection(os.path.join(data_dir(), "collection.anki2"))
        self.last = time.time()
        return self.col

    def close(self):
        if self.col is not None:
            try:
                self.col.close()
            finally:
                self.col = None
                self.current = None

    def media_dir(self):
        return os.path.join(data_dir(), "collection.media")

    # -- reading
    def deck_counts(self, deck):
        col = self.open()
        tree = col.sched.deck_due_tree()
        out = {"new": 0, "learn": 0, "review": 0, "found": False}

        def add(node):
            out["new"] += node.new_count
            out["learn"] += node.learn_count
            out["review"] += node.review_count
            out["found"] = True

        if not deck:
            for child in tree.children:
                add(child)
        else:
            did = col.decks.id_for_name(deck)
            node = col.sched.deck_due_tree(did) if did else None
            if node:
                add(node)
        return out

    def cmd_status(self, req):
        col = self.open()
        names = [d.name for d in col.decks.all_names_and_ids()]
        japanese = req.get("japaneseDeck") or "Japanese"
        a = self.account.load()
        return {
            "counts": self.deck_counts(req.get("deck") or ""),
            "kanaDeck": f"{japanese}::Kana::1 Hiragana" in names,
            "cards": col.card_count(),
            # The top-level decks (the offered decks already added).
            "topDecks": [n for n in names if "::" not in n],
            "user": a["user"] if a and self.account.auth() else None,
            "media": dict(self.media),
            "mediaDir": self.media_dir(),
        }

    def cmd_decks(self, req):
        col = self.open()
        out = []

        def walk(node, depth):
            for child in node.children:
                out.append({"name": col.decks.name(child.deck_id), "depth": depth,
                            "new": child.new_count, "learn": child.learn_count, "review": child.review_count})
                walk(child, depth + 1)

        walk(col.sched.deck_due_tree(), 0)
        return out

    def cmd_recent(self, req):
        col = self.open()
        deck = req.get("deck") or ""
        q = '"deck:' + deck.replace("\\", "\\\\").replace('"', '\\"') + '"' if deck else "deck:*"
        ids = list(col.find_cards(f"{q} rated:14 -is:suspended"))
        if len(ids) < 5:
            ids += [i for i in col.find_cards(f"{q} -is:new -is:suspended") if i not in ids]
        out = []
        for cid in ids[-120:]:
            card = col.get_card(cid)
            note = card.note()
            out.append({"cardId": cid, "interval": card.ivl,
                        "fields": {n: {"value": v, "order": i} for i, (n, v) in enumerate(zip(note.keys(), note.values()))}})
        return out

    # -- reviewing
    def cmd_next(self, req):
        col = self.open()
        # (After the collection: anki.cards alone is a circular import.)
        from anki.cards import Card
        deck = req.get("deck") or ""
        if deck:
            did = col.decks.id_for_name(deck)
            if not did:
                return {"card": None, "counts": {"new": 0, "learn": 0, "review": 0}, "error": "no such deck"}
            if col.decks.current()["id"] != did:
                col.decks.select(did)
        queued = col.sched.get_queued_cards(fetch_limit=1)
        counts = {"new": queued.new_count, "learn": queued.learning_count, "review": queued.review_count}
        if not queued.cards:
            self.current = None
            return {"card": None, "counts": counts, "deck": col.decks.current()["name"]}
        top = queued.cards[0]
        card = Card(col)
        card._load_from_backend_card(top.card)
        card.start_timer()
        states = top.states
        self.current = (card, states)
        # Without the bidi isolates Anki puts around numbers (⁨1⁩m).
        labels = [re.sub("[\u2066-\u2069]", "", s) for s in col.sched.describe_next_states(states)]
        kind = {0: "new", 1: "learn", 2: "review", 3: "learn"}.get(top.queue, "review")
        return {
            "card": {
                "id": card.id,
                "question": html_for_shell(card.question(), card.question_av_tags()),
                "answer": html_for_shell(card.answer(), card.answer_av_tags()),
                "questionSounds": [getattr(t, "filename", "") for t in card.question_av_tags()],
                "answerSounds": [getattr(t, "filename", "") for t in card.answer_av_tags()],
                "intervals": labels,
                "kind": kind,
                # A question of a few characters (a kana, a word): drawn big.
                "short": len(plain(card.question())) <= 8,
            },
            "counts": counts,
            "deck": col.decks.current()["name"],
            "mediaDir": self.media_dir(),
        }

    def cmd_answer(self, req):
        self.open()
        from anki.scheduler.v3 import CardAnswer
        if not self.current or self.current[0].id != req.get("cardId"):
            raise Exception("that card isn't the one shown")
        card, states = self.current
        rating = {1: CardAnswer.AGAIN, 2: CardAnswer.HARD, 3: CardAnswer.GOOD, 4: CardAnswer.EASY}[int(req["ease"])]
        col = self.open()
        col.sched.answer_card(col.sched.build_answer(card=card, states=states, rating=rating))
        self.current = None
        return self.cmd_next(req)

    def cmd_undo(self, req):
        col = self.open()
        col.undo()
        return self.cmd_next(req)

    # -- adding
    def ensure_model(self, spec):
        col = self.open()
        mm = col.models
        m = mm.by_name(spec["modelName"])
        if m:
            return m
        m = mm.new(spec["modelName"])
        for name in spec["inOrderFields"]:
            mm.add_field(m, mm.new_field(name))
        for t in spec["cardTemplates"]:
            tmpl = mm.new_template(t["Name"])
            tmpl["qfmt"] = t["Front"]
            tmpl["afmt"] = t["Back"]
            mm.add_template(m, tmpl)
        m["css"] = spec.get("css", "")
        mm.add(m)
        return mm.by_name(spec["modelName"])

    def cmd_addNotes(self, req):
        col = self.open()
        models = {s["modelName"]: s for s in req.get("models", [])}
        added = skipped = 0
        for n in req.get("notes", []):
            m = self.ensure_model(models[n["modelName"]]) if n["modelName"] in models else col.models.by_name(n["modelName"])
            if not m:
                skipped += 1
                continue
            did = col.decks.id(n["deckName"], create=True)
            first = m["flds"][0]["name"]
            value = n["fields"].get(first, "")
            esc = lambda s: s.replace("\\", "\\\\").replace('"', '\\"').replace("*", "\\*").replace("_", "\\_")
            if value and col.find_notes(f'"deck:{esc(n["deckName"])}" "{esc(first)}:{esc(value)}"'):
                skipped += 1
                continue
            note = col.new_note(m)
            for k, v in n["fields"].items():
                if k in note:
                    note[k] = v
            note.tags = list(n.get("tags", []))
            col.add_note(note, did)
            added += 1
        return {"added": added, "skipped": skipped}

    # A deck someone shared (an .apkg from ankiweb.net/shared, GitHub…): its
    # notes, note types and media into this collection, its cards new (the
    # author's progress left out), its deck options kept. Never a .colpkg:
    # that is a whole collection and would replace this one.
    def cmd_importPackage(self, req):
        path = os.path.realpath(os.path.expanduser(str(req.get("path") or "")))
        if path.lower().endswith(".colpkg"):
            raise Exception("that is a whole collection (.colpkg), not a deck: it would replace yours")
        if not path.lower().endswith(".apkg"):
            raise Exception("an Anki deck package (.apkg) is needed")
        if not os.path.isfile(path):
            raise Exception("no such file")
        col = self.open()
        from anki.collection import ImportAnkiPackageOptions, ImportAnkiPackageRequest
        before = {d.name for d in col.decks.all_names_and_ids()}
        cards = col.card_count()
        out = col.import_anki_package(ImportAnkiPackageRequest(
            package_path=path,
            options=ImportAnkiPackageOptions(merge_notetypes=True, with_scheduling=False, with_deck_configs=True)))
        log = out.log
        decks = sorted({d.name for d in col.decks.all_names_and_ids()} - before)
        return {
            "added": len(log.new),
            "updated": len(log.updated),
            "duplicates": len(log.duplicate),
            "cards": col.card_count() - cards,
            # The new top-level decks first (what to study).
            "decks": sorted(decks, key=lambda n: (n.count("::"), n)),
        }

    # -- AnkiWeb
    def cmd_login(self, req, password):
        col = self.open()
        user = (req.get("user") or "").strip()
        if not user or not password:
            raise Exception("email and password needed")
        # AnkiWeb, or a self-hosted sync server (anki.server).
        endpoint = (req.get("endpoint") or "").strip() or None
        auth = col.sync_login(user, password, endpoint=endpoint)
        if secret_tool("store", "--label", "AnkiWeb (nixbook-shell)", "service", "nixbook-anki", "kind", "hkey",
                       stdin=auth.hkey) is None:
            raise Exception("couldn't keep the sync key in the keyring")
        self.account.save(user, getattr(auth, "endpoint", "") or endpoint or "")
        return {"user": user}

    def cmd_logout(self, req):
        self.account.clear()
        return {"user": None}

    def watch_media(self):
        def run():
            self.media = {"active": True, "error": ""}
            try:
                while True:
                    time.sleep(0.5)
                    with self.lock:
                        if self.col is None:
                            break
                        st = self.col.media_sync_status()
                    if not st.active:
                        break
            except Exception as e:
                self.media["error"] = str(e)[:200]
            self.media["active"] = False

        threading.Thread(target=run, daemon=True).start()

    def cmd_sync(self, req):
        auth = self.account.auth()
        if not auth:
            raise Exception("not signed in to AnkiWeb")
        col = self.open()
        try:
            out = col.sync_collection(auth, True)
        except Exception as e:
            if "auth" in type(e).__name__.lower() or "AUTH" in str(getattr(e, "kind", "")):
                self.account.clear()
            raise
        finally:
            col._load_scheduler()
        a = self.account.load()
        if out.new_endpoint and a:
            self.account.save(a["user"], out.new_endpoint)
        if out.required == out.NO_CHANGES or out.required == out.NORMAL_SYNC:
            self.watch_media()
            return {"done": True, "message": out.server_message}
        # A full sync: a new collection here downloads, an empty AnkiWeb
        # uploads; both changed, the user picks (fullSync).
        if out.required == out.FULL_DOWNLOAD or (out.required == out.FULL_SYNC and col.card_count() == 0):
            return self.full(auth, out.server_media_usn, upload=False)
        if out.required == out.FULL_UPLOAD:
            return self.full(auth, out.server_media_usn, upload=True)
        return {"done": False, "conflict": True, "serverMediaUsn": out.server_media_usn}

    def full(self, auth, server_usn, upload):
        col = self.open()
        col.close_for_full_sync()
        try:
            col.full_upload_or_download(auth=auth, server_usn=server_usn, upload=upload)
        finally:
            col.reopen(after_full_sync=True)
        self.watch_media()
        return {"done": True, "full": "upload" if upload else "download"}

    def cmd_fullSync(self, req):
        auth = self.account.auth()
        if not auth:
            raise Exception("not signed in to AnkiWeb")
        return self.full(auth, req.get("serverMediaUsn"), upload=bool(req.get("upload")))


def serve():
    client = Client()
    out = sys.stdout
    stdin = sys.stdin
    while True:
        ready, _, _ = select.select([stdin], [], [], 5)
        if not ready:
            with client.lock:
                idle = time.time() - client.last
                if client.col is not None and idle > IDLE_CLOSE and not client.media["active"]:
                    client.close()
                if client.col is None and idle > IDLE_EXIT:
                    break
            continue
        client.last = time.time()
        line = stdin.readline()
        if not line:
            break
        line = line.strip()
        if not line:
            continue
        try:
            req = json.loads(line)
        except ValueError:
            continue
        rid = req.get("id")
        try:
            cmd = req.get("cmd", "")
            with client.lock:
                if cmd == "login":
                    password = stdin.readline().rstrip("\n")
                    result = client.cmd_login(req, password)
                else:
                    fn = getattr(client, "cmd_" + cmd, None)
                    if fn is None:
                        raise Exception(f"unknown command {cmd!r}")
                    result = fn(req)
            reply = {"id": rid, "ok": True, "result": result}
        except Exception as e:
            reply = {"id": rid, "ok": False, "error": str(e)[:300] or type(e).__name__}
        out.write(json.dumps(reply, ensure_ascii=False) + "\n")
        out.flush()
    with client.lock:
        client.close()


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "serve":
        serve()
    else:
        print(__doc__.strip())
        sys.exit(2)
