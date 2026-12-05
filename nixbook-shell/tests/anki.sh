#!/usr/bin/env bash
# The shell's Anki pieces outside QML, with no Anki window: the add-on's
# learning to read (anki-addon/japanese.py, the built add-on with its kanji
# data: what you know from your kana and Kanji cards, the reading help on a
# Kaishi-like card fading as you learn, the Kana words and Kanji decks made
# from your words, a story kept, nothing made twice), its
# deck import (anki-addon/__init__.py, nixbookImportPackage: Anki's own
# library with a stand-in for Anki's window and AnkiConnect, importing an
# .apkg made by Anki's exporter: notes, deck, sound, cards new, twice = no
# duplicate, a .colpkg refused), its colours (theme.py: the palette file
# read, cleaned, made into Anki's CSS variables) and nixbook-anki-fetch against a fake
# GitHub (a release's .apkg, a release without one, a bad name).
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
shell="$(cd "$here/.." && pwd)"
repo="$(cd "$shell/.." && pwd)"

fetch=$(nix-build --no-out-link "$shell" -A package.passthru.ankiFetch)
reader=$(nix-build --no-out-link "$shell" -A package.passthru.ankiRead)
addon=$(nix-build --no-out-link "$shell" -A package.passthru.ankiAddon)/share/anki/addons/nixbook-shell
python=$(nix-build --no-out-link -E "let pkgs = import $repo/lib/pkgs.nix { }; py = pkgs.anki.python or pkgs.python3; in py.withPackages (ps: [ ps.decorator ps.distro ps.markdown ps.orjson ps.protobuf ps.requests ps.pysocks ps.typing-extensions ])")
lib=$(nix-build --no-out-link -E "(import $repo/lib/pkgs.nix { }).anki.lib")
site=$(echo "$lib"/lib/python3*/site-packages)
tmp=$(mktemp -d)
cleanup() {
  [ -n "${gh_pid:-}" ] && kill "$gh_pid" 2>/dev/null || true
  rm -rf "$tmp"
}
trap cleanup EXIT

# A shared deck as Anki exports one: a deck, two notes with a sound each.
mkdir -p "$tmp/maker"
PYTHONPATH=$site "$python/bin/python3" -P - "$tmp/maker" "$tmp/shared.apkg" <<'PY'
import os, sys
from anki.collection import Collection, DeckIdLimit, ExportAnkiPackageOptions
d, out = sys.argv[1], sys.argv[2]
col = Collection(os.path.join(d, "collection.anki2"))
did = col.decks.id("Shared Kana", create=True)
for front, back in (("あ", "a"), ("い", "i")):
    n = col.new_note(col.models.by_name("Basic"))
    n["Front"], n["Back"] = front, f"{back}[sound:{back}.mp3]"
    col.add_note(n, did)
    with open(os.path.join(col.media.dir(), f"{back}.mp3"), "wb") as f:
        f.write(b"ID3fake sound " + back.encode())
col.export_anki_package(out_path=out, limit=DeckIdLimit(did),
                        options=ExportAnkiPackageOptions(with_scheduling=False, with_deck_configs=False, with_media=True, legacy=False))
col.close()
PY
touch "$tmp/whole.colpkg"

# A user's collection as Anki leaves it: three notes, one reviewed today.
mkdir -p "$tmp/Anki2/User 1"
PYTHONPATH=$site "$python/bin/python3" -P - "$tmp/Anki2/User 1/collection.anki2" <<'PY'
import sys
from anki.collection import Collection
from anki.scheduler.v3 import CardAnswer
col = Collection(sys.argv[1])
did = col.decks.id("Japanese", create=True)
for front, back in (("猫", "cat"), ("犬", "dog"), ("鳥", "bird")):
    n = col.new_note(col.models.by_name("Basic"))
    n["Front"], n["Back"] = front, back
    col.add_note(n, did)
