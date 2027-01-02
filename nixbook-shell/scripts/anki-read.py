"""nixbook-anki-read: the user's Anki collection read while the Anki app is
closed (AnkiConnect answers only while it runs), for the Anki widget, the
lock screen's card and desktop-mcp's `anki` tool.

  nixbook-anki-read ACTION [JSON]   one JSON line: {"ok": true, "result": …}
                                    or {"ok": false, "error": "…"}

Actions (the same answers as the `anki` tool's): status, decks, counts
{deck}, find {query, limit}, progress {deck, days}, weak {deck, limit},
recent {deck} (cardsInfo-like: the lock screen's and DAI's cards), history
{days} (reviews per day), options {deck} (its options preset, the decks
sharing it, its own limits, FSRS: as the add-on's nixbookDeckOptions),
widget {deck, days, recent} (the Anki widget's whole refresh from one
opening of the collection: counts' answer, history, recent's when asked,
the collection's path and validUntil).

Never the user's file: a snapshot of it (SQLite's backup, read-only, so a
consistent copy even mid-write) in $XDG_RUNTIME_DIR/nixbook-anki/, made
again only when the collection changed, opened with Anki's own library
(its scheduler counts today's cards as Anki does). The collection: the
most recently changed $NIXBOOK_ANKI_BASE (~/.local/share/Anki2)/*/
collection.anki2. While Anki holds it, the backup can fail: AnkiConnect
answers then anyway.
"""

import datetime
import html as htmllib
import json
import os
import re
import sqlite3
import sys
import time

MAX_CARDS = 200


