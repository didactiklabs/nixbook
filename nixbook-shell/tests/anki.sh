#!/usr/bin/env bash
# The shell's Anki pieces outside QML, with no Anki window: the add-on's
# deck import (anki-addon/__init__.py, nixbookImportPackage: Anki's own
# library with a stand-in for Anki's window and AnkiConnect, importing an
# .apkg made by Anki's exporter: notes, deck, sound, cards new, twice = no
# duplicate, a .colpkg refused) and nixbook-anki-fetch against a fake
# GitHub (a release's .apkg, a release without one, a bad name).
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
shell="$(cd "$here/.." && pwd)"
repo="$(cd "$shell/.." && pwd)"

fetch=$(nix-build --no-out-link "$shell" -A package.passthru.ankiFetch)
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

ADDON="$shell/anki-addon/__init__.py" TMP="$tmp" FETCH_OUT="$fetch_out" NODECK_OUT="$nodeck_out" BAD_OUT="$bad_out" \
  PYTHONPATH=$site "$python/bin/python3" -P - <<'PY'
import importlib.util, os, sys, types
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
col.close()
sys.exit(1 if failed else 0)
PY