col.decks.select(did)
q = col.sched.get_queued_cards(fetch_limit=1)
from anki.cards import Card
card = Card(col)
card._load_from_backend_card(q.cards[0].card)
card.start_timer()
col.sched.answer_card(col.sched.build_answer(card=card, states=q.cards[0].states, rating=CardAnswer.GOOD))
col.close()
PY
before=$(stat -c %Y-%s "$tmp/Anki2/User 1/collection.anki2")
read_anki() { NIXBOOK_ANKI_BASE="$tmp/Anki2" XDG_RUNTIME_DIR="$tmp" "$reader/bin/nixbook-anki-read" "$@"; }
counts_out=$(read_anki counts '{"deck":"Japanese"}')
history_out=$(read_anki history '{"days":3}')
progress_out=$(read_anki progress '{"deck":"Japanese","days":7}')
recent_out=$(read_anki recent '{"deck":"Japanese"}')
widget_out=$(read_anki widget '{"deck":"Japanese","days":3,"recent":"Japanese"}')
after=$(stat -c %Y-%s "$tmp/Anki2/User 1/collection.anki2")

# The fake GitHub.
gh_port=$((29000 + RANDOM % 2000))
mkdir -p "$tmp/gh/repos/someone/deck/releases" "$tmp/gh/repos/someone/nodeck/releases" "$tmp/gh/files"
cp "$tmp/shared.apkg" "$tmp/gh/files/Deck.v1.apkg"
printf '{"tag_name":"v1","assets":[{"name":"notes.pdf","size":1,"browser_download_url":"http://127.0.0.1:%s/files/x"},{"name":"Deck.v1.apkg","size":%s,"browser_download_url":"http://127.0.0.1:%s/files/Deck.v1.apkg"}]}' \
  "$gh_port" "$(stat -c %s "$tmp/shared.apkg")" "$gh_port" >"$tmp/gh/repos/someone/deck/releases/latest"
printf '{"tag_name":"v1","assets":[]}' >"$tmp/gh/repos/someone/nodeck/releases/latest"
python3 -m http.server "$gh_port" --bind 127.0.0.1 --directory "$tmp/gh" >/dev/null 2>&1 &
gh_pid=$!
for _ in $(seq 50); do
  (exec 3<>"/dev/tcp/127.0.0.1/$gh_port") 2>/dev/null && break
  sleep 0.1
done
fetch_out=$(NIXBOOK_ANKI_GITHUB_API="http://127.0.0.1:$gh_port" "$fetch/bin/nixbook-anki-fetch" someone/deck "$tmp/fetched/deck.apkg")
nodeck_out=$(NIXBOOK_ANKI_GITHUB_API="http://127.0.0.1:$gh_port" "$fetch/bin/nixbook-anki-fetch" someone/nodeck "$tmp/fetched/none.apkg" || true)
bad_out=$("$fetch/bin/nixbook-anki-fetch" 'not a repo' "$tmp/fetched/x.apkg" || true)

COUNTS_OUT="$counts_out" HISTORY_OUT="$history_out" PROGRESS_OUT="$progress_out" RECENT_OUT="$recent_out" WIDGET_OUT="$widget_out" \
  UNTOUCHED="$([ "$before" = "$after" ] && echo yes || echo no)" ADDON="$shell/anki-addon/__init__.py" TMP="$tmp" FETCH_OUT="$fetch_out" NODECK_OUT="$nodeck_out" BAD_OUT="$bad_out" \
  PYTHONPATH=$site "$python/bin/python3" -P - <<'PY'
import importlib.util, json, os, sys, types
from anki.collection import Collection

tmp = os.environ["TMP"]
failed = 0


def check(name, ok, detail=None):
    global failed
    print(("ok   - " if ok else "FAIL - ") + name + ("" if ok else f"  {detail!r}"))
    failed += not ok


# Stand-ins for Anki's window (aqt) and AnkiConnect's class.
os.makedirs(os.path.join(tmp, "user"), exist_ok=True)
col = Collection(os.path.join(tmp, "user", "collection.anki2"))
aqt = types.ModuleType("aqt")
aqt.mw = types.SimpleNamespace(col=col, state="review", deckBrowser=None, pm=None, media_syncer=None)
hooks = types.SimpleNamespace(main_window_did_init=[], profile_did_open=[])
aqt.gui_hooks = hooks
qt = types.ModuleType("aqt.qt")
qt.QTimer = types.SimpleNamespace(singleShot=lambda ms, fn: None)
sys.modules.update({"aqt": aqt, "aqt.qt": qt})
connect = types.ModuleType("fake_ankiconnect")


