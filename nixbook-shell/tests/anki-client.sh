#!/usr/bin/env bash
# The shell's own Anki client (nixbook-anki, scripts/anki-client.py), with no
# Anki app: adding the kana deck, reviewing with Anki's scheduler (the queue,
# counts, undo, a wrong card refused), and syncing two collections through
# Anki's own sync server (anki-sync-server, nixpkgs) with a stand-in keyring:
# sign-in (a wrong password refused), a first upload, a fresh download, a
# review and a new note going both ways, sign-out; and a shared deck (.apkg,
# made here with Anki's own exporter) imported with its sound.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
shell="$(cd "$here/.." && pwd)"
repo="$(cd "$shell/.." && pwd)"

client=$(nix-build --no-out-link "$shell" -A package.passthru.ankiClient)
fetch=$(nix-build --no-out-link "$shell" -A package.passthru.ankiFetch)
server=$(nix-build --no-out-link -E "(import $repo/lib/pkgs.nix { }).anki-sync-server")
tmp=$(mktemp -d)
cleanup() {
  [ -n "${server_pid:-}" ] && kill "$server_pid" 2>/dev/null || true
  [ -n "${gh_pid:-}" ] && kill "$gh_pid" 2>/dev/null || true
  rm -rf "$tmp"
}
trap cleanup EXIT

# A keyring stand-in: one file per client ($FAKE_KEYS).
cat >"$tmp/secret-tool" <<'EOF'
#!/usr/bin/env bash
case "$1" in
  store) cat >"$FAKE_KEYS" ;;
  lookup) [ -f "$FAKE_KEYS" ] && cat "$FAKE_KEYS" || exit 1 ;;
  clear) rm -f "$FAKE_KEYS" ;;
esac
EOF
chmod +x "$tmp/secret-tool"

port=$((27000 + RANDOM % 2000))
mkdir -p "$tmp/server"
SYNC_USER1=tester:hunter2 SYNC_BASE="$tmp/server" SYNC_HOST=127.0.0.1 SYNC_PORT=$port \
  "$server/bin/anki-sync-server" >"$tmp/server.log" 2>&1 &
