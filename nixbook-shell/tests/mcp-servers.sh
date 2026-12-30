#!/usr/bin/env bash
# nixbook-mcp (scripts/mcp-servers.py) against fake servers (fake-mcp.py): what
# can be pasted, the browser sign-in, its renewal by several relays at once,
# keys, and that no secret leaves the keyring. Never a real server, browser or
# keyring: HOME and XDG_* are scratch directories, secret-tool and the browser
# stubs.
#
#   bash nixbook-shell/tests/mcp-servers.sh                       the source
#   NIXBOOK_MCP=/nix/store/…/bin/nixbook-mcp bash …               an installed copy
# Needs python3, curl and jq.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
tmp="$(mktemp -d)"
pid=""
cleanup() {
  [ -n "$pid" ] && kill "$pid" 2>/dev/null || true
  rm -rf "$tmp"
}
trap cleanup EXIT
if [ -n "${NIXBOOK_MCP:-}" ]; then mcp=("$NIXBOOK_MCP"); else mcp=(python3 -I "$here/../scripts/mcp-servers.py"); fi

fails=0
pass() { echo "ok   - $1"; }
fail() {
  echo "FAIL - $1" >&2
  [ -n "${2:-}" ] && printf '       %s\n' "$2" | head -c 2000 >&2 && echo >&2
  fails=$((fails + 1))
}
expect_eq() { if [ "$2" = "$3" ]; then pass "$1"; else fail "$1" "expected: $3 / got: $2"; fi; }
expect_match() { if grep -Eq -- "$2" <<<"$3"; then pass "$1"; else fail "$1" "no match for /$2/ in: $3"; fi; }

export HOME="$tmp/home" XDG_CONFIG_HOME="$tmp/home/.config" XDG_STATE_HOME="$tmp/home/.local/state"
export XDG_RUNTIME_DIR="$tmp/run" STUB_DIR="$tmp/stub"
unset DBUS_SESSION_BUS_ADDRESS CLAUDECODE CLAUDE_CODE_ENTRYPOINT http_proxy https_proxy
mkdir -p "$HOME" "$XDG_CONFIG_HOME/nixbook-shell" "$XDG_RUNTIME_DIR" "$STUB_DIR" "$tmp/bin"
{
  echo "#!$(command -v bash)"
  cat
} >"$tmp/bin/secret-tool" <<'EOF'
echo "$*" >>"$STUB_DIR/log"
cmd=$1 name=${!#}
case "$cmd" in
  lookup) [ -f "$STUB_DIR/s-$name" ] && cat "$STUB_DIR/s-$name" ;;
  # In one go, as the keyring does: other relays read it meanwhile.
  store) cat >"$STUB_DIR/new.$$" && mv "$STUB_DIR/new.$$" "$STUB_DIR/s-$name" ;;
  clear) rm -f "$STUB_DIR/s-$name" ;;
esac
EOF
chmod +x "$tmp/bin/secret-tool"
export NIXBOOK_MCP_SECRET_TOOL="$tmp/bin/secret-tool" NIXBOOK_MCP_LOGIN_TIMEOUT=20
NIXBOOK_MCP_CALLBACK_PORT=$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
export NIXBOOK_MCP_CALLBACK_PORT
echo '{"mcpServers": {"nixos": {"command": "x"}}}' >"$XDG_CONFIG_HOME/nixbook-shell/assistant-mcp.json"
store="$XDG_STATE_HOME/nixbook-shell/mcp-servers.json"

touch "$tmp/log"
python3 -I "$here/fake-mcp.py" "$tmp/url" "$tmp/log" &
pid=$!
for _ in $(seq 100); do
  [ -f "$tmp/url" ] && break
  sleep 0.05
done
base=$(cat "$tmp/url")
control() { curl -sS -X POST "$base/control" -d "$1" >/dev/null; }
add() { jq -n --arg t "$1" --arg n "${2:-}" '{text: $t, name: $n}' | "${mcp[@]}" add || true; }
# A sign-in whose "browser" is curl, following the page back to the callback.
login() { # NAME [STDIN]
  local line
  printf '%s' "${2:-}" | "${mcp[@]}" login "$1" --no-open | while IFS= read -r line; do
    if jq -e 'has("url")' <<<"$line" >/dev/null; then
      curl -sSL "$(jq -r .url <<<"$line")" >"$tmp/page"
    else
      printf '%s\n' "$line"
    fi
  done || true
}
call() { # NAME: initialize, then a tool, as a client does
  printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"t","version":"1"}}}' \
    '{"jsonrpc":"2.0","method":"notifications/initialized"}' \
    '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"get_page","arguments":{}}}' |
    "${mcp[@]}" serve "$1" 2>&1 | jq -rs 'map(select(.id == 2))[0] | .result.content[0].text // .error.message // "nothing"' || true
}
state() { jq -r --arg n "$1" '.servers[$n].state' "$store"; }