class AnkiConnect:
    def handler(self):
        pass

    def sync(self):
        pass


connect.AnkiConnect = AnkiConnect
sys.modules["fake_ankiconnect"] = connect
spec = importlib.util.spec_from_file_location("nixbook_addon", os.environ["ADDON"])
spec.loader.exec_module(importlib.util.module_from_spec(spec))
check("the actions are added to AnkiConnect",
      all(hasattr(AnkiConnect, a) for a in ("nixbookAccount", "nixbookSignIn", "nixbookSignOut", "nixbookImportPackage")))

# theme.py: the palette the shell renders for Anki (app-templates/anki.json).
os.environ["XDG_STATE_HOME"] = os.path.join(tmp, "state")
qt.QFileSystemWatcher = qt.QWebEngineScript = object
colors = types.ModuleType("aqt.colors")
colors.FG = {"light": "#000000", "dark": "#ffffff"}
colors.CANVAS = {"light": "#f5f5f5", "dark": "#2c2c2c"}
colors.BUTTON_PRIMARY_BG = {"light": "#3b82f6", "dark": "#3b82f6"}
aqt.colors = colors
sys.modules["aqt.colors"] = colors
spec = importlib.util.spec_from_file_location("nixbook_theme", os.path.join(os.path.dirname(os.environ["ADDON"]), "theme.py"))
theme = importlib.util.module_from_spec(spec)
spec.loader.exec_module(theme)
os.makedirs(theme.APPS_DIR)
check("theme: no palette file, Anki's own colours", theme._read_palette() is None)
with open(theme.PALETTE_FILE, "w") as f:
    json.dump({"mode": "dark", "colors": {"FG": "#fff7fb", "CANVAS": "#110e11", "BUTTON_PRIMARY_BG": "#e0b6f0",
                                          "NOT_ANKIS": "#123456", "CANVAS_GLASS": "red; } body { x"}}, f)
p = theme._read_palette()
check("theme: Anki's own colour names only, nothing that isn't a colour",
      p["mode"] == "dark" and sorted(p["colors"]) == ["BUTTON_PRIMARY_BG", "CANVAS", "FG"], p)
light = p["colors"]["BUTTON_PRIMARY_BG"]
lum = theme._luminance(tuple(int(light[i:i + 2], 16) / 255 for i in (1, 3, 5)))
check("theme: a light primary darkened until Anki's white text reads on it", 1.05 / (lum + 0.05) >= 4.5, light)
css = theme.css_text(p)
check("theme: the colours as Anki's CSS variables, over its light and dark ones",
      css.startswith(":root, :root.night-mode {") and "--canvas: #110e11 !important;" in css and "--fg: #fff7fb !important;" in css, css[:200])
check("theme: the heatmap's cells in the accent", ".q20 { fill: color-mix(in srgb, var(--accent-card) 100%" in css)
check("theme: nothing without a palette", theme.css_text(None) == "")
with open(theme.PALETTE_FILE, "w") as f:
    f.write("{not json")
check("theme: a half-written file is no palette", theme._read_palette() is None)

imp = lambda p: AnkiConnect.nixbookImportPackage(AnkiConnect(), p)
r = imp(f"{tmp}/shared.apkg")
check("a shared deck imported: its notes, its deck", r["added"] == 2 and r["decks"] == ["Shared Kana"], r)
check("its sounds in Anki's media folder", os.path.isfile(os.path.join(col.media.dir(), "a.mp3")))
cards = [col.get_card(c) for c in col.find_cards('"deck:Shared Kana"')]
check("its cards come in new", len(cards) == 2 and all(c.type == 0 for c in cards), [c.type for c in cards])
r = imp(f"{tmp}/shared.apkg")
check("imported again: nothing new", r["added"] == 0 and r["decks"] == [], r)
for path, name in ((f"{tmp}/whole.colpkg", "a whole collection (.colpkg) is refused"),
                   (f"{tmp}/nothing.apkg", "a missing file is refused")):
    try:
        imp(path)
        check(name, False)
    except Exception:
        check(name, True)

out = os.environ["FETCH_OUT"].splitlines()
check("fetch: the release's .apkg, not its other files",
      out[0].startswith("INFO ") and out[0].endswith(" v1 Deck.v1.apkg") and out[-1] == f"DONE {tmp}/fetched/deck.apkg", out)
