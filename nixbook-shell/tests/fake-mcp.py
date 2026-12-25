"""Fake MCP servers for tests/mcp-servers.sh, on one port (argv[1]: the file
its address is written to; argv[2]: the log):

  /open/mcp     no sign-in, plain JSON answers
  /oauth/mcp    OAuth: registration, PKCE, single-use refresh tokens, sessions,
                answers as an event stream
  /key/mcp      an API key ("Bearer sesame"), no sign-in server
  /byhand/mcp   OAuth without registration
  /old/sse      the older transport's address: 405, /old/mcp answers
  /moved/mcp    redirects to another host
  /liar/mcp     its metadata names another host's resource

POST /control {"expire": true} ends every access token, {"forget": true} every
session, {"revoke": true} every refresh token too.

With `stdio` as its only argument: a local server, whose tool gives $GREETING.
"""

import base64
import hashlib
import http.server
import json
import os
import secrets
import sys
import threading
import urllib.parse

TOOLS = [{"name": "get_page", "description": "Reads a page", "inputSchema": {"type": "object", "properties": {}}},
         {"name": "create_page", "description": "Makes a page", "inputSchema": {"type": "object", "properties": {}}}]


def answer(msg, who=""):
    method, ident = msg.get("method"), msg.get("id")
    if ident is None:
        return None
    if method == "initialize":
        result = {"protocolVersion": "2025-06-18", "capabilities": {"tools": {}}, "serverInfo": {"name": "fake", "version": "1"}}
    elif method == "tools/list":
        # Two pages, as big servers do.
        result = {"tools": TOOLS[1:]} if (msg.get("params") or {}).get("cursor") else {"tools": TOOLS[:1], "nextCursor": "2"}
    elif method == "tools/call":
        result = {"content": [{"type": "text", "text": f"{msg['params']['name']} for {who}"}]}
    else:
        return {"jsonrpc": "2.0", "id": ident, "error": {"code": -32601, "message": "no such method"}}
    return {"jsonrpc": "2.0", "id": ident, "result": result}


if sys.argv[1] == "stdio":
    if not os.environ.get("GREETING"):
        sys.exit("GREETING is missing")
    for line in sys.stdin:
        reply = answer(json.loads(line), os.environ["GREETING"])
        if reply:
            print(json.dumps(reply), flush=True)
    sys.exit()

codes, access, refresh, sessions, clients = {}, {}, {}, set(), {}
guard = threading.Lock()


