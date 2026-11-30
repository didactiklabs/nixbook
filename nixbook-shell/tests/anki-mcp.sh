#!/usr/bin/env bash
# desktop-mcp's `anki` tool (scripts/desktop-mcp/79-anki.py) against a fake
# AnkiConnect: status, decks, find, progress, weak, add (duplicates skipped,
# tags kept), update, tag, suspend, move, delete (asked first: no → nothing
# deleted), study, a deck's options (read by name; changed only when asked
# and allowed, a shared preset only with a scope), and Anki closed.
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
    if action in ("nixbookDeckOptions", "nixbookSetDeckOptions"):
        conf = {"id": 1, "name": "Default", "new": {"perDay": 20, "delays": [1.0, 10.0, 1440.0], "ints": [1, 4, 0],
                "initialFactor": 2500, "bury": False}, "rev": {"perDay": 200, "maxIvl": 36500, "bury": False},
                "lapse": {"delays": [10.0], "leechFails": 8, "leechAction": 1}, "desiredRetention": 0.9, "timer": 0}
        limits = {"newLimit": None, "reviewLimit": None, "desiredRetention": None}
        for path, v in (p.get("preset") or {}).items():
            node, parts = conf, path.split(".")
            for part in parts[:-1]:
                node = node[part]
            if isinstance(node, list): node[int(parts[-1])] = v
            else: node[parts[-1]] = v
        limits.update(p.get("deckLimits") or {})
        return {"deck": p["deck"], "preset": conf, "sharedWith": [] if p.get("ownPreset") else ["Japanese::Kana"],
                "deckLimits": limits, "fsrs": True}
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
out=$(call '{"action":"options","deck":"Japanese"}')
check "options: by name, steps as Anki writes them, the preset and who shares it" \
  "20 1m 10m 1d tag only 0.9 True Default Japanese::Kana None" \
  "$(j '*[d["options"][k] for k in ("newCardsPerDay", "learningSteps", "leechAction", "desiredRetention", "fsrs")], d["preset"], ",".join(d["presetSharedWith"]), d["options"]["thisDeckNewLimit"]' <<<"$out")"
out=$(call '{"action":"set_options","deck":"Japanese","options":{"newCardsPerDay":30}}')
check "set_options: a shared preset needs a scope, nothing changed" "yes 0" \
  "$(grep -q 'also used by Japanese::Kana' <<<"$out" && echo yes || echo no) $(asked nixbookSetDeckOptions)"
check "set_options: a value out of range refused" "yes" \
  "$(call '{"action":"set_options","deck":"Japanese","options":{"desiredRetention":2}}' | grep -q 'between 0.7 and 0.99' && echo yes || echo no)"
check "set_options: an unknown option refused" "yes" \
  "$(call '{"action":"set_options","deck":"Japanese","options":{"cheat":1}}' | grep -q 'not an Anki option' && echo yes || echo no)"
echo deny >"$tmp/answer"
call '{"action":"set_options","deck":"Japanese","scope":"deck","options":{"newCardsPerDay":30}}' >/dev/null
check "set_options: asked, a no changes nothing" "0" "$(asked nixbookSetDeckOptions)"
echo allow >"$tmp/answer"
out=$(call '{"action":"set_options","deck":"Japanese","scope":"deck","options":{"newCardsPerDay":30,"learningSteps":"1m 15m 2h 1d","thisDeckReviewLimit":100,"showAnswerTimer":true}}')
check "set_options: a yes changes it, in Anki's own form, on a copy for this deck" \
  '30 1m 15m 2h 1d 100 | {"new.perDay": 30, "new.delays": [1.0, 15.0, 120.0, 1440.0], "timer": 1} {"reviewLimit": 100} True' \
  "$(j '*[d["options"][k] for k in ("newCardsPerDay", "learningSteps", "thisDeckReviewLimit")],' <<<"$out") | $(grep '"nixbookSetDeckOptions"' "$tmp/anki.log" | j 'json.dumps(d["params"]["preset"]), json.dumps(d["params"]["deckLimits"]), d["params"]["ownPreset"]')"