check("fetch: the file is the deck, no .part left",
      open(f"{tmp}/fetched/deck.apkg", "rb").read() == open(f"{tmp}/shared.apkg", "rb").read()
      and not os.path.exists(f"{tmp}/fetched/deck.apkg.part"))
check("fetch: a release without a deck says so", os.environ["NODECK_OUT"].startswith("ERROR no .apkg"), os.environ["NODECK_OUT"])
check("fetch: a bad repository name is refused", os.environ["BAD_OUT"].startswith("ERROR usage"), os.environ["BAD_OUT"])
r = json.loads(os.environ["COUNTS_OUT"])["result"]
check("reader: today's counts as Anki counts them, the decks", r["counts"]["new"] == 2 and r["counts"]["found"]
      and "Japanese" in r["decks"] and r["reviewedToday"] == 1, r)
h = json.loads(os.environ["HISTORY_OUT"])["result"]
check("reader: reviews per day, today first", len(h) == 3 and h[0][1] == 1 and h[1][1] == 0, h)
pr = json.loads(os.environ["PROGRESS_OUT"])["result"]
check("reader: progress (streak, the cards' states)", pr["streakDays"] == 1 and pr["cards"]["new"] == 2
      and pr["cardsReviewed"] == 1, pr)
rc = json.loads(os.environ["RECENT_OUT"])["result"]
check("reader: the recent cards, cardsInfo's shape", len(rc) == 1 and "Front" in rc[0]["fields"], rc)
w = json.loads(os.environ["WIDGET_OUT"])["result"]
check("reader: the widget's refresh in one run: counts, decks, history, recent",
      w["counts"] == r["counts"] and w["decks"] == r["decks"] and w["history"] == h and len(w["recent"]) == 1
      and w["collection"].endswith("User 1/collection.anki2"), w)
import datetime, time
midnight = datetime.datetime.combine(datetime.date.today() + datetime.timedelta(days=1), datetime.time()).timestamp()
check("reader: validUntil, by the next day at the latest", time.time() < w["validUntil"] <= midnight, w["validUntil"])
check("reader: the user's collection untouched", os.environ["UNTOUCHED"] == "yes")
col.close()
sys.exit(1 if failed else 0)
PY

# Learning to read (japanese.py), on a collection of its own.
JAPANESE="$addon" TMP="$tmp" PYTHONPATH=$site:$addon "$python/bin/python3" -P - <<'PY'
import os, sys
from anki.collection import Collection

tmp = os.environ["TMP"]
os.environ["XDG_CONFIG_HOME"] = os.path.join(tmp, "config")  # no config.json: the defaults
import japanese as j

failed = 0


def check(name, ok, detail=None):
    global failed
    print(("ok   - " if ok else "FAIL - ") + name + ("" if ok else f"  {detail!r}"))
    failed += not ok


os.makedirs(os.path.join(tmp, "ja"))
col = Collection(os.path.join(tmp, "ja", "collection.anki2"))


def model(name, fields, front):
    m = col.models.new(name)
    for f in fields:
        col.models.add_field(m, col.models.new_field(f))
    t = col.models.new_template("Card 1")
    t["qfmt"], t["afmt"] = front, "{{FrontSide}}"
    col.models.add_template(m, t)
    col.models.add(m)
    return col.models.by_name(name)


words = model("Kaishi 1.5k", ["Word", "Word Reading", "Word Meaning", "Word Furigana", "Word Audio", "Sentence",
                              "Sentence Meaning", "Sentence Furigana"], '<div lang="ja">{{Word}}<div>{{Sentence}}</div></div>')
did = col.decks.id("Kaishi 1.5k", create=True)


def word(w, furigana, meaning, sentence="", sentence_furigana=""):
    n = col.new_note(words)
    n["Word"], n["Word Furigana"], n["Word Meaning"], n["Word Audio"] = w, furigana, meaning, f"[sound:{meaning}.mp3]"
    n["Sentence"], n["Sentence Furigana"] = sentence, sentence_furigana
    col.add_note(n, did)
    return n


