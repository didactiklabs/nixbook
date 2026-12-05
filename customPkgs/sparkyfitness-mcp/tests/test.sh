#!/usr/bin/env bash
# sparkyfitness-mcp against a fake SparkyFitness (tests/fake-sparkyfitness.py):
# the relayed MCP server, where the key comes from, the credentials helper and
# what the widgets read and log. Never a real server or a real keyring:
# secret-tool is a stub, HOME and XDG_* are scratch directories.
#
#   bash customPkgs/sparkyfitness-mcp/tests/test.sh            the source
#   SPARKYFITNESS_MCP=/nix/store/…/bin/sparkyfitness-mcp bash … an installed copy
# Needs python3 and jq.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tmp="$(mktemp -d)"
fake_pid=""
cleanup() {
  [ -n "$fake_pid" ] && kill "$fake_pid" 2>/dev/null || true
  rm -rf "$tmp"
}
trap cleanup EXIT

if [ -n "${SPARKYFITNESS_MCP:-}" ]; then
  sf=("$SPARKYFITNESS_MCP")
else
  sf=(python3 "$here/../server.py")
fi

fails=0
pass() { echo "ok   - $1"; }
fail() {
  echo "FAIL - $1" >&2
  [ -n "${2:-}" ] && printf '       %s\n' "$2" | head -c 2000 >&2 && echo >&2
  fails=$((fails + 1))
}
expect_eq() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "expected: $3 / got: $2"; fi; }
expect_match() { if printf '%s' "$3" | grep -Eq -- "$2"; then pass "$1"; else fail "$1" "no match for /$2/ in: $3"; fi; }
expect_no() { if printf '%s' "$3" | grep -Fq -- "$2"; then fail "$1" "unexpected '$2' in: $3"; else pass "$1"; fi; }

# -- the environment: scratch home, a stub keyring ------------------------
export HOME="$tmp/home" XDG_CONFIG_HOME="$tmp/home/.config" XDG_STATE_HOME="$tmp/home/.local/state"
export XDG_CACHE_HOME="$tmp/home/.cache" XDG_RUNTIME_DIR="$tmp/run"
mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$XDG_RUNTIME_DIR" "$tmp/bin"
unset DBUS_SESSION_BUS_ADDRESS SPARKYFITNESS_API_KEY SPARKYFITNESS_API_KEY_FILE SPARKYFITNESS_URL
export STUB_DIR="$tmp/stub"
mkdir -p "$STUB_DIR"
bash_path=$(command -v bash)
{
  echo "#!$bash_path"
  cat
} >"$tmp/bin/secret-tool" <<'EOF'
echo "$*" >>"$STUB_DIR/secret-tool.log"
case "$1" in
  lookup) [ -f "$STUB_DIR/keyring" ] && cat "$STUB_DIR/keyring" ;;
  store) cat >"$STUB_DIR/keyring" ;;
  clear) rm -f "$STUB_DIR/keyring" ;;
esac
EOF
chmod +x "$tmp/bin/secret-tool"
export PATH="$tmp/bin:$PATH"

log="$tmp/requests.log"
: >"$log"
python3 "$here/fake-sparkyfitness.py" "$tmp/port" "$log" &
fake_pid=$!
for _ in $(seq 50); do
  [ -s "$tmp/port" ] && break
  sleep 0.1
done
url="http://127.0.0.1:$(cat "$tmp/port")"
key=$(printf 'k%.0s' $(seq 64))
rokey=$(printf 'r%.0s' $(seq 64))

# -- not set up -------------------------------------------------------------
out=$("${sf[@]}" configured || true)
expect_eq "not configured without a key" "$(jq -r .configured <<<"$out")" "false"
rpc=$(printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}' \
  '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' \
  '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"sparkyfitness_status","arguments":{}}}' | "${sf[@]}")
expect_eq "initialize answers" "$(jq -rs '.[0].result.serverInfo.name' <<<"$rpc")" "sparkyfitness-mcp"
expect_eq "not set up: only the status tool" "$(jq -rs '[.[1].result.tools[].name] | join(",")' <<<"$rpc")" "sparkyfitness_status"
expect_match "the status tool says how to set it up" "Settings > Apps & accounts" "$(jq -rs '.[2].result.content[0].text' <<<"$rpc")"

