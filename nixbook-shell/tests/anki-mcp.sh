#!/usr/bin/env bash
# desktop-mcp's `anki` tool (scripts/desktop-mcp/79-anki.py) against a fake
# AnkiConnect: status, decks, find, progress, weak, add (duplicates skipped,
# tags kept), update, tag, suspend, move, delete (asked first: no → nothing
# deleted), study, and Anki closed.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
mcp="$here/../scripts/desktop-mcp.py"
tmp=$(mktemp -d)
# shellcheck disable=SC2329 # run by the trap
cleanup() {
  [ -n "${fake_pid:-}" ] && kill "$fake_pid" 2>/dev/null || true
  rm -rf "$tmp"
}
trap cleanup EXIT
failed=0
check() {
  if [ "$2" = "$3" ]; then echo "ok   - $1"; else
    echo "FAIL - $1"$'\n'"       expected: $2"$'\n'"       actual:   $3"
    failed=1
  fi
}

mkdir -p "$tmp"/{run,state/nixbook-shell,config,cache,data,bin}
chmod 700 "$tmp/run"
export XDG_RUNTIME_DIR="$tmp/run" XDG_STATE_HOME="$tmp/state" XDG_CONFIG_HOME="$tmp/config" \
  XDG_CACHE_HOME="$tmp/cache" XDG_DATA_HOME="$tmp/data" HOME="$tmp" NIXBOOK_PRIVACY_PSEUDONYMS=0
unset NIRI_SOCKET WAYLAND_DISPLAY DBUS_SESSION_BUS_ADDRESS
touch "$XDG_STATE_HOME/nixbook-shell/desktop-control-allowed"
# The user's answer to a question (notify-send's chosen action).
printf '#!/usr/bin/env bash\ncat "%s/answer" 2>/dev/null\n' "$tmp" >"$tmp/bin/notify-send"
chmod +x "$tmp/bin/notify-send"
export PATH="$tmp/bin:$PATH"

port=$((31000 + RANDOM % 2000))
cat >"$tmp/fake.py" <<'PY'
import json, sys
from http.server import BaseHTTPRequestHandler, HTTPServer
log = open(sys.argv[2], "a")
CARDS = {
    1: {"cardId": 1, "note": 11, "deckName": "Japanese", "fields": {"Front": {"value": "<b>猫</b>", "order": 0},
        "Back": {"value": "ねこ · cat[sound:neko.mp3]", "order": 1}}, "interval": 30, "factor": 2500, "lapses": 0,
        "reps": 9, "type": 2, "queue": 2},
    2: {"cardId": 2, "note": 12, "deckName": "Japanese", "fields": {"Front": {"value": "犬", "order": 0},
        "Back": {"value": "dog", "order": 1}}, "interval": 2, "factor": 1300, "lapses": 6, "reps": 20,
        "type": 2, "queue": 2},
    3: {"cardId": 3, "note": 13, "deckName": "Japanese::Kana", "fields": {"Front": {"value": "あ", "order": 0},
        "Back": {"value": "a", "order": 1}}, "interval": 1, "factor": 2000, "lapses": 3, "reps": 5,
        "type": 2, "queue": 2},
}
def result(action, p):
    if action == "version": return 6
    if action == "nixbookAccount": return {"user": "me@example.com", "syncing": False}
    if action == "deckNames": return ["Default", "Japanese", "Japanese::Kana"]
    if action == "getDeckStats":
        return {str(i): {"name": n, "new_count": 1, "learn_count": 2, "review_count": 3, "total_in_deck": 10}
                for i, n in enumerate(p["decks"])}
    if action == "getNumCardsReviewedToday": return 12
    if action == "getNumCardsReviewedByDay":
        import datetime
        d = datetime.date.today()
        return [[(d - datetime.timedelta(days=i)).isoformat(), 5] for i in range(3)]
    if action == "findCards":
        import re
        q = p["query"]
        for pat, ids in ((r"rated:\d+:1", [2]), (r"rated:\d+", [1, 2, 3]), (r"(^|\s)is:new", []),
                         (r"(^|\s)is:learn", []), (r"prop:ivl<21", [2, 3]), (r"prop:ivl>=21", [1]),
                         (r"(^|\s)is:suspended", []), (r"(^|\s)is:due", [2]), (r"prop:lapses>=2", [2, 3])):
            if re.search(pat, q):
                return ids
        return [1, 2, 3]
    if action == "cardsInfo": return [CARDS[c] for c in p["cards"] if c in CARDS]
    if action == "modelFieldNames": return ["Front", "Back"] if p["modelName"] == "Basic" else []
    if action == "canAddNotes": return [n["fields"]["Front"] != "猫" for n in p["notes"]]
    if action == "addNotes": return [100 + i for i, _ in enumerate(p["notes"])]
    if action == "notesInfo":
        return [{"noteId": n, "fields": {"Front": {"value": f"note {n}", "order": 0}, "Back": {"value": "b", "order": 1}}}
                for n in p["notes"]]
    return None