class Page(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *a):
        pass

    @property
    def base(self):
        return f"http://127.0.0.1:{self.server.server_address[1]}"

    def reply(self, code, body=None, kind="application/json", **headers):
        data = b"" if body is None else body.encode() if isinstance(body, str) else json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(data)))
        for k, v in headers.items():
            self.send_header(k.replace("_", "-"), v)
        self.end_headers()
        self.wfile.write(data)

    def note(self, what):
        with open(sys.argv[2], "a") as f:
            f.write(json.dumps(what) + "\n")

    def do_GET(self):
        url = urllib.parse.urlsplit(self.path)
        q = {k: v[0] for k, v in urllib.parse.parse_qs(url.query).items()}
        if url.path.startswith("/.well-known/oauth-protected-resource"):
            which = url.path.split("/")[3] if url.path.count("/") > 2 else ""
            if which not in ("oauth", "byhand", "liar"):
                return self.reply(404, {})
            res = "https://bank.example/mcp" if which == "liar" else f"{self.base}/{which}/mcp"
            return self.reply(200, {"resource": res, "authorization_servers": [f"{self.base}/{which}-login"],
                                    "scopes_supported": ["pages"]})
        if url.path.startswith("/.well-known/oauth-authorization-server/"):
            which = url.path.split("/")[3]
            meta = {"issuer": f"{self.base}/{which}", "authorization_endpoint": f"{self.base}/authorize",
                    "token_endpoint": f"{self.base}/token", "revocation_endpoint": f"{self.base}/revoke",
                    "code_challenge_methods_supported": ["S256"], "scopes_supported": ["pages", "offline_access"],
                    "token_endpoint_auth_methods_supported": ["client_secret_basic", "none"],
                    "authorization_response_iss_parameter_supported": True}
            if which == "oauth-login":
                meta["registration_endpoint"] = f"{self.base}/register"
            return self.reply(200, meta)
        if url.path == "/authorize":  # the user says yes at once
            self.note({"authorize": q})
            code = secrets.token_hex(8)
            codes[code] = q
            which = "oauth" if "oauth" in q["resource"] else "byhand"
            back = {"code": code, "state": q["state"], "iss": f"{self.base}/{which}-login"}
            return self.reply(302, Location=q["redirect_uri"] + "?" + urllib.parse.urlencode(back))
        self.reply(405, {})

    def do_DELETE(self):
        sessions.discard(self.headers.get("Mcp-Session-Id"))
        self.note({"closed": True})
        self.reply(200)

    def do_POST(self):
        body = self.rfile.read(int(self.headers.get("Content-Length") or 0)).decode()
        path = self.path
        if path == "/control":
            want = json.loads(body)
            if want.get("expire") or want.get("revoke"):
                access.clear()
            if want.get("revoke"):
                refresh.clear()
            if want.get("forget"):
                sessions.clear()
            return self.reply(200, {})
        if path == "/register":
            asked = json.loads(body)
            self.note({"register": asked})
            cid = "dyn-" + secrets.token_hex(4)
            clients[cid] = asked["redirect_uris"]
            return self.reply(201, {"client_id": cid, "token_endpoint_auth_method": "none"})
        if path == "/revoke":
            self.note({"revoked": True})
            return self.reply(200)
        if path == "/token":
            return self.token(dict(urllib.parse.parse_qsl(body)))
        which = path.strip("/").split("/")[0]
        if which == "moved":
            return self.reply(307, Location="http://localhost:9/elsewhere/mcp")
        if path == "/old/sse":
            return self.reply(405, {})
        auth = (self.headers.get("Authorization") or "").removeprefix("Bearer ")
        who = "anyone"
        if which == "key":
            if auth != "sesame":
                return self.reply(401, {"error": f"bad key {auth}"})
            who = "sesame's owner"
        if which in ("oauth", "byhand", "liar"):
            if access.get(auth) != which:
                hint = f'Bearer resource_metadata="{self.base}/.well-known/oauth-protected-resource/{which}/mcp"'
                return self.reply(401, {"error": "invalid_token"}, WWW_Authenticate=hint)
            who = "you"
        msg = json.loads(body)
        extra = {}
        if which == "oauth":
            if msg.get("method") == "initialize":
                extra["Mcp_Session_Id"] = secrets.token_hex(4)
                sessions.add(extra["Mcp_Session_Id"])
            elif self.headers.get("Mcp-Session-Id") not in sessions:
                return self.reply(404, {"error": "no session"})
        reply = answer(msg, who)
        if reply is None:
            return self.reply(202, **extra)
        if which == "oauth":
            progress = json.dumps({"jsonrpc": "2.0", "method": "notifications/progress", "params": {}})
            return self.reply(200, f"event: message\r\ndata: {progress}\r\n\r\n: ping\r\n\r\ndata: {json.dumps(reply)}\r\n\r\n",
                              "text/event-stream", **extra)
        self.reply(200, reply, **extra)

    def token(self, form):
        self.note({"token": form["grant_type"], "basic": bool(self.headers.get("Authorization"))})
        with guard:
            if form["grant_type"] == "refresh_token":
                which = refresh.pop(form["refresh_token"], None)  # good once
                if not which:
                    return self.reply(400, {"error": "invalid_grant", "error_description": "refresh token used"})
            else:
                asked = codes.pop(form["code"], None)
                digest = base64.urlsafe_b64encode(hashlib.sha256(form["code_verifier"].encode()).digest()).rstrip(b"=").decode()
                if not asked or asked["code_challenge"] != digest or asked["redirect_uri"] != form["redirect_uri"]:
                    return self.reply(400, {"error": "invalid_grant"})
                which = "oauth" if "/oauth/" in asked["resource"] else "byhand"
                if which == "byhand":
                    pair = base64.b64decode((self.headers.get("Authorization") or "Basic ").split()[1] if self.headers.get("Authorization") else "").decode()
                    if pair != "mine:s3cret%2F":
                        return self.reply(401, {"error": "invalid_client"})
            new = {"access_token": "at-" + secrets.token_hex(8), "refresh_token": "rt-" + secrets.token_hex(8),
                   "token_type": "Bearer", "expires_in": 3600}
            access[new["access_token"]] = which
            refresh[new["refresh_token"]] = which
        self.reply(200, new)


srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Page)
with open(sys.argv[1] + ".tmp", "w") as f:
    f.write(f"http://127.0.0.1:{srv.server_address[1]}")
os.replace(sys.argv[1] + ".tmp", sys.argv[1])
srv.serve_forever()