yasumu = word("休む", "休[やす]む", "to rest", "<b>私</b>は家で休みます。", "<b>私[わたし]</b>は 家[いえ]で 休[やす]みます。")
word("いい", "いい", "good")
word("家", "家[いえ]", "house")
word("なに", "なに", "what")
plain = j.knowledge(col)
q = yasumu.cards()[0].question()
check("japanese: no kana deck, the cards as they are", j.question_help(q, dict(yasumu.items()), "Kaishi 1.5k", plain) == q)

kana = model("nixbook Kana", ["Kana", "Romaji", "Note"], "{{Kana}}")
kd = col.decks.id("Japanese::Kana", create=True)
for k in "あいうえおやすむ":
    n = col.new_note(kana)
    n["Kana"], n["Romaji"] = k, j.romaji(k)
    col.add_note(n, kd)
# あいうえお learnt (an interval of 5 days); や す む met, a day.
col.db.execute("update cards set type = 2, queue = 2, ivl = 5 where nid in (select id from notes where mid = ? and flds like '%' || ? || '%')", kana["id"], "")
col.db.execute("update cards set ivl = 1 where nid in (select id from notes where mid = ? and substr(flds, 1, 1) in ('や', 'す', 'む'))", kana["id"])
col.db.execute("update cards set type = 2, queue = 2, ivl = 2 where nid = ?", yasumu.id)
know = j.knowledge(col)
st = j.status(col)
check("japanese: the kana known from their cards' intervals", st["kana"]["known"] == sorted("あいうえお") and st["kana"]["learning"] == sorted("すむや"), st)
q = j.question_help(yasumu.cards()[0].question(), dict(yasumu.items()), "Kaishi 1.5k", know)
check("japanese: a kanji not known gets its reading over it, in romaji while its kana aren't known",
      "<ruby>休<rt>yasu</rt></ruby>" in q and "<ruby>家<rt>いえ</rt></ruby>" in q, q)
check("japanese: a kana not known gets its romaji; the particle は said wa",
      '<ruby class="nbk">み<rt>mi</rt></ruby>' in q and '<ruby class="nbk">は<rt>wa</rt></ruby>' in q, q)
check("japanese: the sentence's bold kept", "<b><ruby>私<rt>watashi</rt></ruby></b>" in q, q)
grammar = model("nixbook Japanese grammar", ["Prompt", "Prompt Furigana", "Meaning"], '<div lang="ja">{{Prompt}}</div>')
gn = col.new_note(grammar)
gn["Prompt"], gn["Prompt Furigana"], gn["Meaning"] = "家で＿＿。", "家[いえ]で＿＿。", "I rest at home."
col.add_note(gn, did)
q = j.question_help(gn.cards()[0].question(), dict(gn.items()), "nixbook Japanese grammar", know)
check("japanese: a grammar card's sentence gets the help too, its gap kept",
      "<ruby>家<rt>いえ</rt></ruby>" in q and "＿＿" in q and '<ruby class="nbk">で<rt>de</rt></ruby>' in q, q)

r = j.sync(col, {"休": "A person leaning on a tree: resting."})
kw = {col.get_note(n)["Kana"]: col.get_note(n) for n in col.find_notes('"note:nixbook Kana word"')}
check("japanese: Kana words, only the words written with kana you know", sorted(kw) == ["いい", "いえ"], sorted(kw))
check("japanese: a kana word's romaji, meaning, word and audio", kw["いえ"]["Romaji"] == "ie" and kw["いえ"]["Word"] == "家"
      and kw["いえ"]["Audio"] == "[sound:house.mp3]", dict(kw["いえ"].items()))
kj = {col.get_note(n)["Kanji"]: col.get_note(n) for n in col.find_notes('"note:nixbook Kanji"')}
check("japanese: Kanji cards for the words started only", sorted(kj) == ["休"], sorted(kj))
k = kj.get("休")
check("japanese: a kanji's keyword, parts, your word, story", k is not None and k["Keyword"] == "rest"
      and k["Parts"] == "亻 person + 木 tree" and "休む <b>やす</b>む (yasumu)" in k["Words"] and "休 here is やす (yasu): its kun reading やす(む)" in k["Words"]
      and k["Story"] == "A person leaning on a tree: resting.", dict(k.items()) if k else None)
