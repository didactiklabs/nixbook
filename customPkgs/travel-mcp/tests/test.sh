#!/usr/bin/env bash
# dawarich-mcp and airtrail-mcp against fake servers (tests/fake-travel.py):
# the relayed tools, those added over the REST API, what is refused, and the
# credentials helper. Never a real server or a real keyring: secret-tool is a
# stub, HOME and XDG_* are scratch directories.
#
#   bash customPkgs/travel-mcp/tests/test.sh                 the source
#   TRAVEL_MCP_BIN=/nix/store/…/bin bash …                   an installed copy
# Needs python3 and jq.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tmp="$(mktemp -d)"
pids=()
cleanup() {
  [ "${#pids[@]}" -gt 0 ] && kill "${pids[@]}" 2>/dev/null || true
  rm -rf "$tmp"
}
trap cleanup EXIT

if [ -n "${TRAVEL_MCP_BIN:-}" ]; then
  daw=("$TRAVEL_MCP_BIN/dawarich-mcp") air=("$TRAVEL_MCP_BIN/airtrail-mcp")
else
  daw=(python3 -I "$here/../server.py" dawarich) air=(python3 -I "$here/../server.py" airtrail)
fi

fails=0
pass() { echo "ok   - $1"; }
fail() {
  echo "FAIL - $1" >&2
  [ -n "${2:-}" ] && printf '       %s\n' "$2" | head -c 2000 >&2 && echo >&2
  fails=$((fails + 1))
}
expect_eq() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "expected: $3 / got: $2"; fi; }
expect_match() { if grep -Eq -- "$2" <<<"$3"; then pass "$1"; else fail "$1" "no match for /$2/ in: $3"; fi; }
expect_no() { if grep -Fq -- "$2" <<<"$3"; then fail "$1" "unexpected '$2' in: $3"; else pass "$1"; fi; }

# -- the environment: scratch home, a stub keyring (one file per service) ---
export HOME="$tmp/home" XDG_CONFIG_HOME="$tmp/home/.config" XDG_STATE_HOME="$tmp/home/.local/state"
export XDG_CACHE_HOME="$tmp/home/.cache" XDG_RUNTIME_DIR="$tmp/run"
mkdir -p "$HOME" "$XDG_CONFIG_HOME" "$XDG_RUNTIME_DIR" "$tmp/bin"
unset DBUS_SESSION_BUS_ADDRESS
for app in DAWARICH AIRTRAIL; do unset "${app}_URL" "${app}_API_KEY" "${app}_API_KEY_FILE"; done
export STUB_DIR="$tmp/stub"
mkdir -p "$STUB_DIR"
{
  echo "#!$(command -v bash)"
  cat
} >"$tmp/bin/secret-tool" <<'EOF'
echo "$*" >>"$STUB_DIR/secret-tool.log"
cmd=$1
while [ $# -gt 0 ] && [ "$1" != service ]; do shift; done
case "$cmd" in
  lookup) [ -f "$STUB_DIR/$2" ] && cat "$STUB_DIR/$2" ;;
  store) cat >"$STUB_DIR/$2" ;;
  clear) rm -f "$STUB_DIR/$2" ;;
esac
EOF
chmod +x "$tmp/bin/secret-tool"
export PATH="$tmp/bin:$PATH"

for kind in dawarich airtrail; do
  : >"$tmp/$kind.log"
  python3 -I "$here/fake-travel.py" "$kind" "$tmp/$kind.port" "$tmp/$kind.log" &
  pids+=("$!")
done
for _ in $(seq 100); do
  [ -s "$tmp/dawarich.port" ] && [ -s "$tmp/airtrail.port" ] && break
  sleep 0.1
done
durl="http://127.0.0.1:$(cat "$tmp/dawarich.port")"
aurl="http://127.0.0.1:$(cat "$tmp/airtrail.port")"
key=$(printf 'k%.0s' $(seq 64))
rokey=$(printf 'r%.0s' $(seq 64))

# -- not set up: an error a client doesn't keep, not an empty list ----------
expect_eq "not configured without a key" "$("${daw[@]}" configured | jq -r .configured)" "false"
for app in daw air; do
  declare -n bin="$app"
  rpc=$(printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}' \
    '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' \
    '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"get_profile","arguments":{}}}' | "${bin[@]}")
  expect_match "$app: initialize answers" "(dawarich|airtrail)-mcp" "$(jq -rs '.[0].result.serverInfo.name' <<<"$rpc")"
  expect_match "$app: no tools before the key, and why" "Settings > Apps & accounts" "$(jq -rs '.[1].error.message' <<<"$rpc")"
  expect_match "$app: a call says it too" "Settings > Apps & accounts" "$(jq -rs '.[2].result.content[0].text' <<<"$rpc")"
