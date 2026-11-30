#!/usr/bin/env bash
# The shell's own Anki client (nixbook-anki, scripts/anki-client.py), with no
# Anki app: a collection filled with a small deck (addNotes, which only the
# tests use), reviewing with Anki's scheduler (the queue, counts, undo, a
# wrong card refused), and syncing two collections through
# Anki's own sync server (anki-sync-server, nixpkgs) with a stand-in keyring:
# sign-in (a wrong password refused), a first upload, a fresh download, a
# review and a new note going both ways, sign-out.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
shell="$(cd "$here/.." && pwd)"
repo="$(cd "$shell/.." && pwd)"

client=$(nix-build --no-out-link "$shell" -A package.passthru.ankiClient)
server=$(nix-build --no-out-link -E "(import $repo/lib/pkgs.nix { }).anki-sync-server")
tmp=$(mktemp -d)
cleanup() {
  [ -n "${server_pid:-}" ] && kill "$server_pid" 2>/dev/null || true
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

CLIENT="$client/bin/nixbook-anki" TMP="$tmp" ENDPOINT="http://127.0.0.1:$port/" python3 - <<'EOF'
import json, os, subprocess, sys

tmp = os.environ["TMP"]
# A small deck of the user's kind (the shell itself adds none): a basic note
# type, 20 cards in order.
KANA = "あa いi うu えe おo かka きki くku けke こko さsa しshi すsu せse そso たta ちchi つtsu てte とto".split()
model = {"modelName": "Basic test", "inOrderFields": ["Front", "Back"], "css": "",
         "cardTemplates": [{"Name": "Card 1", "Front": "{{Front}}", "Back": "{{FrontSide}}<hr id=answer>{{Back}}"}]}
note = lambda front, back: {"deckName": "Japanese", "modelName": "Basic test", "fields": {"Front": front, "Back": back},
                            "options": {"allowDuplicate": False, "duplicateScope": "deck"}, "tags": ["test"]}
notes = {"models": [model], "kana": [note(k[0], k[1:]) for k in KANA], "word": note("猫", "ねこ cat")}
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
check("20 notes added", r == {"added": 20, "skipped": 0}, r)
r = A("addNotes", models=notes["models"], notes=notes["kana"])
check("added again: all skipped", r == {"added": 0, "skipped": 20}, r)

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
s = A("status", deck="Japanese")
check("status: counts, 20 cards, signed out",
      s["counts"]["found"] and s["cards"] == 20 and s["user"] is None, s)
check("sync signed out is refused", "error" in A("sync"))

check("a wrong password is refused", "error" in A("login", "nope", user="tester", endpoint=ep))
check("sign in", A("login", "hunter2", user="tester", endpoint=ep) == {"user": "tester"})
r = A("sync")
check("first sync with an empty server: upload", r.get("full") == "upload", r)

pb, B = client("B")
check("a fresh client signs in", B("login", "hunter2", user="tester", endpoint=ep) == {"user": "tester"})
r = B("sync")
check("its first sync: download", r.get("full") == "download", r)
check("it has the 20 cards", B("status", deck="Japanese")["cards"] == 20)

r = B("next", deck="Japanese")
B("answer", deck="Japanese", cardId=r["card"]["id"], ease=3)
check("a review there syncs", B("sync").get("done") is True)
check("and reaches the first", A("sync").get("done") is True and A("status", deck="Japanese")["counts"]["learn"] == 1)
A("addNotes", models=notes["models"], notes=[notes["word"]])
A("sync")
check("a new note reaches the other", B("sync").get("done") and B("status")["cards"] == 21)
recent = A("recent", deck="Japanese")
check("recent cards carry their fields", recent and "Front" in recent[0]["fields"], recent[:1])

check("sign out", A("logout") == {"user": None} and "error" in A("sync"))
for p in (pa, pb):
    p.stdin.close()
    p.wait(timeout=30)
sys.exit(1 if failed else 0)
EOF