server_pid=$!
for _ in $(seq 50); do
  (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null && break
  sleep 0.1
done

notes=$(node -e '
const fs = require("fs");
const s = fs.readFileSync(process.argv[1], "utf8").replace(/^\.pragma library/m, "");
const a = new Function(s + "\nreturn { kanaNotes, models, wordNote }")();
console.log(JSON.stringify({ models: a.models(), kana: a.kanaNotes("Japanese"),
  word: a.wordNote({ w: "猫", r: "ねこ", m: "cat" }, "Japanese") }));
' "$shell/src/modules/common/functions/anki_cards.js")

# A shared deck as Anki exports one: a deck, a note with a sound, the
# sound file (Anki's library, as the client runs it).
pythonpath=$(sed -n 's/^export PYTHONPATH=//p' "$client/bin/nixbook-anki")
python=$(grep -o '/nix/store/[^ ]*/bin/python3' "$client/bin/nixbook-anki" | head -n 1)
mkdir -p "$tmp/maker"
PYTHONPATH=$pythonpath "$python" -P - "$tmp/maker" "$tmp/shared.apkg" <<'EOF'
import os, sys
from anki.collection import Collection, DeckIdLimit, ExportAnkiPackageOptions
d, out = sys.argv[1], sys.argv[2]
col = Collection(os.path.join(d, "collection.anki2"))
did = col.decks.id("Shared Kana", create=True)
for front, back in (("あ", "a"), ("い", "i")):
    n = col.new_note(col.models.by_name("Basic"))
    n["Front"], n["Back"] = front, f"{back}[sound:{back}.mp3]"
    col.add_note(n, did)
for back in ("a", "i"):
    with open(os.path.join(col.media.dir(), f"{back}.mp3"), "wb") as f:
        f.write(b"ID3fake sound " + back.encode())
col.export_anki_package(out_path=out, limit=DeckIdLimit(did),
                        options=ExportAnkiPackageOptions(with_scheduling=False, with_deck_configs=False, with_media=True, legacy=False))
col.close()
EOF
touch "$tmp/whole.colpkg"

# nixbook-anki-fetch against a fake GitHub: a release whose .apkg is that
# deck, and one with no deck.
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

FETCH_OUT="$fetch_out" NODECK_OUT="$nodeck_out" BAD_OUT="$bad_out" CLIENT="$client/bin/nixbook-anki" TMP="$tmp" ENDPOINT="http://127.0.0.1:$port/" NOTES="$notes" python3 - <<'EOF'
import json, os, subprocess, sys

tmp, notes = os.environ["TMP"], json.loads(os.environ["NOTES"])
failed = 0


def check(name, ok, detail=None):
    global failed
    print(("ok   - " if ok else "FAIL - ") + name + ("" if ok else f"  {detail!r}"))
    failed += not ok


def client(name):
    env = dict(os.environ, NIXBOOK_ANKI_DIR=f"{tmp}/{name}", XDG_STATE_HOME=f"{tmp}/{name}-state",
               NIXBOOK_ANKI_SECRET_TOOL=f"{tmp}/secret-tool", FAKE_KEYS=f"{tmp}/{name}.key")
    p = subprocess.Popen([os.environ["CLIENT"], "serve"], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                         text=True, env=env)
    n = [0]

    def ask(cmd, secret=None, **kw):
        n[0] += 1
        p.stdin.write(json.dumps({"id": n[0], "cmd": cmd, **kw}) + "\n" + (secret + "\n" if secret is not None else ""))
        p.stdin.flush()
        r = json.loads(p.stdout.readline())
        return r["result"] if r["ok"] else {"error": r["error"]}

    return p, ask


ep = os.environ["ENDPOINT"]
pa, A = client("A")
r = A("addNotes", models=notes["models"], notes=notes["kana"])
check("211 kana added", r == {"added": 211, "skipped": 0}, r)
r = A("addNotes", models=notes["models"], notes=notes["kana"])
check("added again: all skipped", r == {"added": 0, "skipped": 211}, r)

r = A("next", deck="Japanese")
check("the first card is あ, new, with Anki's intervals",
      "あ" in r["card"]["question"] and r["card"]["kind"] == "new" and len(r["card"]["intervals"]) == 4
      and not any("⁨" in i for i in r["card"]["intervals"]), r["card"])
check("the answer shows the sound", r["card"]["answer"].endswith("a"), r["card"]["answer"][-40:])
first = r["counts"]
r = A("answer", deck="Japanese", cardId=r["card"]["id"], ease=3)
check("answered Good: the next card, counts moved",
      "い" in r["card"]["question"] and r["counts"]["new"] == first["new"] - 1 and r["counts"]["learn"] == 1, r["counts"])
check("a card that isn't the one shown is refused",
      "error" in A("answer", deck="Japanese", cardId=1, ease=3))
r = A("undo", deck="Japanese")
check("undo gives the card back", r["counts"]["new"] == first["new"], r["counts"])
s = A("status", deck="Japanese", japaneseDeck="Japanese")
check("status: counts, the kana deck, 211 cards, signed out",
      s["counts"]["found"] and s["kanaDeck"] and s["cards"] == 211 and s["user"] is None, s)
check("sync signed out is refused", "error" in A("sync"))

check("a wrong password is refused", "error" in A("login", "nope", user="tester", endpoint=ep))
check("sign in", A("login", "hunter2", user="tester", endpoint=ep) == {"user": "tester"})
r = A("sync")
check("first sync with an empty server: upload", r.get("full") == "upload", r)

pb, B = client("B")
check("a fresh client signs in", B("login", "hunter2", user="tester", endpoint=ep) == {"user": "tester"})
r = B("sync")
check("its first sync: download", r.get("full") == "download", r)
check("it has the 211 cards", B("status", deck="Japanese")["cards"] == 211)

r = B("next", deck="Japanese")
B("answer", deck="Japanese", cardId=r["card"]["id"], ease=3)
check("a review there syncs", B("sync").get("done") is True)
check("and reaches the first", A("sync").get("done") is True and A("status", deck="Japanese")["counts"]["learn"] == 1)
A("addNotes", models=notes["models"], notes=[notes["word"]])
A("sync")
check("a new note reaches the other", B("sync").get("done") and B("status")["cards"] == 212)
recent = A("recent", deck="Japanese")
check("recent cards carry their fields", recent and "Kana" in recent[0]["fields"], recent[:1])

check("sign out", A("logout") == {"user": None} and "error" in A("sync"))

pc, C = client("C")
r = C("importPackage", path=f"{tmp}/shared.apkg")
check("a shared deck imported: its notes, its deck", r.get("added") == 2 and r.get("cards") == 2 and r.get("decks") == ["Shared Kana"], r)
check("its sounds in the media folder", os.path.isfile(f"{tmp}/C/collection.media/a.mp3"))
r = C("next", deck="Shared Kana")
check("its cards come in new, the sound on the answer",
      r["card"]["kind"] == "new" and "a.mp3" in r["card"]["answerSounds"], r["card"])
r = C("importPackage", path=f"{tmp}/shared.apkg")
check("imported again: nothing new", r.get("added") == 0, r)
check("a whole collection (.colpkg) is refused", "error" in C("importPackage", path=f"{tmp}/whole.colpkg"))
check("a missing file is refused", "error" in C("importPackage", path=f"{tmp}/nothing.apkg"))

out = os.environ["FETCH_OUT"].splitlines()
check("fetch: the release's .apkg, not its other files",
      out[0].startswith("INFO ") and out[0].endswith(" v1 Deck.v1.apkg") and out[-1] == f"DONE {tmp}/fetched/deck.apkg", out)
check("fetch: the file is the deck, no .part left",
      open(f"{tmp}/fetched/deck.apkg", "rb").read() == open(f"{tmp}/shared.apkg", "rb").read()
      and not os.path.exists(f"{tmp}/fetched/deck.apkg.part"))
check("fetch: a release without a deck says so", os.environ["NODECK_OUT"].startswith("ERROR no .apkg"), os.environ["NODECK_OUT"])
check("fetch: a bad repository name is refused", os.environ["BAD_OUT"].startswith("ERROR usage"), os.environ["BAD_OUT"])
r = C("status", deck="")
check("status lists the top-level decks", "Shared Kana" in r.get("topDecks", []), r.get("topDecks"))
for p in (pa, pb, pc):
    p.stdin.close()
    p.wait(timeout=30)
sys.exit(1 if failed else 0)
EOF
