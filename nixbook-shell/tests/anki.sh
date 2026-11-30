#!/usr/bin/env bash
# The shell's Anki pieces outside QML, with no Anki window: the add-on's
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

COUNTS_OUT="$counts_out" HISTORY_OUT="$history_out" PROGRESS_OUT="$progress_out" RECENT_OUT="$recent_out" \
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
check("reader: the user's collection untouched", os.environ["UNTOUCHED"] == "yes")
col.close()
sys.exit(1 if failed else 0)
PY