# -- what can be pasted -----------------------------------------------------
parsed() { # TEXT -> name kind url|command args [needs] {secrets}
  python3 -I - "$here/../scripts/mcp-servers.py" "$1" <<'EOF'
import json, sys
from importlib.machinery import SourceFileLoader
sys.dont_write_bytecode = True
m = SourceFileLoader("m", sys.argv[1]).load_module()
try:
    for name, e, kept in m.parse(sys.argv[2]):
        print(m.name_from(name), e["kind"], e.get("url") or " ".join([e["command"], *e["args"]]),
              json.dumps(e.get("needs", [])), json.dumps(next(iter(kept.values()))))
except m.McpError as err:
    print("error:", err)
EOF
}
expect_eq "an address" "$(parsed ' https://mcp.notion.com/mcp ')" 'notion http https://mcp.notion.com/mcp [] {}'
expect_eq "an address without its scheme" "$(parsed 'mcp.linear.app/mcp')" 'linear http https://mcp.linear.app/mcp [] {}'
expect_eq "one of the home network" "$(parsed '192.168.1.5:8123/api/mcp')" '192-168-1-5 http http://192.168.1.5:8123/api/mcp [] {}'
expect_eq "a command" "$(parsed 'npx -y @modelcontextprotocol/server-filesystem ~/Documents')" \
  'filesystem local npx -y @modelcontextprotocol/server-filesystem ~/Documents [] {}'
expect_eq "a command with its environment" "$(parsed 'API_KEY=abc uvx mcp-server-weather@1.2')" \
  'weather local uvx mcp-server-weather@1.2 [] {"API_KEY": "abc"}'
expect_eq "a client's configuration, blanks found" \
  "$(parsed '{"mcpServers": {"My Search": {"command": "npx", "args": ["-y", "search-mcp"], "env": {"SEARCH_KEY": "YOUR_API_KEY", "LANG_": "fr"},},}}')" \
  'my-search local npx -y search-mcp ["SEARCH_KEY"] {"LANG_": "fr"}'
expect_eq "its inside alone" "$(parsed '"ctx": {"url": "https://mcp.context7.com/mcp", "headers": {"X_KEY": "<key>"}},')" \
  'ctx http https://mcp.context7.com/mcp ["X_KEY"] {}'
expect_eq "VS Code's, two servers" "$(parsed '{"servers": {"a": {"type": "http", "url": "https://a.example/mcp"}, "b": {"command": "b"}}}' | wc -l)" 2
expect_eq "claude mcp add, remote" \
  "$(parsed 'claude mcp add --transport http stripe https://mcp.stripe.com --header "Authorization: Bearer abc"')" \
  'stripe http https://mcp.stripe.com [] {"Authorization": "Bearer abc"}'
expect_eq "claude mcp add, local" "$(parsed 'claude mcp add airtable -e KEY=v -- npx -y airtable-mcp-server')" \
  'airtable local npx -y airtable-mcp-server [] {"KEY": "v"}'
expect_match "a value left in the arguments" "error: put your own value" "$(parsed 'npx -y thing --key YOUR_KEY')"
expect_match "nothing readable" "error: " "$(parsed '{"mcpServers": ')"

# -- without a sign-in -------------------------------------------------------
out=$(add "$base/open/mcp" open)
expect_eq "an open server is ready at once, every page of tools counted" "$(jq -c '.servers[0] | [.name, .state, .tools]' <<<"$out")" '["open","ready",2]'
expect_eq "its tools through the relay" "$(call open)" "get_page for anyone"
expect_match "not added twice" "already there" "$(add "$base/open/mcp" open)"
expect_eq "but for another account, under its own name" "$(add "$base/open/mcp" other | jq -r '.servers[0].name')" other
expect_eq "a name Nix has isn't taken over" "$(add "$base/old/sse" nixos | jq -c '.servers[0] | [.name, .state]')" '["nixos-2","ready"]'
expect_match "the older address became the newer" "/old/mcp" "$(jq -r '.servers["nixos-2"].url' "$store")"
expect_match "another host isn't followed" "sends to another address" "$(add "$base/moved/mcp" moved)"
expect_eq "the file is the user's only" "$(stat -c %a "$store")" 600

# -- the browser sign-in -----------------------------------------------------
expect_eq "a server with a sign-in says so" "$(add "$base/oauth/mcp" pages | jq -r '.servers[0].state')" login
expect_match "before it, a tool says where to sign in" "signs in to pages again in Settings" "$(call pages)"
rev=$(jq -r .servers.pages.rev "$store")
expect_eq "signed in" "$(login pages | jq -c '[.ok, .state, .tools]')" '[true,"ready",2]'
expect_match "the browser is told" "Signed in" "$(cat "$tmp/page")"
if [ "$rev" != "$(jq -r .servers.pages.rev "$store")" ]; then pass "its kept tool list is dropped"; else fail "rev unchanged"; fi
expect_eq "PKCE, the resource and the scopes are asked for" \
  "$(jq -sc 'map(select(.authorize))[-1].authorize | [.code_challenge_method, (.resource | endswith("/oauth/mcp")), .scope]' "$tmp/log")" \
  '["S256",true,"pages offline_access"]'
expect_eq "a tool, over an event stream" "$(call pages)" "get_page for you"
expect_match "its session is closed" closed "$(tail -1 "$tmp/log")"
control '{"expire": true}'
: >"$tmp/log"
for i in 1 2 3 4; do
  call pages >"$tmp/call$i" &
  waits[i]=$!