# -- credentials ---------------------------------------------------------
out=$(printf 'wrong\n' | "${sf[@]}" credentials save "$url" || true)
expect_match "a refused key is said" "refused the API key \(HTTP 401\)" "$out"
expect_eq "a refused key isn't kept" "$([ -f "$STUB_DIR/keyring" ] && echo kept || echo no)" "no"
out=$(printf '%s\n' "$key" | "${sf[@]}" credentials save "$url/api/")
expect_eq "save: checked" "$(jq -r '.tools' <<<"$out")" "3"
expect_eq "save: the URL without /api" "$(jq -r '.url' <<<"$out")" "$url"
expect_eq "save: a full-access key" "$(jq -r '.readOnly' <<<"$out")" "false"
expect_eq "save: the key in the keyring" "$(cat "$STUB_DIR/keyring")" "$key"
expect_no "the key is never printed" "$key" "$out"
expect_eq "configured now" "$("${sf[@]}" configured | jq -r .configured)" "true"
out=$(printf '%s\n' "$rokey" | "${sf[@]}" credentials test "$url")
expect_eq "test: a read-only key is seen as such" "$(jq -r '.readOnly' <<<"$out")" "true"
expect_eq "test doesn't replace the saved key" "$(cat "$STUB_DIR/keyring")" "$key"
expect_eq "the keys went as bearers, nothing else" "$(jq -r .auth "$log" | sort -u | cut -c1-11 | tr '\n' ' ')" \
  "Bearer kkkk Bearer rrrr Bearer wron "

# -- the relayed MCP server ------------------------------------------------
rpc=$(printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}' \
  '{"jsonrpc":"2.0","method":"notifications/initialized"}' \
  '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' \
  '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"sparky_get_day_status","arguments":{"date":"2026-12-05"}}}' \
  '{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"sparky_nothing","arguments":{}}}' | "${sf[@]}")
expect_eq "a notification gets no answer" "$(jq -s length <<<"$rpc")" "4"
expect_eq "the server's tools, relayed" "$(jq -rs '[.[1].result.tools[].name] | join(",")' <<<"$rpc")" \
  "sparky_get_day_status,sparky_manage_exercise,sparky_manage_food"
expect_eq "a call relayed (an SSE answer read)" "$(jq -rs '.[2].result.content[0].text' <<<"$rpc")" "925 of 2200 kcal"
expect_eq "its arguments reached the server" "$(grep sparky_get_day_status "$log" | tail -1 | jq -r .body.params.arguments.date)" "2026-12-05"
expect_eq "the server's error stays an error" "$(jq -rs '.[3].result.isError' <<<"$rpc")" "true"

# Unreachable: the tools it had last time, plus the status tool.
rpc=$(printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"tools/list"}' | SPARKYFITNESS_URL="http://127.0.0.1:9" "${sf[@]}")
expect_eq "another server: no cached tools" "$(jq -r '[.result.tools[].name] | join(",")' <<<"$rpc")" "sparkyfitness_status"

# -- what the widgets read ---------------------------------------------------
out=$("${sf[@]}" summary)
expect_eq "summary: ok" "$(jq -r .ok <<<"$out")" "true"
expect_eq "calories eaten and the goal" "$(jq -c '.nutrition.calories | [.eaten, .goal, .remaining]' <<<"$out")" "[925,2700,1775]"
expect_eq "macros from the entries (per serving × quantity)" \
  "$(jq -c '.nutrition | [.protein.eaten, .protein.goal, .carbs.eaten, .fat.eaten]' <<<"$out")" "[86,150,92,20]"
expect_eq "water" "$(jq -c '.nutrition.water | [.ml, .goal]' <<<"$out")" "[750,2500]"
expect_eq "meals" "$(jq -c '[.nutrition.meals[] | .name] | sort' <<<"$out")" '["Breakfast","Lunch"]'
expect_eq "today's workout (device burn left out)" \
  "$(jq -c '.activity.today | [.minutes, .calories, (.sessions | length), .sessions[0].sets]' <<<"$out")" "[60,200,1,7]"
expect_eq "this week" "$(jq -c '.activity.week | [.minutes, .sessions, .days]' <<<"$out")" "[110,3,3]"
expect_eq "the streak" "$(jq -r .activity.streak <<<"$out")" "3"
expect_eq "84 days for the heatmaps" "$(jq -r '.days | length' <<<"$out")" "84"
expect_eq "10 days ago is in, 120 days ago isn't" "$(jq -r '[.days[] | select(.minutes > 0)] | length' <<<"$out")" "4"
expect_eq "no calorie history asked for" "$(grep -c daily-summary/range "$log" || true)" "0"
expect_eq "summary of another day" "$("${sf[@]}" summary 2026-01-31 | jq -r '.days[-1].date')" "2026-01-31"