class H(BaseHTTPRequestHandler):
    def do_POST(self):
        req = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        log.write(json.dumps(req, ensure_ascii=False) + "\n"); log.flush()
        body = json.dumps({"result": result(req["action"], req.get("params") or {}), "error": None}).encode()
        self.send_response(200); self.send_header("Content-Type", "application/json"); self.end_headers()
        self.wfile.write(body)
    def log_message(self, *a): pass
HTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
PY
python3 "$tmp/fake.py" "$port" "$tmp/anki.log" &
fake_pid=$!
for _ in $(seq 50); do
  (exec 3<>"/dev/tcp/127.0.0.1/$port") 2>/dev/null && break
  sleep 0.1
done
export NIXBOOK_ANKI_URL="http://127.0.0.1:$port"

call() { python3 "$mcp" call anki "$1" 2>&1 || true; }
j() { python3 -c "import json,sys; d=json.loads(sys.stdin.read()); print($1)"; }
asked() { grep -c '"action": "'"$1"'"' "$tmp/anki.log" || true; }

out=$(call '{"action":"status"}')
check "status: open, the account, today, the top decks" "True me@example.com 12 Default,Japanese" \
  "$(j 'd["open"], d["ankiWeb"], d["reviewedToday"], ",".join(x["deck"] for x in d["decks"])' <<<"$out")"
check "decks: every deck with its counts" "Default,Japanese,Japanese::Kana 3" \
  "$(call '{"action":"decks"}' | j '",".join(x["deck"] for x in d), d[0]["due"]')"
out=$(call '{"action":"find","query":"猫","limit":2}')
check "find: cards as text (HTML and sounds out), limited" "3 2 猫 ねこ · cat (sound) review" \
  "$(j 'd["total"], len(d["cards"]), d["cards"][0]["front"], d["cards"][0]["back"], d["cards"][0]["state"]' <<<"$out")"
out=$(call '{"action":"progress","deck":"Japanese","days":3}')
check "progress: streak, per day, pass rate, mature and young" "3 3 0.667 1 2 1" \
  "$(j 'd["streakDays"], len(d["perDay"]), d["passRate"], d["cards"]["mature"], d["cards"]["young"], d["cards"]["dueToday"]' <<<"$out")"
out=$(call '{"action":"weak","deck":"Japanese"}')
check "weak: the cards failed most first" "2 犬 6" "$(j 'd["total"], d["cards"][0]["front"], d["cards"][0]["lapses"]' <<<"$out")"
out=$(call '{"action":"add","deck":"Japanese::DAI practice","notes":[{"front":"旅行","back":"りょこう · trip","tags":"travel"},{"front":"猫","back":"cat"}]}')
check "add: the new one added, the duplicate skipped" "1 1" "$(j 'd["added"], d["skipped"]' <<<"$out")"
check "add: its deck made, its tags kept with from-agent" "1 travel from-agent" \
  "$(asked createDeck) $(grep '"addNotes"' "$tmp/anki.log" | j '" ".join(d["params"]["notes"][0]["tags"])')"
check "update: the fields named" "Back" "$(call '{"action":"update","note":12,"back":"dog (いぬ)"}' | j '",".join(d["fields"])')"
check "tag, suspend, move" "1 1 1" "$(
  call '{"action":"tag","notes":[12],"add":"leech-fixed"}' >/dev/null
  call '{"action":"suspend","cards":[2]}' >/dev/null
  call '{"action":"move","cards":[3],"deck":"Japanese::Kana::Hard"}' >/dev/null
  echo "$(asked addTags) $(asked suspend) $(asked changeDeck)"
)"
echo deny >"$tmp/answer"
out=$(call '{"action":"delete","notes":[12,13]}')
check "delete: asked, a no deletes nothing" "0" "$(asked deleteNotes)"
echo allow >"$tmp/answer"
out=$(call '{"action":"delete","notes":[12,13]}')
check "delete: asked, a yes deletes" "2 1" "$(j 'd["deleted"]' <<<"$out") $(asked deleteNotes)"
check "study: Anki's review of the deck" "1" "$(
  call '{"action":"study","deck":"Japanese"}' >/dev/null
  asked guiDeckReview
)"
kill "$fake_pid"
wait "$fake_pid" 2>/dev/null || true
fake_pid=
check "Anki closed: said so, with what to do" "yes" "$(call '{"action":"status"}' | grep -q "Anki isn't open" && echo yes || echo no)"
exit $failed
