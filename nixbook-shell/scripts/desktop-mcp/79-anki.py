# -- Anki (the Anki app, through its AnkiConnect add-on) -------------------------
# What agents learn from and do in the user's flashcards: the decks, today's
# counts, how the studying goes (reviews per day, streak, pass rate, mature
# cards), the cards that keep failing, and adding or fixing cards. Anki only
# answers while it is open (127.0.0.1:8765, local programs only); the
# schedule stays Anki's. Deleting asks the user first.

ANKI_URL = os.environ.get("NIXBOOK_ANKI_URL", "http://127.0.0.1:8765")
ANKI_ACTIONS = ("status", "decks", "find", "progress", "weak", "options", "add", "update", "tag", "suspend",
                "unsuspend", "move", "delete", "set_options", "sync", "study")
ANKI_MAX_NOTES = 50
# The reads that work with Anki closed (nixbook-anki-read: its last saved
# collection, on a snapshot).
ANKI_READS = ("status", "decks", "find", "progress", "weak", "options")
ANKI_MAX_CARDS = 200


class AnkiClosed(ToolError):
    """AnkiConnect didn't answer: Anki is closed, starting or busy."""


def anki_read(action, args):
    """A read on the last saved collection (nixbook-anki-read), for when Anki
    is closed; None when that isn't possible either."""
    exe = os.environ.get("NIXBOOK_ANKI_READ") or shutil.which("nixbook-anki-read")
    if not exe:
        return None
    try:
        p = subprocess.run([exe, action, json.dumps(args)], capture_output=True, text=True, timeout=60)
        reply = json.loads(p.stdout or "{}")
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return None
    if not reply.get("ok"):
        raise ToolError(f"Anki is closed, and its collection couldn't be read: {reply.get('error')}")
    return reply.get("result")