# The history is read whole once an hour, the newest sessions in between,
# with the same totals.
first=$("${sf[@]}" summary | jq -c '[.activity.week, .activity.streak, ([.days[] | select(.minutes > 0)] | length)]')
before=$(grep -c '"pageSize": "100"' "$log" || true)
again=$("${sf[@]}" summary | jq -c '[.activity.week, .activity.streak, ([.days[] | select(.minutes > 0)] | length)]')
expect_eq "summary again: the same totals" "$again" "$first"
expect_eq "summary again: no whole history read" "$(grep -c '"pageSize": "100"' "$log" || true)" "$before"
expect_eq "summary again: the newest sessions read" "$(grep '/v2/exercise-entries/history' "$log" | tail -1 | jq -r '.query.pageSize')" "30"
expect_eq "the cache holds totals, nothing more" "$(jq -c '.days | [.[] | keys] | unique' "$XDG_RUNTIME_DIR/sparkyfitness-mcp/history.json")" '[["calories","minutes","sessions"]]'
expect_eq "the cache is the user's only" "$(stat -c %a "$XDG_RUNTIME_DIR/sparkyfitness-mcp/history.json")" "600"
jq '.full = 0' "$XDG_RUNTIME_DIR/sparkyfitness-mcp/history.json" >"$tmp/h.json" && mv "$tmp/h.json" "$XDG_RUNTIME_DIR/sparkyfitness-mcp/history.json"
"${sf[@]}" summary >/dev/null
expect_eq "an hour later: the whole history again" "$(grep -c '"pageSize": "100"' "$log")" "$((before + 1))"

# The tool list: fetched once, then from the cache for the hour.
lists=$(grep -c '"method": "tools/list"' "$log")
printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"tools/list"}' | "${sf[@]}" >/dev/null
expect_eq "tool list within the hour: no request" "$(grep -c '"method": "tools/list"' "$log")" "$lists"
out=$(printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"tools/list"}' | SPARKYFITNESS_API_KEY="$rokey" "${sf[@]}")
expect_eq "another key: its own list" "$(jq -r '[.result.tools[].name] | join(",")' <<<"$out")" "sparky_get_day_status"

# -- water, from the Nutrition widget ---------------------------------------------
out=$("${sf[@]}" water 250)
expect_eq "water: added" "$(jq -c '[.ok, .ml]' <<<"$out")" "[true,250.0]"
expect_eq "water: through the server's log_water, for today" \
  "$(grep log_water "$log" | tail -1 | jq -c '.body.params.arguments | [.amount_ml, .entry_date]')" "[250.0,\"$(date +%F)\"]"
"${sf[@]}" water 500 --date 2026-12-01 >/dev/null
expect_eq "water: another day" "$(grep log_water "$log" | tail -1 | jq -r '.body.params.arguments.entry_date')" "2026-12-01"
out=$("${sf[@]}" water 0 || true)
expect_match "water: 0 refused" "1 to 5000 ml" "$(jq -r .error <<<"$out")"
before=$(grep -c log_water "$log")
"${sf[@]}" water 9000 >/dev/null || true
expect_eq "water: too much refused, nothing sent" "$(grep -c log_water "$log")" "$before"
out=$(SPARKYFITNESS_API_KEY="$rokey" "${sf[@]}" water 250 || true)
expect_match "water: a read-only key's refusal is said" "READ_ONLY_API_KEY" "$(jq -r .error <<<"$out")"

# -- one of the server's tools from the command line ------------------------
out=$("${sf[@]}" call sparky_manage_food '{"action":"log_water","amount_ml":250,"entry_date":"2026-12-01"}')
expect_match "call: the tool's answer" "Logged 250" "$(jq -r '.content[0].text' <<<"$out")"
out=$(SPARKYFITNESS_API_KEY="$rokey" "${sf[@]}" call sparky_manage_food '{"action":"log_water","amount_ml":250}' || true)
expect_eq "call: a read-only key's refusal is a failure" "$(jq -r .ok <<<"$out")" "false"
expect_match "call: and says why" "READ_ONLY_API_KEY" "$(jq -r '.content[0].text' <<<"$out")"

# -- forget ------------------------------------------------------------------
out=$("${sf[@]}" credentials forget)
expect_eq "forgotten" "$(jq -c '[.has_key, .url]' <<<"$out")" "[false,null]"
out=$(SPARKYFITNESS_URL="$url" "${sf[@]}" summary || true)
expect_match "without a key: how to set it up" "isn't set up" "$out"

if [ "$fails" -gt 0 ]; then
  echo "$fails failed" >&2
  exit 1
fi
echo "all passed"