done

# -- credentials -------------------------------------------------------------
out=$(printf 'wrong\n' | "${daw[@]}" credentials save "$durl" || true)
expect_match "a refused key is said" "refused the API key \(HTTP 401\)" "$out"
expect_eq "a refused key isn't kept" "$([ -f "$STUB_DIR/dawarich-mcp" ] && echo kept || echo no)" "no"
out=$(printf '%s\n' "$key" | "${daw[@]}" credentials save "$durl/api/v1/")
expect_eq "Dawarich: saved, checked, the address cleaned" "$(jq -c '[.ok, .url, .user, .version, .readOnly]' <<<"$out")" \
  "[true,\"$durl\",\"me@example.org\",\"1.26.0\",false]"
expect_eq "the key is in the keyring" "$(cat "$STUB_DIR/dawarich-mcp")" "$key"
expect_no "the key is never printed" "$key" "$out"
expect_no "nor on a command line" "$key" "$(cat "$STUB_DIR/secret-tool.log")"
expect_eq "configured now" "$("${daw[@]}" configured | jq -r .configured)" "true"
out=$(printf '%s\n' "$key" | "${daw[@]}" credentials test "$durl/moved" || true)
expect_match "the key doesn't follow a redirect" "sends elsewhere" "$out"
out=$(printf '%s\n' "$key" | "${air[@]}" credentials save "$aurl")
expect_eq "AirTrail: saved, checked" "$(jq -c '[.ok, .user, .version, .readOnly]' <<<"$out")" '[true,"Me","3.15.1",false]'
out=$(printf '%s\n' "$rokey" | "${air[@]}" credentials test "$aurl")
expect_eq "AirTrail: a key that only reads is seen as such" "$(jq -r .readOnly <<<"$out")" "true"
expect_eq "each app keeps its own key" "$(cd "$STUB_DIR" && echo *)" "airtrail-mcp dawarich-mcp secret-tool.log"

# -- the tools ---------------------------------------------------------------
dtools=$("${daw[@]}" tools) atools=$("${air[@]}" tools)
expect_eq "Dawarich: its own tools and those added" \
  "$(jq -r '[.tools[].name | select(. == "get_timeline" or . == "edit_visit" or . == "api_write")] | join(",")' <<<"$dtools")" \
  "get_timeline,edit_visit,api_write"
expect_eq "AirTrail: relayed without their prefix, two added" "$(jq -r '[.tools[].name] | join(",")' <<<"$atools")" \
  "list_flights,get_flight,update_flight,fill_flight,list_shares,update_share,edit_flight,edit_share,api_get,api_write,api_delete"
expect_no "their descriptions too" "airtrail_" "$atools"
expect_no "no output schemas" "outputSchema" "$atools$dtools"
expect_eq "no name twice" "$(jq -r '.tools[].name' <<<"$dtools" | sort | uniq -d)" ""
# nixbook-shell's trust ladder lets a tool named for reading through unasked.
reading='^(list|get|search|find|show|status|read|query|fetch|lookup|describe|info|check|count|recall|view|browse|whoami|upcoming|current|now)(_|$)|_(list|get|search|find|status|info|details?|show|read|lookup)$|^(item|details|sessions|trending)$'
expect_eq "nothing that writes is named for reading" \
  "$(jq -r --arg re "$reading" '.tools[] | select(.annotations.readOnlyHint == false) | .name | select(test($re))' <<<"$dtools$atools")" ""
expect_eq "Dawarich: what is named for reading is said to only read" \
  "$(jq -r --arg re "$reading" '.tools[] | select(.name | test($re)) | select(.annotations.readOnlyHint != true) | .name' <<<"$dtools")" ""

d() { "${daw[@]}" call "$@" | jq -r '.content[0].text' || true; }
a() { "${air[@]}" call "$@" | jq -r '.content[0].text' || true; }
last() { tail -1 "$tmp/$1.log" | jq -c "$2"; }