def anki_call(action, params=None, timeout=15):
    """One AnkiConnect action → its result; a ToolError when Anki is closed
    or refuses."""
    import urllib.request
    body = json.dumps({"action": action, "version": 6, "params": params or {}}).encode()
    req = urllib.request.Request(ANKI_URL, data=body, headers={"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=timeout) as r:
            reply = json.loads(r.read() or b"{}")
    except (OSError, ValueError):
        raise AnkiClosed("Anki isn't open, or is busy (its AnkiConnect add-on answers only while Anki runs): "
                        "ask the user to open it, or start it with launch_app {query: anki}") from None
    if not isinstance(reply, dict):
        raise ToolError("Anki: an answer it couldn't read")
    if reply.get("error"):
        raise ToolError(f"Anki: {reply['error']}")
    return reply.get("result")


def anki_plain(html, cut=160):
    """A field as text: no HTML, [sound:…] as (sound), entities read."""
    import html as htmllib
    t = re.sub(r"\[sound:[^\]]*\]", " (sound) ", str(html or ""))
    t = re.sub(r"<br\s*/?>|</div>|</p>|</li>", " ", t, flags=re.I)
    t = re.sub(r"<(style|script)[^>]*>.*?</\1>", " ", t, flags=re.I | re.S)
    t = htmllib.unescape(re.sub(r"<[^>]*>", "", t))
    t = re.sub(r"\s+", " ", t).strip()
    return t if len(t) <= cut else t[:cut - 1] + "…"


def anki_deck_query(deck):
    if not deck:
        return "deck:*"
    return '"deck:' + deck.replace("\\", "\\\\").replace('"', '\\"') + '"'


def anki_cards(ids):
    """cardsInfo, compact: what a card says and how it's going."""
    out = []
    for c in anki_call("cardsInfo", {"cards": list(ids)[:ANKI_MAX_CARDS]}) or []:
        fields = sorted((c.get("fields") or {}).items(), key=lambda kv: kv[1].get("order", 0))
        values = [anki_plain(v.get("value")) for _, v in fields]
        out.append({
            "card": c.get("cardId"), "note": c.get("note"), "deck": c.get("deckName"),
            "front": values[0] if values else "", "back": " · ".join(v for v in values[1:3] if v),
            "interval": c.get("interval"), "ease": (c.get("factor") or 0) / 10 or None,
            "lapses": c.get("lapses"), "reviews": c.get("reps"),
            "state": {0: "new", 1: "learning", 2: "review", 3: "relearning"}.get(c.get("type"), "?"),
            "suspended": c.get("queue") == -1,
        })
    return out


def anki_ids(args, key):
    v = args.get(key)
    if not isinstance(v, list) or not v or not all(isinstance(i, int) and not isinstance(i, bool) for i in v):
        raise ToolError(f"`{key}`: a list of ids (from find or weak)")
    if len(v) > ANKI_MAX_CARDS:
        raise ToolError(f"`{key}`: at most {ANKI_MAX_CARDS} at a time")
    return v


def anki_count(query):
    return len(anki_call("findCards", {"query": query}) or [])


def anki_deck_arg(args, required=False):
    deck = args.get("deck")
    if deck is None and not required:
        return ""
    return as_str(args, "deck", max_len=200)


def anki_progress(deck, days):
    q = anki_deck_query(deck)
    by_day = anki_call("getNumCardsReviewedByDay") or []
    by_day = {d: n for d, n in by_day if isinstance(d, str)}
    today = datetime.date.today()
    recent = [[(today - datetime.timedelta(days=i)).isoformat(),
               by_day.get((today - datetime.timedelta(days=i)).isoformat(), 0)] for i in range(days)]
    streak = 0
    for i in range(0, 3650):
        day = (today - datetime.timedelta(days=i)).isoformat()
        if by_day.get(day):
            streak += 1
        elif i > 0:  # today not studied yet doesn't break it
            break
    rated = anki_count(f"{q} rated:{days}")
    again = anki_count(f"{q} rated:{days}:1")
    return {
        "deck": deck or "(every deck)",
        "reviewedToday": anki_call("getNumCardsReviewedToday"),
        "streakDays": streak,
        # Reviews per day, every deck (Anki keeps no per-deck daily count).
        "perDay": recent,
        "cardsReviewed": rated, "failedOnce": again,
        "passRate": round(1 - again / rated, 3) if rated else None,
        "cards": {"new": anki_count(f"{q} is:new -is:suspended"),
                  "learning": anki_count(f"{q} is:learn -is:suspended"),
                  "young": anki_count(f"{q} -is:new prop:ivl<21 -is:suspended"),
                  "mature": anki_count(f"{q} prop:ivl>=21 -is:suspended"),
                  "suspended": anki_count(f"{q} is:suspended"),
                  "dueToday": anki_count(f"{q} is:due -is:suspended")},
        "days": days,
    }


# -- A deck's options ---------------------------------------------------------------
# Anki's deck options: most live in a preset (Default…), which several decks
# can share; a deck also has its own new/review limits. The agents see them by
# name (as Anki's options screen words them); the add-on's
# nixbookDeckOptions / nixbookSetDeckOptions read and change Anki's own
# dicts (PRESET_PATHS / DECK_KEYS there).
# name -> (where, path, kind, low, high): where is preset | deck | collection;
# kind int | float | bool | steps (learning steps, "10m 1d") | ease (the
# starting ease, 2.5 = 2500) | a tuple of choices (their index is the value).
ANKI_OPTIONS = {
    "newCardsPerDay": ("preset", "new.perDay", "int", 0, 9999),
    "maximumReviewsPerDay": ("preset", "rev.perDay", "int", 0, 99999),
    "learningSteps": ("preset", "new.delays", "steps", None, None),
    "relearningSteps": ("preset", "lapse.delays", "steps", None, None),
    "graduatingIntervalDays": ("preset", "new.ints.0", "int", 1, 36500),
    "easyIntervalDays": ("preset", "new.ints.1", "int", 1, 36500),
    "maximumIntervalDays": ("preset", "rev.maxIvl", "int", 1, 36500),
    "minimumIntervalDays": ("preset", "lapse.minInt", "int", 1, 36500),
    "desiredRetention": ("preset", "desiredRetention", "float", 0.7, 0.99),
    "startingEase": ("preset", "new.initialFactor", "ease", 1.31, 5.0),
    "easyBonus": ("preset", "rev.ease4", "float", 1.0, 5.0),
    "intervalModifier": ("preset", "rev.ivlFct", "float", 0.5, 2.0),
    "hardInterval": ("preset", "rev.hardFactor", "float", 0.5, 1.3),
    "newIntervalAfterLapse": ("preset", "lapse.mult", "float", 0.0, 1.0),
    "leechThreshold": ("preset", "lapse.leechFails", "int", 1, 99),
    "leechAction": ("preset", "lapse.leechAction", ("suspend", "tag only"), None, None),
    "buryNewSiblings": ("preset", "new.bury", "bool", None, None),
    "buryReviewSiblings": ("preset", "rev.bury", "bool", None, None),
    "buryInterdayLearningSiblings": ("preset", "buryInterdayLearning", "bool", None, None),
    "newCardsVsReviews": ("preset", "newMix", ("mix with reviews", "after reviews", "before reviews"), None, None),
    "maximumAnswerSeconds": ("preset", "maxTaken", "int", 30, 7200),
    "showAnswerTimer": ("preset", "timer", "bool", None, None),
    "autoplayAudio": ("preset", "autoplay", "bool", None, None),
    "replayQuestionAudioWithAnswer": ("preset", "replayq", "bool", None, None),
    # The deck's own, over its preset's (null: the preset's).
    "thisDeckNewLimit": ("deck", "newLimit", "int?", 0, 9999),
    "thisDeckReviewLimit": ("deck", "reviewLimit", "int?", 0, 99999),
    "thisDeckDesiredRetention": ("deck", "desiredRetention", "float?", 0.7, 0.99),
    # Every deck at once.
    "fsrs": ("collection", "fsrs", "bool", None, None),
}


def anki_get_path(conf, path):
    node = conf
    for part in path.split("."):
        node = node[int(part)] if isinstance(node, list) else node.get(part)
        if node is None:
            return None
    return node


def anki_steps_text(minutes):
    out = []
    for m in minutes or []:
        m = float(m)
        if m >= 1440 and m % 1440 == 0:
            out.append(f"{int(m // 1440)}d")
        elif m >= 60 and m % 60 == 0:
            out.append(f"{int(m // 60)}h")
        elif m == int(m):
            out.append(f"{int(m)}m")
        else:
            out.append(f"{round(m * 60)}s")
    return " ".join(out)


def anki_steps(value, name):
    """'1m 10m 1d' (or a list of those, or of minutes) -> minutes."""
    items = value.replace(",", " ").split() if isinstance(value, str) else value
    if not isinstance(items, list) or len(items) > 20:
        raise ToolError(f"`{name}`: steps like \"1m 10m 1d\" (s, m, h, d; at most 20)")
    out = []
    for item in items:
        if isinstance(item, (int, float)) and not isinstance(item, bool):
            m = float(item)
        else:
            match = re.fullmatch(r"(\d+(?:\.\d+)?)\s*([smhd]?)", str(item).strip().lower())
            if not match:
                raise ToolError(f"`{name}`: {item!r} isn't a step (10m, 1h, 1d)")
            m = float(match.group(1)) * {"s": 1 / 60, "": 1, "m": 1, "h": 60, "d": 1440}[match.group(2)]
        if not 0 < m <= 1440 * 365:
            raise ToolError(f"`{name}`: a step is between 1 second and a year")
        out.append(round(m, 3))
    return out


def anki_options_view(raw):
    """Anki's dicts (nixbookDeckOptions) -> the options by name."""
    conf, limits = raw.get("preset") or {}, raw.get("deckLimits") or {}
    values = {}
    for name, (where, path, kind, _low, _high) in ANKI_OPTIONS.items():
        if where == "collection":
            v = raw.get("fsrs")
        elif where == "deck":
            v = limits.get(path)
        else:
            v = anki_get_path(conf, path)
        if v is None and where != "deck":
            continue
        if kind == "steps":
            v = anki_steps_text(v)
        elif kind == "ease":
            v = round(v / 1000, 2)
        elif kind == "bool":
            v = bool(v)
        elif isinstance(kind, tuple):
            v = kind[v] if isinstance(v, int) and 0 <= v < len(kind) else v
        values[name] = v
    shared = raw.get("sharedWith")
    return {
        "deck": raw.get("deck"),
        "preset": conf.get("name"),
        "presetSharedWith": shared,
        "options": values,
        "note": ("desiredRetention is what FSRS aims for; with fsrs off, Anki uses the SM-2 options "
                 "(startingEase, easyBonus, intervalModifier, hardInterval, newIntervalAfterLapse). "
                 "thisDeck… null: the preset's limit."),
    }


def anki_options_raw(deck):
    """The deck's options from Anki (the shell's add-on), else AnkiConnect's
    getDeckConfig (preset only, sharing unknown)."""
    try:
        return anki_call("nixbookDeckOptions", {"deck": deck})
    except AnkiClosed:
        raise
    except ToolError as e:
        if "unsupported action" not in str(e).lower():
            raise
    conf = anki_call("getDeckConfig", {"deck": deck})
    if not isinstance(conf, dict):
        raise ToolError(f"Anki: no deck {deck!r}")
    return {"deck": deck, "preset": conf, "sharedWith": None, "deckLimits": {}, "fsrs": None}


def anki_option_value(name, value):
    """VALUE for option NAME, checked -> Anki's own form."""
    where, path, kind, low, high = ANKI_OPTIONS[name]
    if isinstance(kind, str) and kind.endswith("?"):
        if value is None:
            return None
        kind = kind[:-1]
    if kind == "steps":
        return anki_steps(value, name)
    if isinstance(kind, tuple):
        if isinstance(value, str) and value.lower() in kind:
            return kind.index(value.lower())
        raise ToolError(f"`{name}`: one of " + ", ".join(f'"{c}"' for c in kind))
    if kind == "bool":
        if not isinstance(value, bool):
            raise ToolError(f"`{name}`: true or false")
        return int(value) if path == "timer" else value  # Anki keeps the timer as 0/1
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        raise ToolError(f"`{name}`: a number")
    if kind == "int" and value != int(value):
        raise ToolError(f"`{name}`: a whole number")
    if not low <= value <= high:
        raise ToolError(f"`{name}`: between {low} and {high}")
    if kind == "ease":
        return int(round(value * 1000))
    return int(value) if kind == "int" else float(value)


def anki_set_options(ctx, args):
    deck = anki_deck_arg(args, required=True)
    changes = args.get("options")
    if not isinstance(changes, dict) or not changes:
        raise ToolError("set_options: `options` {name: value}, the names `options` answers with")
    unknown = sorted(set(changes) - set(ANKI_OPTIONS))
    if unknown:
        raise ToolError("not an Anki option here: " + ", ".join(unknown) + " (options: " + ", ".join(ANKI_OPTIONS) + ")")
    raw = anki_options_raw(deck)
    if raw.get("sharedWith") is None:
        raise ToolError("changing a deck's options needs nixbook-shell's Anki add-on (with AnkiConnect alone it "
                        "can only be read): ask the user to change them in Anki (the deck's gear > Options)")
    before = anki_options_view(raw)["options"]
    preset, limits, fsrs = {}, {}, None
    for name, value in changes.items():
        where, path, *_ = ANKI_OPTIONS[name]
        v = anki_option_value(name, value)
        if where == "preset":
            preset[path] = v
        elif where == "deck":
            limits[path] = v
        else:
            fsrs = v
    scope = args.get("scope")
    shared = raw.get("sharedWith") or []
    if preset and shared and scope not in ("preset", "deck"):
        raise ToolError(f"{deck}'s options preset ({raw['preset'].get('name')}) is also used by "
                        + ", ".join(shared[:10]) + (f" and {len(shared) - 10} more" if len(shared) > 10 else "")
                        + ": pass scope \"preset\" to change it for all of them, or \"deck\" to give "
                        + f"{deck} a copy of its own first (ask the user which)")
    lines = [f"{n}: {before.get(n)!r} → {changes[n]!r}" for n in changes]
    where = (f" (preset {raw['preset'].get('name')}, also used by {len(shared)} other deck{'s' if len(shared) != 1 else ''})"
             if preset and shared and scope == "preset" else " (a copy of its preset for this deck alone)"
             if preset and shared else "")
    if fsrs is not None:
        lines.append("FSRS is one switch for every deck")
    ask_user_yes(ctx, f"Let the agent change the Anki options of {deck}?",
                 "; ".join(lines)[:600] + where + ".",
                 key=None if fsrs is not None else f"anki:options:{deck}",
                 label=f"Change the Anki options of {deck}")
    after = anki_call("nixbookSetDeckOptions", {"deck": deck, "preset": preset, "deckLimits": limits,
                                                "fsrs": fsrs, "ownPreset": bool(preset and shared and scope == "deck")})
    return {"changed": list(changes), **anki_options_view(after)}


@tool(
    "anki",
    "shell",
    "The user's Anki flashcards (the Anki app, through AnkiConnect; Anki must be open). Reading: "
    "status (open?, AnkiWeb account, today's reviews, every top-level deck's new/learning/due); "
    "decks (each deck's counts); find {query: Anki search syntax, e.g. \"deck:Japanese tag:verb\", "
    "\"is:due\", \"rated:7:1\", \"猫\"; limit} → cards (front, back, interval, ease, lapses, state); "
    "progress {deck, days: 1-90 (14)} → reviews per day, streak, pass rate over those days, new / "
    "young / mature / due cards; weak {deck, limit} → the cards failed most (lapses), to practise or "
    "fix; options {deck} → the deck's options by name (new cards/day, maximum reviews/day, learning "
    "steps, desired retention, FSRS…; its preset and the decks sharing it). Changing: add {deck, notes: [{front, back, tags}] (≤ 50), model (Basic)} (duplicates "
    "skipped; the deck made when missing); update {note, front, back}; tag {notes, add, remove}; "
    "suspend / unsuspend {cards}; move {cards, deck}; delete {notes} (asked to the user first); sync "
    "(with AnkiWeb, Anki's own sync); study {deck} (Anki's review on screen); set_options {deck, "
    "options: {name: value} (the names options gives: newCardsPerDay 30, learningSteps \"1m 10m 1d\", "
    "desiredRetention 0.9, thisDeckNewLimit null…), scope: preset | deck (needed when the preset is "
    "shared: change it for every deck on it, or give this deck its own copy; ask the user which)} "
    "(asked to the user first). Ids come from find and weak. Never change a card's schedule by hand: "
    "Anki decides when a card comes back.",
    obj({
        "action": {"type": "string", "enum": list(ANKI_ACTIONS)},
        "query": {"type": "string", "description": "find: Anki search syntax"},
        "deck": {"type": "string", "description": "a deck's full name (Japanese::Kana); empty: every deck"},
        "limit": {"type": "integer", "description": "find (20, ≤ 100), weak (10, ≤ 50)"},
        "days": {"type": "integer", "description": "progress: 1-90 (14)"},
        "notes": {"type": "array", "description": "add: [{front, back, tags}]; tag, delete: note ids",
                  "items": {}},
        "model": {"type": "string", "description": "add: a note type (Basic)"},
        "note": {"type": "integer", "description": "update: the note id"},
        "front": {"type": "string"},
        "back": {"type": "string"},
        "cards": {"type": "array", "items": {"type": "integer"}, "description": "card ids"},
        "add": {"type": "string", "description": "tag: tags to add, space-separated"},
        "remove": {"type": "string", "description": "tag: tags to remove, space-separated"},
        "options": {"type": "object", "description": "set_options: {name: value}, names as options gives them"},
        "scope": {"type": "string", "enum": ["preset", "deck"],
                  "description": "set_options on a shared preset: every deck on it, or a copy for this deck"},
    }, ["action"]),
    brief="The user's Anki flashcards (Anki open): status, decks, find, progress (reviews, streak, "
          "pass rate, mature cards), weak (failed most), options (a deck's settings); add, update, tag, "
          "suspend, unsuspend, move, delete (asked), set_options (asked), sync, study.",
    destructive=True,
)
def t_anki(ctx, args):
    action = args.get("action")
    if action in ANKI_READS:
        try:
            return t_anki_live(ctx, args, action)
        except AnkiClosed:
            # Closed: the same answer from the collection as Anki last saved it.
            read_args = {k: args[k] for k in ("deck", "query", "limit", "days") if k in args}
            if action == "find":
                read_args["query"] = as_str(args, "query", max_len=500)
            result = anki_read(action, read_args)
            if result is None:
                raise
            if action == "options":
                result = anki_options_view(result)
            note = "Anki is closed: this is the collection as Anki last saved it (adding or changing cards needs Anki open)"
            return [text({"note": note, **result} if isinstance(result, dict) else {"note": note, "decks": result})]
    return t_anki_live(ctx, args, action)


def t_anki_live(ctx, args, action):
    if action == "status":
        version = anki_call("version", timeout=5)
        try:
            account = anki_call("nixbookAccount", timeout=5)
        except ToolError:
            account = None
        names = anki_call("deckNames") or []
        top = [n for n in names if "::" not in n]
        stats = anki_call("getDeckStats", {"decks": top}) if top else {}
        decks = [{"deck": s.get("name"), "new": s.get("new_count"), "learning": s.get("learn_count"),
                  "due": s.get("review_count")} for s in (stats or {}).values()]
        return [text({"open": True, "ankiConnect": version,
                      "ankiWeb": (account or {}).get("user") if account else None,
                      "reviewedToday": anki_call("getNumCardsReviewedToday"), "decks": decks})]
    if action == "decks":
        names = anki_call("deckNames") or []
        stats = anki_call("getDeckStats", {"decks": names[:200]}) if names else {}
        return [text([{"deck": s.get("name"), "new": s.get("new_count"), "learning": s.get("learn_count"),
                       "due": s.get("review_count"), "cards": s.get("total_in_deck")}
                      for s in sorted((stats or {}).values(), key=lambda s: s.get("name", ""))])]
    if action == "find":
        query = as_str(args, "query", max_len=500)
        limit = max(1, min(100, as_int(args, "limit", required=False) or 20))
        ids = anki_call("findCards", {"query": query}) or []
        return [text({"total": len(ids), "cards": anki_cards(ids[:limit])})]
    if action == "progress":
        days = max(1, min(90, as_int(args, "days", required=False) or 14))
        return [text(anki_progress(anki_deck_arg(args), days))]
    if action == "options":
        return [text(anki_options_view(anki_options_raw(anki_deck_arg(args, required=True))))]
    if action == "set_options":
        return [text(anki_set_options(ctx, args))]
    if action == "weak":
        q = anki_deck_query(anki_deck_arg(args))
        limit = max(1, min(50, as_int(args, "limit", required=False) or 10))
        ids = anki_call("findCards", {"query": f"{q} prop:lapses>=2 -is:suspended"}) or []
        cards = sorted(anki_cards(ids[:ANKI_MAX_CARDS]), key=lambda c: (-(c["lapses"] or 0), c["ease"] or 999))
        return [text({"total": len(ids), "cards": cards[:limit]})]
    if action == "add":
        deck = anki_deck_arg(args, required=True)
        model = as_str(args, "model", required=False, max_len=100) or "Basic"
        notes = args.get("notes")
        if not isinstance(notes, list) or not notes or not all(isinstance(n, dict) for n in notes):
            raise ToolError("`notes`: [{front, back, tags}]")
        if len(notes) > ANKI_MAX_NOTES:
            raise ToolError(f"`notes`: at most {ANKI_MAX_NOTES} at a time")
        names = anki_call("modelFieldNames", {"modelName": model}) or []
        if len(names) < 2:
            raise ToolError(f"Anki has no note type {model!r} with two fields")
        built = []
        for n in notes:
            front, back = str(n.get("front") or "").strip(), str(n.get("back") or "").strip()
            if not front or len(front) > 2000 or len(back) > 4000:
                raise ToolError("each note: a front (≤ 2000 characters) and a back (≤ 4000)")
            tags = n.get("tags") or []
            tags = tags.split() if isinstance(tags, str) else [str(t) for t in tags if isinstance(t, str)]
            built.append({"deckName": deck, "modelName": model, "fields": {names[0]: front, names[1]: back},
                          "options": {"allowDuplicate": False, "duplicateScope": "deck"},
                          "tags": [t for t in tags if re.fullmatch(r"[^\s\"]{1,60}", t)][:10] + ["from-agent"]})
        anki_call("createDeck", {"deck": deck})
        verdicts = anki_call("canAddNotes", {"notes": built}) or []
        ok = [n for n, can in zip(built, verdicts) if can]
        ids = anki_call("addNotes", {"notes": ok}) if ok else []
        return [text({"added": len([i for i in ids or [] if i]), "skipped": len(built) - len(ok),
                      "deck": deck, "notes": [i for i in ids or [] if i]})]
    if action == "update":
        note = as_int(args, "note")
        info = (anki_call("notesInfo", {"notes": [note]}) or [None])[0]
        if not info or not info.get("fields"):
            raise ToolError(f"no note {note}")
        order = [k for k, _ in sorted(info["fields"].items(), key=lambda kv: kv[1].get("order", 0))]
        fields = {}
        if args.get("front") is not None:
            fields[order[0]] = str(args["front"])[:2000]
        if args.get("back") is not None and len(order) > 1:
            fields[order[1]] = str(args["back"])[:4000]
        if not fields:
            raise ToolError("update: `front` and/or `back`")
        anki_call("updateNoteFields", {"note": {"id": note, "fields": fields}})
        return [text({"updated": note, "fields": list(fields)})]
    if action == "tag":
        notes = anki_ids(args, "notes")
        add = as_str(args, "add", required=False, max_len=200)
        remove = as_str(args, "remove", required=False, max_len=200)
        if not add and not remove:
            raise ToolError("tag: `add` and/or `remove`")
        if add:
            anki_call("addTags", {"notes": notes, "tags": add})
        if remove:
            anki_call("removeTags", {"notes": notes, "tags": remove})
        return [text({"notes": len(notes), "added": add or "", "removed": remove or ""})]
    if action in ("suspend", "unsuspend"):
        cards = anki_ids(args, "cards")
        anki_call(action, {"cards": cards})
        return [text({action + "ed": len(cards)})]
    if action == "move":
        cards = anki_ids(args, "cards")
        deck = anki_deck_arg(args, required=True)
        anki_call("createDeck", {"deck": deck})
        anki_call("changeDeck", {"cards": cards, "deck": deck})
        return [text({"moved": len(cards), "deck": deck})]
    if action == "delete":
        notes = anki_ids(args, "notes")
        info = anki_call("notesInfo", {"notes": notes[:5]}) or []
        fronts = [anki_plain(next(iter(sorted((n.get("fields") or {}).items(), key=lambda kv: kv[1].get("order", 0))),
                                  ("", {"value": ""}))[1].get("value"), 40) for n in info]
        more = f" and {len(notes) - len(fronts)} more" if len(notes) > len(fronts) else ""
        ask_user_yes(ctx, f"Let the agent delete {len(notes)} Anki note{'s' if len(notes) != 1 else ''}?",
                     "With their cards and review history: " + ", ".join(f"“{f}”" for f in fronts if f) + more + ".")
        anki_call("deleteNotes", {"notes": notes})
        return [text({"deleted": len(notes)})]
    if action == "sync":
        anki_call("sync", timeout=120)
        return [text("synced with AnkiWeb")]
    if action == "study":
        deck = anki_deck_arg(args)
        if deck:
            anki_call("guiDeckReview", {"name": deck})
        else:
            anki_call("guiDeckBrowser")
        return [text(f"Anki's review of {deck} is on screen" if deck else "Anki's deck list is on screen")]
    raise ToolError("`action`: " + ", ".join(ANKI_ACTIONS))


# -- The evening nudge (the Initiative's moment tick) -------------------------------
ANKI_NUDGE_HOURS = (19, 23)


def anki_nudge(cfg, event, now):
    """In the evening, once a day: cards due and none studied today, said
    (with the streak at stake) through the usual gates; None when not now.
    No model: the numbers are Anki's."""
    if shell_setting("anki.enable", False) is not True or shell_setting("ai.initiative.ankiNudge", True) is not True:
        return None
    if not ANKI_NUDGE_HOURS[0] <= time.localtime(now).tm_hour < ANKI_NUDGE_HOURS[1]:
        return None
    today = time.strftime("%Y-%m-%d", time.localtime(now))
    if read_initiative().get("ankiNudgeDay") == today:
        return None
    deck = str(shell_setting("anki.deck", "") or "").strip()
    try:
        try:
            p = anki_progress(deck, 7)
        except AnkiClosed:
            p = anki_read("progress", {"deck": deck, "days": 7})
    except ToolError:
        return None
    if not isinstance(p, dict):
        return None
    with Initiative() as m:
        m.data["ankiNudgeDay"] = today  # looked once today, said or not
        m.save()
    due = int((p.get("cards") or {}).get("dueToday") or 0)
    if p.get("reviewedToday") or due <= 0:
        return {"action": "none", "why": "anki: studied today, or nothing due"}
    streak = int(p.get("streakDays") or 0)
    where = f" in {deck}" if deck else ""
    said = (f"{due} Anki cards are due{where} and none studied today: your {streak}-day streak ends tonight. "
            "Shall I open Anki?" if streak >= 2 else
            f"{due} Anki cards are due{where}, none studied today yet. Shall I open Anki?")
    item = {"kind": "anki", "key": f"anki:{today}", "title": "DAI", "text": said, "ttl": 5 * 3600}
    with Initiative() as m:
        out = deliver(cfg, m.data, item, "notify", False, now)
        m.save()
    return out


def anki_week_line():
    """The last seven days in Anki, for the weekly report: "" when Anki is
    off or can't be read."""
    if shell_setting("anki.enable", False) is not True:
        return ""
    try:
        try:
            p = anki_progress("", 7)
        except AnkiClosed:
            p = anki_read("progress", {"days": 7})
    except ToolError:
        return ""
    if not isinstance(p, dict):
        return ""
    days = p.get("perDay") or []
    reviews = sum(n for _, n in days)
    studied = sum(1 for _, n in days if n)
    if not reviews:
        return "Anki: no reviews this week."
    rate = p.get("passRate")
    return (f"Anki: {reviews} reviews over {studied} day{'s' if studied != 1 else ''}"
            + (f", a {p['streakDays']}-day streak" if (p.get("streakDays") or 0) >= 2 else "")
            + (f", {round(rate * 100)}% passed" if isinstance(rate, (int, float)) else "") + ".")