check("japanese: the kanji's word carries its sound, in the Words field (no new field: no full sync)",
      k is not None and "[sound:to rest.mp3]" in k["Words"] and "Audio" not in k.keys(), dict(k.items()) if k else None)
check("japanese: the readings said plainly (on, kun, okurigana)", k is not None and "on (from Chinese" in k["Readings"]
      and "やす(む)" in k["Readings"], dict(k.items()) if k else None)
check("japanese: how a kanji sounds in a word (shortened, doubled, special)",
      [j.how_line(c, j.kanji_in_word(c, w, f)) for c, w, f in (("日", "日本語", "日本語[にほんご]"), ("学", "学校", "学校[がっこう]"),
                                                            ("日", "今日", "今日[きょう]"))]
      == ["日 here is に (ni): its on reading ニチ, shortened", "学 here is がっ (gak): its on reading ガク, with a doubled consonant (っ)",
          "Here the whole word is read きょう (kyou): a special reading, 日 isn't said on its own"])
deck = col.decks.by_name("Japanese::Kanji")
check("japanese: the made decks have their own new cards a day", deck and deck.get("newLimit") == j.KANJI_NEW_PER_DAY, deck)
again = j.sync(col, {"休": "another story"})
check("japanese: synced again, nothing made twice, the story kept", again == {"kanaWords": 0, "kanji": 0}
      and col.get_note(k.id)["Story"] == "A person leaning on a tree: resting.", again)
# Nothing changed since: skipped, the word notes not even read.
real_word_notes = j.word_notes
j.word_notes = lambda col: (_ for _ in ()).throw(AssertionError("read"))
try:
    skipped = j.sync(col)
    check("japanese: the collection unchanged since the last sync: skipped", skipped == {"kanaWords": 0, "kanji": 0}, skipped)
except AssertionError:
    check("japanese: the collection unchanged since the last sync: skipped", False, "word notes read")
finally:
    j.word_notes = real_word_notes

# The reviewer's cache: dropped only by an answer on a kana or Kanji card.
j.cache.get(col)
j.cache.answered(None, yasumu.cards()[0], 3)
kept = j.cache.know is not None
kana_card = col.get_card(col.find_cards('"note:nixbook Kana"')[0])
j.cache.answered(None, kana_card, 3)
check("japanese: a word card answered keeps what it knows, a kana card's answer reads it again",
      kept and j.cache.know is None)

# The settings: config.json read again only when it changed.
os.makedirs(os.path.join(tmp, "config", "nixbook-shell"), exist_ok=True)
cfg = os.path.join(tmp, "config", "nixbook-shell", "config.json")
with open(cfg, "w") as f:
    f.write('{"language": {"japanese": {"ankiDeck": "日本語"}}}')
first = j.settings()["deck"]
real_open = open
opened = []
import builtins
builtins.open = lambda *a, **kw: (opened.append(a[0]), real_open(*a, **kw))[1]
try:
    j.settings()
finally:
    builtins.open = real_open
with open(cfg, "w") as f:
    f.write('{"language": {"japanese": {"ankiDeck": "Nihongo", "readingHelp": false}}}')
second = j.settings()
check("japanese: the settings cached until config.json changes", first == "日本語" and opened == []
      and second["deck"] == "Nihongo" and second["readingHelp"] is False, (first, opened, second))
os.remove(cfg)

col.db.execute("update cards set type = 2, queue = 2, ivl = 9 where nid = ?", k.id)
know = j.knowledge(col)
q = j.question_help(yasumu.cards()[0].question(), dict(yasumu.items()), "Kaishi 1.5k", know)
check("japanese: a kanji learnt loses its reading", "<rt>yasu</rt>" not in q and "休" in q, q)
a = j.answer_help("<ruby><rb>休</rb><rt>やす</rt></ruby>む", "Kaishi 1.5k", know)
check("japanese: on the answer, a reading with kana not known in romaji", "<rt>yasu</rt>" in a, a)
check("japanese: romaji as typed (Mozc), long sounds and small tsu",
      [j.romaji(w) for w in ("がっこう", "まっちゃ", "コーヒー", "ほんや", "きょう")] == ["gakkou", "matcha", "koohii", "hon'ya", "kyou"])
col.close()
sys.exit(1 if failed else 0)
PY