kill "$fake_pid"
wait "$fake_pid" 2>/dev/null || true
fake_pid=
# Closed: the reads from the saved collection (a stand-in nixbook-anki-read),
# changes refused.
# shellcheck disable=SC2016 # the stand-in's own $1, written out
printf '#!/usr/bin/env bash\necho "$1 $2" >>"%s/read.log"\ncase $1 in status) echo %s ;; decks) echo %s ;; *) echo %s ;; esac\n' "$tmp" \
  "'{\"ok\": true, \"result\": {\"open\": false, \"snapshot\": true, \"reviewedToday\": 4, \"decks\": []}}'" \
  "'{\"ok\": true, \"result\": [{\"deck\": \"Japanese\", \"due\": 3}]}'" \
  "'{\"ok\": false, \"error\": \"no Anki collection yet\"}'" >"$tmp/bin/anki-read"
chmod +x "$tmp/bin/anki-read"
export NIXBOOK_ANKI_READ="$tmp/bin/anki-read"
out=$(call '{"action":"status"}')
check "Anki closed: status from the saved collection, said so" "False 4 yes" \
  "$(j 'd["open"], d["reviewedToday"], "last saved" in d["note"]' <<<"$out" | sed 's/True$/yes/')"
check "Anki closed: decks too" "Japanese" "$(call '{"action":"decks"}' | j 'd["decks"][0]["deck"]')"
check "Anki closed: the reader's error said" "yes" "$(call '{"action":"weak"}' | grep -q "no Anki collection yet" && echo yes || echo no)"
check "Anki closed: a change needs Anki open" "yes 0" \
  "$(call '{"action":"add","deck":"X","notes":[{"front":"a","back":"b"}]}' | grep -q "Anki isn't open" && echo yes || echo no) $(grep -c '^add' "$tmp/read.log" || true)"

# The evening nudge: cards due, none studied today, said once a day with the
# streak; not before 19:00, not with Anki off (stand-in reader: Anki closed).
printf '#!/usr/bin/env bash\necho %s\n' "'{\"ok\": true, \"result\": {\"reviewedToday\": 0, \"streakDays\": 5, \"cards\": {\"dueToday\": 7}}}'" >"$tmp/bin/anki-read"
mkdir -p "$XDG_CONFIG_HOME/nixbook-shell"
echo '{"anki": {"enable": true, "deck": "Japanese"}}' >"$XDG_CONFIG_HOME/nixbook-shell/config.json"
nudge=$(
  python3 - "$mcp" <<'PY'
import importlib.util, sys, time
spec = importlib.util.spec_from_file_location("dmcp", sys.argv[1])
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
cfg = m.load_config() if hasattr(m, "load_config") else {}
evening = time.mktime(time.strptime(time.strftime("%Y-%m-%d") + " 20:30", "%Y-%m-%d %H:%M"))
morning = evening - 12 * 3600
first = m.anki_nudge(cfg, {}, evening)
again = m.anki_nudge(cfg, {}, evening + 600)
early = m.anki_nudge(cfg, {}, morning)
print(first["action"], "|", first["item"]["text"])
print(again, early)
PY
)
check "nudge: said in the evening, with the streak" "notify | 7 Anki cards are due in Japanese and none studied today: your 5-day streak ends tonight. Shall I open Anki?" \
  "$(head -1 <<<"$nudge")"
check "nudge: once a day, not in the morning" "None None" "$(tail -1 <<<"$nudge")"
echo '{"anki": {"enable": false}}' >"$XDG_CONFIG_HOME/nixbook-shell/config.json"
check "nudge: nothing with Anki off" "None" "$(
  python3 - "$mcp" <<'PY'
import importlib.util, sys, time
spec = importlib.util.spec_from_file_location("dmcp", sys.argv[1])
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
print(m.anki_nudge({}, {}, time.mktime(time.strptime(time.strftime("%Y-%m-%d") + " 21:00", "%Y-%m-%d %H:%M")) + 86400))
PY
)"

# The weekly report's Anki line.
printf '#!/usr/bin/env bash\necho %s\n' "'{\"ok\": true, \"result\": {\"perDay\": [[\"d1\", 30], [\"d2\", 0], [\"d3\", 12]], \"streakDays\": 3, \"passRate\": 0.874}}'" >"$tmp/bin/anki-read"
echo '{"anki": {"enable": true}}' >"$XDG_CONFIG_HOME/nixbook-shell/config.json"
check "weekly report: the week in Anki" "Anki: 42 reviews over 2 days, a 3-day streak, 87% passed." "$(
  python3 - "$mcp" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("dmcp", sys.argv[1])
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)
print(m.anki_week_line())
PY
)"
exit $failed