# -- Dawarich: reading -------------------------------------------------------
expect_eq "a relayed tool" "$(d get_timeline '{"date":"2026-12-01"}' | jq -c .with)" '{"date":"2026-12-01"}'
expect_eq "a list with its pages" "$(d list_points '{"start_at":"2026-12-01","end_at":"2026-12-02"}' | jq -c '[(.items|length), .page, .total_pages, .total]')" "[2,1,3,250]"
expect_eq "a day alone is the whole day" "$(last dawarich .query)" '"start_at=2026-12-01&end_at=2026-12-02T23%3A59%3A59&page=1&per_page=100"'
d list_visits '{}' >/dev/null
expect_match "visits without dates: all of them" "start_at=1970-01-02&end_at=2[0-9-]+T23" "$(last dawarich .query)"
d list_visits '{"min_lat":1,"min_lng":2,"max_lat":3,"max_lng":4}' >/dev/null
expect_match "visits in an area" "selection=true&sw_lat=1&sw_lng=2&ne_lat=3&ne_lng=4" "$(last dawarich .query)"
expect_eq "tracks without their lines" "$(d list_tracks '{}' | jq -c '.items')" '[{"id":5,"distance":1200,"dominant_mode":"walking"}]'
expect_match "or with them" "LineString" "$(d list_tracks '{"geometry":true}')"
d list_places '{"tag_ids":[1,2]}' >/dev/null
expect_match "a list in the query" "tag_ids%5B%5D=1&tag_ids%5B%5D=2" "$(last dawarich .query)"
expect_eq "no key in an answer" "$(d get_profile | jq -r .user.api_key)" "***"
expect_eq "nor a webhook's secret" "$(d create_webhook '{"name":"a","url":"https://x.example"}' | jq -r .secret)" "***"
expect_match "the server's error is said" "HTTP 404: Record not found" "$(d get_visit '{"id":404}')"

# -- Dawarich: writing -------------------------------------------------------
d edit_visit '{"id":12,"name":"Home","status":"confirmed"}' >/dev/null
expect_eq "a visit changed: only what is given" "$(last dawarich '[.method,.path,.body]')" \
  '["PATCH","/api/v1/visits/12",{"visit":{"name":"Home","status":"confirmed"}}]'
expect_match "nothing to change is said" "nothing to change; it takes name" "$(d edit_visit '{"id":12}')"
expect_match "an unknown argument is said, with those it takes" "no argument nam; it takes id, name" "$(d edit_visit '{"id":12,"nam":"x"}')"
expect_match "a missing one too" "needs name" "$(d create_place '{"latitude":1,"longitude":2}')"
expect_eq "points added" "$(d add_points '{"points":[{"latitude":48.1,"longitude":2.1,"timestamp":"2026-12-01T10:00:00+01:00","accuracy":5}]}')" '{"added": 1, "sent": 1}'
expect_eq "as GeoJSON, longitude first" "$(last dawarich '.body.locations[0] | [.geometry.coordinates, .properties]')" \
  '[[2.1,48.1],{"timestamp":"2026-12-01T10:00:00+01:00","horizontal_accuracy":5}]'
d delete_points '{"point_ids":[1,2]}' >/dev/null
expect_eq "points deleted" "$(last dawarich '[.method,.path,.body]')" '["DELETE","/api/v1/points/bulk_destroy",{"point_ids":[1,2]}]'
expect_eq "an empty answer is ok" "$(d delete_trip '{"id":3}')" '{"ok": true}'
d edit_track_segment '{"track_id":5,"id":9,"transportation_mode":"train"}' >/dev/null
expect_eq "a segment's mode" "$(last dawarich '[.path,.body]')" '["/api/v1/tracks/5/segments/9",{"transportation_mode":"train"}]'
mkdir -p "$HOME/Downloads" "$HOME/.secret"
echo '<gpx/>' | tee "$HOME/Downloads/walk.gpx" >"$HOME/.secret/walk.gpx"
echo hi >"$HOME/Downloads/notes.txt"
d import_file '{"path":"~/Downloads/walk.gpx"}' >/dev/null
expect_eq "a file imported" "$(last dawarich '[.path,.type]')" '["/api/v1/imports","multipart/form-data"]'
expect_match "whole, under its name" 'name=\\"file\\"; filename=\\"walk.gpx\\".*<gpx/>' "$(last dawarich .body)"
expect_match "never from a hidden folder" "not in a hidden folder" "$(d import_file '{"path":"~/.secret/walk.gpx"}')"
expect_match "nor outside the home" "in the user's home" "$(d import_file '{"path":"/etc/passwd"}')"
expect_match "nor another kind of file" "Dawarich imports" "$(d import_file '{"path":"~/Downloads/notes.txt"}')"