done
wait "${waits[@]}"
expect_eq "four relays with an expired token all go on" "$(cat "$tmp"/call? | sort | uniq -c | xargs)" "4 get_page for you"
expect_eq "having renewed it once" "$(grep -c refresh_token "$tmp/log")" 1
expect_eq "a lost session is opened again" "$({
  echo '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}'
  sleep 1
  control '{"forget": true}'
  echo '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"get_page"}}'
} | "${mcp[@]}" serve pages | jq -rs 'map(select(.id == 2))[0].result.content[0].text')" "get_page for you"
control '{"revoke": true}'
expect_match "a sign-in that ended is said" "signs in to pages again" "$(call pages)"
expect_eq "and shown" "$(state pages)" login
expect_eq "signed in again" "$(login pages | jq -r .state)" ready
expect_match "a resource that isn't the server's is refused" "not signing in" "$(add "$base/liar/mcp" liar)"

# A stranger's request to the callback ends nothing; no answer times out.
mkfifo "$tmp/fifo"
NIXBOOK_MCP_LOGIN_TIMEOUT=2 "${mcp[@]}" login pages --no-open </dev/null >"$tmp/fifo" &
{
  read -r _
  expect_eq "a forged callback" "$(curl -s -o /dev/null -w '%{http_code}' "http://localhost:$NIXBOOK_MCP_CALLBACK_PORT/callback?code=x&state=y")" 404
  expect_match "is not taken for the sign-in" "nobody signed in" "$(cat)"
} <"$tmp/fifo"
wait $! || true
expect_eq "the former sign-in stays" "$(call pages)" "get_page for you"

expect_eq "a server that registers nobody" "$(add "$base/byhand/mcp" byhand | jq -r '.servers[0].state')" client
expect_match "says what it needs" "redirect address is http://localhost:$NIXBOOK_MCP_CALLBACK_PORT/callback" "$(login byhand)"
expect_eq "a client of one's own" "$(login byhand '{"clientId": "mine", "clientSecret": "s3cret/"}' | jq -r .state)" ready

# -- keys --------------------------------------------------------------------
expect_eq "a server with a key" "$(add "$base/key/mcp" locked | jq -r '.servers[0].state')" key
out=$(echo '{"key": "wrong-key-value"}' | "${mcp[@]}" secret locked)
expect_eq "a wrong key" "$(jq -r .state <<<"$out")" key
if grep -q wrong-key <<<"$out"; then fail "the key is repeated" "$out"; else pass "is never repeated"; fi
expect_eq "the right one" "$(echo '{"key": "sesame"}' | "${mcp[@]}" secret locked | jq -r .state)" ready
expect_eq "is sent" "$(call locked)" "get_page for sesame's owner"

# -- on this computer ----------------------------------------------------------
conf=$(jq -nc --arg py "$(command -v python3)" --arg s "$here/fake-mcp.py" \
  '{mcpServers: {hello: {command: $py, args: ["-I", $s, "stdio"], env: {GREETING: "<your greeting>"}}}}')
expect_eq "a local server with a blank asks for it" "$(add "$conf" | jq -c '.servers[0] | [.state, .needs]')" '["fill",["GREETING"]]'
expect_eq "filled in" "$(echo '{"env": {"GREETING": "bonjour-secret"}}' | "${mcp[@]}" secret hello | jq -c '[.state, .tools, .needs]')" '["ready",2,null]'
expect_eq "its tool" "$(call hello)" "get_page for bonjour-secret"
expect_match "one that isn't installed" "isn't installed" "$(add 'no-such-program-at-all --x')"
expect_match "one that stops says why" "GREETING is missing" "$(add "$(command -v python3) -I $here/fake-mcp.py stdio" stops)"

# -- secrets, agents, leaving ---------------------------------------------------
if grep -Eq 'bonjour-secret|sesame|s3cret|at-[0-9a-f]{16}|rt-[0-9a-f]{16}' "$store" "$STUB_DIR/log" <("${mcp[@]}" list); then
  fail "a secret is outside the keyring"
else pass "no secret in the file, the list or a command line"; fi
expect_match "an agent adds nothing" "only the user" "$(CLAUDECODE=1 add "$base/open/mcp" sneaky)"
expect_eq "signed out" "$("${mcp[@]}" logout pages | jq -r .state)" login
expect_match "the server is told" revoked "$(cat "$tmp/log")"
if [ -e "$STUB_DIR/s-pages" ]; then fail "tokens kept after signing out"; else pass "its tokens are gone"; fi
"${mcp[@]}" remove locked >/dev/null
expect_eq "removed" "$("${mcp[@]}" list | jq 'map(select(.name == "locked")) | length')$(find "$STUB_DIR" -name s-locked)" 0
expect_match "an unknown one" "no MCP server named" "$("${mcp[@]}" test ../x || true)"

echo
if [ "$fails" -ne 0 ]; then
  echo "$fails nixbook-mcp check(s) failed" >&2
  exit 1
fi
echo "All nixbook-mcp checks passed."