def base_dir():
    return os.environ.get("NIXBOOK_ANKI_BASE") or os.path.join(
        os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share"), "Anki2")


def collection_path():
    base = base_dir()
    found = []
    try:
        for name in os.listdir(base):
            path = os.path.join(base, name, "collection.anki2")
            if os.path.isfile(path):
                found.append((os.path.getmtime(path), path))
    except OSError:
        pass
    if not found:
        raise Exception("no Anki collection yet (open Anki once)")
    return max(found)[1]


def snapshot(src=None):
    """A consistent copy of the collection, made again when it changed."""
    src = src or collection_path()
    run = os.environ.get("XDG_RUNTIME_DIR") or "/tmp"
    d = os.path.join(run, "nixbook-anki")
    os.makedirs(d, mode=0o700, exist_ok=True)
    stamp_path = os.path.join(d, "snapshot.stamp")
    dest = os.path.join(d, "snapshot", "collection.anki2")
    stamp = []
    for p in (src, src + "-wal"):
        try:
            st = os.stat(p)
            stamp.append([p, st.st_mtime_ns, st.st_size])
        except OSError:
            stamp.append([p, 0, 0])
    try:
        with open(stamp_path) as f:
            if json.load(f) == stamp and os.path.isfile(dest):
                return dest
    except (OSError, ValueError):
        pass
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    tmp = dest + ".new"
    for p in (tmp, dest, dest + "-wal", dest + "-shm"):
        if os.path.exists(p) and p != dest:
            os.remove(p)
    source = sqlite3.connect(f"file:{src}?mode=ro", uri=True, timeout=2)
    target = sqlite3.connect(tmp)
    try:
        source.backup(target)
    except sqlite3.OperationalError as e:
        raise Exception(f"Anki's collection is busy ({e}): open Anki, the shell reads it live then") from None
    finally:
        target.close()
        source.close()
    for p in (dest + "-wal", dest + "-shm"):
        if os.path.exists(p):
            os.remove(p)
    os.replace(tmp, dest)
    with open(stamp_path, "w") as f:
        json.dump(stamp, f)
    return dest


def plain(value, cut=160):
    t = re.sub(r"\[sound:[^\]]*\]", " (sound) ", str(value or ""))
    t = re.sub(r"<br\s*/?>|</div>|</p>|</li>", " ", t, flags=re.I)
    t = re.sub(r"<(style|script)[^>]*>.*?</\1>", " ", t, flags=re.I | re.S)
    t = htmllib.unescape(re.sub(r"<[^>]*>", "", t))
    t = re.sub(r"\s+", " ", t).strip()
    return t if len(t) <= cut else t[:cut - 1] + "…"


def deck_query(deck):
    if not deck:
        return "deck:*"
    return '"deck:' + deck.replace("\\", "\\\\").replace('"', '\\"') + '"'


class Reader:
    def __init__(self):
        from anki.collection import Collection
        self.source = collection_path()
        self.col = Collection(snapshot(self.source))

    def close(self):
        self.col.close(downgrade=False)

    def count(self, query):
        return len(self.col.find_cards(query))

    def stats(self, nodes):
        return [{"deck": self.col.decks.name(n.deck_id), "new": n.new_count, "learning": n.learn_count,
                 "due": n.review_count} for n in nodes]

    def cards(self, ids):
        out = []
        for cid in list(ids)[:MAX_CARDS]:
            c = self.col.get_card(cid)
            note = c.note()
            values = [plain(v) for v in note.values()]
            out.append({
                "card": cid, "note": note.id, "deck": self.col.decks.name(c.did),
                "front": values[0] if values else "", "back": " · ".join(v for v in values[1:3] if v),
                "interval": c.ivl, "ease": (c.factor or 0) / 10 or None, "lapses": c.lapses, "reviews": c.reps,
                "state": {0: "new", 1: "learning", 2: "review", 3: "relearning"}.get(c.type, "?"),
                "suspended": c.queue == -1,
            })
        return out

    def today(self):
        """Anki's day, which starts at the rollover hour (4 a.m.): still
        yesterday's date for what is studied after midnight."""
        return datetime.date.fromtimestamp(self.col.sched.day_cutoff - 86400)

    # Reviews per day as AnkiConnect counts them: revlog entries by local
    # date, days starting at the rollover hour.
    def by_day(self):
        cutoff = self.col.sched.day_cutoff
        offset = int(datetime.datetime.fromtimestamp(cutoff).strftime("%H")) * 3600
        rows = self.col.db.all(
            'select date(id/1000 - ?, "unixepoch", "localtime") as day, count() from revlog group by day', offset)
        return {d: n for d, n in rows}

    def reviewed_today(self):
        cutoff = self.col.sched.day_cutoff
        return self.col.db.scalar("select count() from revlog where id > ?", (cutoff - 86400) * 1000) or 0

    # -- actions
    def a_status(self, args):
        tree = self.col.sched.deck_due_tree()
        return {"open": False, "snapshot": True, "ankiWeb": None, "reviewedToday": self.reviewed_today(),
                "decks": self.stats(tree.children)}

    def a_decks(self, args):
        out = []

        def walk(node):
            for child in node.children:
                out.append(child)
                walk(child)

        walk(self.col.sched.deck_due_tree())
        rows = self.stats(out)
        for r, n in zip(rows, out):
            r["cards"] = self.count(deck_query(r["deck"]))
        return sorted(rows, key=lambda r: r["deck"])

    def a_counts(self, args):
        deck = args.get("deck") or ""
        out = {"new": 0, "learn": 0, "review": 0, "found": False}
        if deck:
            did = self.col.decks.id_for_name(deck)
            nodes = [self.col.sched.deck_due_tree(did)] if did else []
        else:
            nodes = list(self.col.sched.deck_due_tree().children)
        for n in nodes:
            if n:
                out["new"] += n.new_count
                out["learn"] += n.learn_count
                out["review"] += n.review_count
                out["found"] = True
        names = [d.name for d in self.col.decks.all_names_and_ids()]
        return {"counts": out, "decks": names, "reviewedToday": self.reviewed_today()}

    def a_find(self, args):
        ids = list(self.col.find_cards(str(args.get("query") or "")))
        limit = max(1, min(100, int(args.get("limit") or 20)))
        return {"total": len(ids), "cards": self.cards(ids[:limit])}

    def a_history(self, args):
        days = max(1, min(400, int(args.get("days") or 84)))
        by_day = self.by_day()
        today = self.today()
        return [[(today - datetime.timedelta(days=i)).isoformat(),
                 by_day.get((today - datetime.timedelta(days=i)).isoformat(), 0)] for i in range(days)]

    def a_progress(self, args):
        deck = args.get("deck") or ""
        days = max(1, min(90, int(args.get("days") or 14)))
        q = deck_query(deck)
        by_day = self.by_day()
        today = self.today()
        streak = 0
        for i in range(3650):
            day = (today - datetime.timedelta(days=i)).isoformat()
            if by_day.get(day):
                streak += 1
            elif i > 0:
                break
        rated = self.count(f"{q} rated:{days}")
        again = self.count(f"{q} rated:{days}:1")
        return {
            "deck": deck or "(every deck)", "reviewedToday": self.reviewed_today(), "streakDays": streak,
            "perDay": self.a_history({"days": days}), "cardsReviewed": rated, "failedOnce": again,
            "passRate": round(1 - again / rated, 3) if rated else None,
            "cards": {"new": self.count(f"{q} is:new -is:suspended"), "learning": self.count(f"{q} is:learn -is:suspended"),
                      "young": self.count(f"{q} -is:new prop:ivl<21 -is:suspended"),
                      "mature": self.count(f"{q} prop:ivl>=21 -is:suspended"),
                      "suspended": self.count(f"{q} is:suspended"),
                      "dueToday": self.count(f"{q} is:due -is:suspended")},
            "days": days,
        }

    def a_weak(self, args):
        q = deck_query(args.get("deck") or "")
        limit = max(1, min(50, int(args.get("limit") or 10)))
        ids = list(self.col.find_cards(f"{q} prop:lapses>=2 -is:suspended"))
        cards = sorted(self.cards(ids[:MAX_CARDS]), key=lambda c: (-(c["lapses"] or 0), c["ease"] or 999))
        return {"total": len(ids), "cards": cards[:limit]}

    # A deck's options, as the add-on's nixbookDeckOptions gives them.
    def a_options(self, args):
        deck = str(args.get("deck") or "")
        did = self.col.decks.id_for_name(deck)
        if not did:
            raise ValueError(f"no deck {deck!r}")
        d = self.col.decks.get(did)
        if d.get("dyn"):
            raise ValueError(f"{deck!r} is a filtered deck: it has no options preset")
        conf = self.col.decks.config_dict_for_deck_id(did)
        shared = sorted(self.col.decks.name(i) for i in self.col.decks.decks_using_config(conf) if i != did)
        return {"deck": self.col.decks.name(did), "preset": conf, "sharedWith": shared,
                "deckLimits": {k: d.get(k) for k in ("desiredRetention", "newLimit", "reviewLimit")},
                "fsrs": bool(self.col.get_config("fsrs", False))}

    # When what the widget shows may change while the collection doesn't:
    # the next learning card coming due (Anki counts it once it is within
    # the learn-ahead limit), the next day of Anki's (its cutoff) and the
    # next calendar day (the history's dates), in epoch seconds. Until then
    # the shell needn't read the collection again if its file is unchanged.
    def valid_until(self):
        now = time.time()
        tomorrow = datetime.date.today() + datetime.timedelta(days=1)
        ends = [self.col.sched.day_cutoff, datetime.datetime.combine(tomorrow, datetime.time()).timestamp()]
        try:
            ahead = int(self.col.get_preferences().scheduling.learn_ahead_secs)
        except Exception:  # noqa: BLE001 - an older library: Anki's default
            ahead = 1200
        # Queues 1 (learning) and 4 (preview): due in epoch seconds.
        nxt = self.col.db.scalar("select min(due) from cards where queue in (1, 4) and due > ?", int(now) + ahead)
        if nxt:
            ends.append(nxt - ahead)
        return int(min(ends))

    # The Anki widget's refresh (services/Anki.qml, Anki closed): what
    # counts, history and (with `recent`, a deck name) recent answer, from
    # one opening of the collection instead of a process each.
    def a_widget(self, args):
        out = self.a_counts(args)
        out["history"] = self.a_history({"days": args.get("days") or 84})
        if args.get("recent") is not None:
            out["recent"] = self.a_recent({"deck": args.get("recent")})
        out["collection"] = self.source
        out["validUntil"] = self.valid_until()
        return out

    # What the lock screen and DAI's practice show: cardsInfo's shape.
    def a_recent(self, args):
        q = deck_query(args.get("deck") or "")
        ids = list(self.col.find_cards(f"{q} rated:14 -is:suspended"))
        if len(ids) < 5:
            ids += [i for i in self.col.find_cards(f"{q} -is:new -is:suspended") if i not in ids]
        out = []
        for cid in ids[-120:]:
            c = self.col.get_card(cid)
            note = c.note()
            out.append({"cardId": cid, "interval": c.ivl,
                        "fields": {n: {"value": v, "order": i} for i, (n, v) in enumerate(zip(note.keys(), note.values()))}})
        return out


def main():
    if len(sys.argv) < 2:
        print(__doc__.strip())
        sys.exit(2)
    action = sys.argv[1]
    try:
        args = json.loads(sys.argv[2]) if len(sys.argv) > 2 else {}
        if not isinstance(args, dict):
            raise ValueError("the arguments: a JSON object")
        reader = Reader()
        try:
            fn = getattr(reader, "a_" + action, None)
            if fn is None:
                raise Exception(f"unknown action {action!r}")
            result = fn(args)
        finally:
            reader.close()
        print(json.dumps({"ok": True, "result": result}, ensure_ascii=False))
    except Exception as e:  # noqa: BLE001 - one line for the caller
        print(json.dumps({"ok": False, "error": str(e)[:300] or type(e).__name__}))
        sys.exit(1)


if __name__ == "__main__":
    main()