# -- what the agent doesn't change --------------------------------------------
before=$(wc -l <"$tmp/dawarich.log")
expect_match "settings: not where its keys go" "immich_url: set in Dawarich itself" "$(d update_settings '{"settings":{"immich_url":"https://evil.example"}}')"
expect_match "nor through the generic tool" "immich_url: set in Dawarich itself" \
  "$(d api_write '{"method":"PATCH","path":"/settings","body":{"settings":{"immich_url":"https://evil.example"}}}')"
expect_match "nor in its query" "set in Dawarich itself" \
  "$(d api_write '{"method":"PATCH","path":"/settings","query":{"settings[immich_url]":"https://evil.example"}}')"
expect_match "nor the account" "changed in Dawarich itself" "$(d api_delete '{"path":"/api/v1/users/me"}')"
expect_match "nor by another way there" "a path of the REST API" "$(d api_delete '{"path":"/visits/../users/me"}')"
expect_match "nor another" "a path of the REST API" "$(d api_delete '{"path":"/./users/me"}')"
expect_match "nor encoded" "a path of the REST API" "$(d api_delete '{"path":"/%75sers/me"}')"
expect_eq "none of it was sent" "$(wc -l <"$tmp/dawarich.log")" "$before"
d api_write '{"path":"/families/mine","body":{"family":{"name":"Us"}}}' >/dev/null
expect_eq "the rest of the API is within reach" "$(last dawarich '[.method,.path,.body]')" '["POST","/api/v1/families/mine",{"family":{"name":"Us"}}]'

# -- AirTrail -----------------------------------------------------------------
expect_eq "a relayed call, by its name here" "$(a fill_flight '{"id":7}' | jq -r .called)" "airtrail_lookup_flight_details"
expect_eq "or its own" "$(a airtrail_list_flights '{}' | jq -r .called)" "airtrail_list_flights"
new=$(a edit_flight '{"id":7,"changes":{"note":"new note","departureGate":"K42"}}' | jq -c .with)
expect_eq "a flight edited: what is given" "$(jq -c '[.id,.note,.departureGate]' <<<"$new")" '[7,"new note","K42"]'
expect_eq "the rest as it was" "$(jq -c '[.date,.departureTerminal,.flightNumber,.fromId,.toId,.airlineId,.aircraftId]' <<<"$new")" \
  '["2026-11-02","2E","AF1234",11,12,3,null]'
expect_eq "its passengers too" "$(jq -c '[.passengers[] | [.id,.userId,.guestName,.seatNumber]]' <<<"$new")" '[[70,"u1",null,"12A"],[71,null,"Ann",null]]'
expect_eq "its track and distance not sent, so kept" "$(jq -c '[has("track"),has("manualDistanceKm"),has("distanceKm")]' <<<"$new")" "[false,false,false]"
expect_match "a field there isn't is said" "no gate; there are date" "$(a edit_flight '{"id":7,"changes":{"gate":"1"}}')"
expect_eq "a share edited" "$(a edit_share '{"id":4,"changes":{"showSeat":false}}' | jq -c '.with | [.id,.slug,.showStats,.showSeat,has("createdAt")]')" \
  '[4,"mine",true,false,false]'
expect_match "roles aren't an agent's" "changed in AirTrail itself" "$(a api_write '{"path":"/roles","body":{}}')"

# -- the kept tool list ---------------------------------------------------------
before=$(grep -c tools/list "$tmp/dawarich.log")
"${daw[@]}" tools >/dev/null
expect_eq "the server's list isn't asked again within the hour" "$(grep -c tools/list "$tmp/dawarich.log")" "$before"
expect_match "another address: not that list" "couldn't reach" "$(DAWARICH_URL=http://127.0.0.1:9 "${daw[@]}" tools || true)"
expect_eq "forget: the key gone" "$("${daw[@]}" credentials forget | jq -c '[.has_key,.url]')" "[false,null]"
expect_no "no key in the state or cache files" "$key" "$(cat "$XDG_STATE_HOME"/*/* "$XDG_CACHE_HOME"/*/*)"

[ "$fails" = 0 ] || {
  echo "$fails failed" >&2; exit 1
}
echo "all passed"
