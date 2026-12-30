"""nixbook-mcp: the MCP servers the user adds for DAI from Settings, and their
sign-in. Stdlib only.

  nixbook-mcp list                 the servers, one JSON list (no secret in it)
  nixbook-mcp add                  {"text", "name"?} on stdin: an address, a command,
                                   a `claude mcp add …` line, or the JSON a server's
                                   page gives ("mcpServers"); checked at once
  nixbook-mcp login NAME [--no-open]
                                   signs in with the browser (OAuth 2.1, PKCE);
                                   stdin: {"clientId"?, "clientSecret"?}, for a server
                                   that doesn't register clients itself. A first line
                                   {"url"} is the page to open, the last one the result
  nixbook-mcp secret NAME          {"key"?, "headers"?, "env"?} on stdin: an API key or
                                   the values a pasted configuration left blank
  nixbook-mcp test NAME            connects and counts its tools
  nixbook-mcp logout NAME          forgets its sign-in and keys
  nixbook-mcp remove NAME          forgets the server
  nixbook-mcp serve NAME           the server itself on stdin/stdout, as the chat, its
                                   scripts (code mode) and the routines start it

Every one but `serve` answers {"ok", …} or {"ok": false, "error"}.

What is written where: $XDG_STATE_HOME/nixbook-shell/mcp-servers.json (0600)
holds the servers (address or command, state, number of tools), which
services/McpServers.qml watches; every key, token, header and environment
value goes to the keyring (secret-tool, service=nixbook-mcp server=NAME),
never to that file, an output or a command line.

A remote server (Streamable HTTP) is relayed: each JSON-RPC line goes to it
with the sign-in added, renewed when it expires. A local one is started with
its secrets in its environment. So whoever starts `serve` needs to know
nothing about signing in, and never sees a token.
"""

import base64
import contextlib
import fcntl
import hashlib
import html
import http.client
import http.server
import json
import os
import re
import secrets
import select
import shlex
import shutil
import subprocess
import sys
import threading
import time
import urllib.error
import urllib.parse
import urllib.request

VERSION = "0.1.0"
CLIENT_NAME = "DAI (desktop assistant)"
PROTOCOL = "2025-06-18"
SECRET_TOOL = os.environ.get("NIXBOOK_MCP_SECRET_TOOL", "secret-tool")
TIMEOUT = 30
# A tool may work for minutes before its first byte.
CALL_TIMEOUT = 600
# npx and uvx download the server the first time.
LOCAL_TIMEOUT = 120
LOGIN_TIMEOUT = int(os.environ.get("NIXBOOK_MCP_LOGIN_TIMEOUT", "300"))
# Where the browser comes back to: always this port when it is free, since a
# client the user registered by hand has one redirect address.
CALLBACK_PORT = int(os.environ.get("NIXBOOK_MCP_CALLBACK_PORT", "33419"))
BODY_MAX = 32 << 20
NAME_RE = re.compile(r"[a-z0-9][a-z0-9_-]{0,39}")
# A value a server's documentation leaves for the reader to fill in.
PLACEHOLDER = re.compile(r"^$|<[^<>]*>|\$\{[^}]*\}|\byour[-_ ]|^x{3,}$|\.\.\.$|…$|\bchangeme\b|_here$", re.I)
SETTINGS = "Settings > AI assistant > Assistant > MCP servers"


class McpError(Exception):
    """A failure said to the user."""


class NeedsLogin(McpError):
    """The server wants a sign-in: `challenge` is its WWW-Authenticate."""

    def __init__(self, message, challenge="", scope=""):
        super().__init__(message)
        self.challenge = challenge
        self.scope = scope


class HttpError(McpError):
    def __init__(self, message, code):
        super().__init__(message)
        self.code = code


# --------------------------------------------------------------------------
# The servers' file and the keyring
# --------------------------------------------------------------------------


def xdg(var, default):
    return os.environ.get(var) or os.path.expanduser(default)


def store_path():
    return os.path.join(xdg("XDG_STATE_HOME", "~/.local/state"), "nixbook-shell", "mcp-servers.json")


def read_store():
    try:
        with open(store_path(), encoding="utf-8") as f:
            data = json.load(f)
        servers = data.get("servers")
        return servers if isinstance(servers, dict) else {}
    except FileNotFoundError:
        return {}
    except (OSError, ValueError, AttributeError) as e:
        # Never written over: the next change would lose every server.
        raise McpError(f"{store_path()} can't be read: {e}") from None


@contextlib.contextmanager
def lock(name):
    folder = os.path.dirname(store_path())
    os.makedirs(folder, mode=0o700, exist_ok=True)
    fd = os.open(os.path.join(folder, f".{name}.lock"), os.O_RDWR | os.O_CREAT, 0o600)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX)
        yield
    finally:
        os.close(fd)


@contextlib.contextmanager
def change_store():
    with lock("mcp-servers"):
        servers = read_store()
        before = json.dumps(servers, sort_keys=True)
        yield servers
        if json.dumps(servers, sort_keys=True) == before:
            return
        path = store_path()
        tmp = f"{path}.{os.getpid()}.tmp"
        fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump({"version": 1, "servers": servers}, f, ensure_ascii=False, indent=1)
        os.replace(tmp, path)


def update(name, renewed=False, **fields):
    """Sets a server's fields (None drops one). `renewed`: what it offers may
    have changed, so whoever kept its tool list (by its environment, `rev`)
    asks again."""
    with change_store() as servers:
        entry = servers.get(name)
        if entry is None:
            return
        for k, v in fields.items():
            if v is None:
                entry.pop(k, None)
            else:
                entry[k] = v
        if renewed:
            entry["rev"] = secrets.token_hex(4)


def server(name):
    entry = read_store().get(name)
    if not isinstance(entry, dict):
        raise McpError(f"no MCP server named {name!r}")
    return entry


def keyring(*args, secret=None):
    try:
        return subprocess.run([SECRET_TOOL, *args], input=secret if secret is not None else "",
                              capture_output=True, text=True, timeout=60)
    except (OSError, subprocess.TimeoutExpired) as e:
        raise McpError(f"the keyring doesn't answer: {e}") from None


def load_secrets(name):
    """{"tokens", "client", "headers", "env"}, each there or not."""
    run = keyring("lookup", "service", "nixbook-mcp", "server", name)
    try:
        data = json.loads(run.stdout) if run.returncode == 0 and run.stdout.strip() else {}
    except ValueError:
        data = {}
    return data if isinstance(data, dict) else {}


def save_secrets(name, data):
    data = {k: v for k, v in data.items() if v}
    if not data:
        keyring("clear", "service", "nixbook-mcp", "server", name)
        return
    run = keyring("store", f"--label=DAI's MCP server: {name}", "service", "nixbook-mcp", "server", name,
                  secret=json.dumps(data))
    if run.returncode != 0:
        raise McpError(f"the keyring refused to keep the sign-in: {run.stderr.strip() or 'is it unlocked?'}")


# --------------------------------------------------------------------------
# HTTP
# --------------------------------------------------------------------------


class NoRedirect(urllib.request.HTTPRedirectHandler):
    """urllib would follow anywhere, with the Authorization header."""

    def redirect_request(self, *args, **kwargs):
        return None


OPENER = urllib.request.build_opener(NoRedirect)


def web_url(url, what="the address"):
    """An http(s) address, or McpError: what a server's metadata names is
    opened in the browser or sent secrets."""
    parts = urllib.parse.urlsplit(str(url or "").strip())
    if parts.scheme not in ("http", "https") or not parts.hostname:
        raise McpError(f"{what} isn't an http(s) address: {str(url)[:200]!r}")
    return urllib.parse.urlunsplit((parts.scheme, parts.netloc, parts.path, parts.query, ""))


def origin(url):
    parts = urllib.parse.urlsplit(url)
    return (parts.scheme, (parts.hostname or "").lower(), parts.port or {"http": 80, "https": 443}.get(parts.scheme))


def host_of(url):
    return urllib.parse.urlsplit(url).netloc.rpartition("@")[2]


def http_request(url, data=None, headers=None, method=None, timeout=TIMEOUT):
    """The open response; HTTPError for 4xx/5xx. A redirect is followed on
    the same host only (a trailing slash, http to https), the same request
    sent again."""
    for _ in range(4):
        req = urllib.request.Request(url, data=data, method=method or ("POST" if data is not None else "GET"),
                                     headers={"User-Agent": f"nixbook-mcp/{VERSION}", **(headers or {})})
        try:
            return OPENER.open(req, timeout=timeout)
        except urllib.error.HTTPError as e:
            if e.code not in (301, 302, 307, 308) or not e.headers.get("Location"):
                raise
            target = web_url(urllib.parse.urljoin(url, e.headers["Location"]), "the redirection")
            old, new = origin(url), origin(target)
            if new != old and not (new[1] == old[1] and new[0] == "https" and old[0] == "http"):
                raise McpError(f"{host_of(url)} sends to another address, {host_of(target)}: add that one instead") from None
            url = target
        except (urllib.error.URLError, OSError, http.client.HTTPException) as e:
            raise McpError(f"couldn't reach {host_of(url)}: {getattr(e, 'reason', e)}") from None
    raise McpError(f"{host_of(url)} keeps redirecting")


def get_json(url):
    """A metadata document, or None."""
    try:
        with http_request(url, headers={"Accept": "application/json", "MCP-Protocol-Version": PROTOCOL}) as r:
            data = json.loads(r.read(1 << 20))
        return data if isinstance(data, dict) else None
    except (McpError, urllib.error.HTTPError, OSError, ValueError):
        return None


def said(error):
    """What an HTTP error's body says, short."""
    try:
        body = error.read(4000).decode("utf-8", "replace")
    except OSError:
        return ""
    try:
        data = json.loads(body)
        err = data.get("error")
        text = data.get("error_description") or (err.get("message") if isinstance(err, dict) else err) or data.get("message")
        body = str(text or "")
    except (ValueError, AttributeError):
        if "<" in body:  # a web page
            body = ""
    return re.sub(r"\s+", " ", body).strip()[:300]


# --------------------------------------------------------------------------
# Signing in: OAuth 2.1 as the MCP specification asks for it
# --------------------------------------------------------------------------


def challenge_param(challenge, name):
    m = re.search(rf'(?:^|[\s,]){name}=(?:"([^"]*)"|([^\s,]+))', challenge or "")
    return (m[1] if m[1] is not None else m[2]) if m else ""


def discover(url, challenge=""):
    """{"meta", "resource", "scope"}: the server's authorization server (RFC
    9728 then RFC 8414), or None when it has none."""
    base = "{0.scheme}://{0.netloc}".format(urllib.parse.urlsplit(url))
    path = urllib.parse.urlsplit(url).path.rstrip("/")
    named = challenge_param(challenge, "resource_metadata")
    issuer, resource, scope = base, url, challenge_param(challenge, "scope")
    for where in dict.fromkeys(filter(None, [
            named, f"{base}/.well-known/oauth-protected-resource{path}", f"{base}/.well-known/oauth-protected-resource"])):
        if not where.startswith(("http://", "https://")):
            continue
        found = get_json(where)
        if not found or not found.get("authorization_servers"):
            continue
        said_resource = str(found.get("resource") or "")
        if said_resource and origin(said_resource) != origin(url):
            raise McpError(f"{host_of(url)} says it is {host_of(said_resource) or said_resource}: not signing in to it")
        issuer = str(found["authorization_servers"][0])
        resource = said_resource or url
        scope = scope or " ".join(str(s) for s in found.get("scopes_supported") or [])
        break
    issuer = web_url(issuer, "the sign-in server")
    parts = urllib.parse.urlsplit(issuer)
    root, tail = f"{parts.scheme}://{parts.netloc}", parts.path.rstrip("/")
    for where in dict.fromkeys([f"{root}/.well-known/oauth-authorization-server{tail}",
                                f"{root}/.well-known/openid-configuration{tail}",
                                f"{root}{tail}/.well-known/openid-configuration"]):
        meta = get_json(where)
        if meta and meta.get("authorization_endpoint") and meta.get("token_endpoint"):
            for key in ("authorization_endpoint", "token_endpoint", "registration_endpoint", "revocation_endpoint"):
                if meta.get(key):
                    meta[key] = web_url(meta[key], f"the sign-in server's {key}")
            methods = meta.get("code_challenge_methods_supported")
            if methods and "S256" not in methods:
                raise McpError(f"{host_of(issuer)} doesn't support PKCE, which signing in safely needs")
            # Kept signed in: a refresh token where that is a scope.
            if "offline_access" in (meta.get("scopes_supported") or []) and "offline_access" not in scope.split():
                scope = f"{scope} offline_access".strip()
            keep = ("issuer", "authorization_endpoint", "token_endpoint", "registration_endpoint", "revocation_endpoint",
                    "token_endpoint_auth_methods_supported", "authorization_response_iss_parameter_supported")
            return {"meta": {k: meta[k] for k in keep if meta.get(k)}, "resource": resource, "scope": scope}
    return None


def register(meta, redirect, scope):
    """This computer as a client of the sign-in server (RFC 7591)."""
    methods = meta.get("token_endpoint_auth_methods_supported") or ["none"]
    method = next((m for m in ("none", "client_secret_post", "client_secret_basic") if m in methods), "none")
    asked = {"client_name": CLIENT_NAME, "redirect_uris": [redirect], "response_types": ["code"],
             "grant_types": ["authorization_code", "refresh_token"], "token_endpoint_auth_method": method}
    if scope:
        asked["scope"] = scope
    try:
        with http_request(meta["registration_endpoint"], json.dumps(asked).encode(),
                          {"Content-Type": "application/json", "Accept": "application/json"}) as r:
            answer = json.loads(r.read(1 << 20))
        return {"id": answer["client_id"], "secret": answer.get("client_secret") or "",
                "method": answer.get("token_endpoint_auth_method") or method}
    except urllib.error.HTTPError as e:
        why = said(e)
        raise McpError(f"{host_of(meta['registration_endpoint'])} doesn't let DAI register itself"
                       f" (HTTP {e.code}{': ' + why if why else ''})") from None
    except (ValueError, KeyError, TypeError):
        raise McpError(f"{host_of(meta['registration_endpoint'])} gave no client id") from None


def token_request(meta, client, form):
    """The token endpoint's answer, as {"access", "refresh", "expires"}."""
    headers = {"Content-Type": "application/x-www-form-urlencoded", "Accept": "application/json"}
    form = dict(form)
    method = client.get("method") or ""
    if client.get("secret") and method != "none":
        if method == "client_secret_basic":
            pair = ":".join(urllib.parse.quote(client[k], safe="") for k in ("id", "secret"))
            headers["Authorization"] = "Basic " + base64.b64encode(pair.encode()).decode()
        else:
            form.update(client_id=client["id"], client_secret=client["secret"])
    else:
        form["client_id"] = client["id"]
    try:
        with http_request(meta["token_endpoint"], urllib.parse.urlencode(form).encode(), headers) as r:
            answer = json.loads(r.read(1 << 20))
    except urllib.error.HTTPError as e:
        # Whatever says "no" to these credentials, against a server in trouble.
        kind = NeedsLogin if e.code in (400, 401) else McpError
        raise kind(f"{host_of(meta['token_endpoint'])} refused the sign-in (HTTP {e.code}): {said(e) or 'no reason given'}") from None
    except ValueError:
        raise McpError(f"{host_of(meta['token_endpoint'])} gave no token") from None
    if not isinstance(answer, dict) or not answer.get("access_token"):
        # GitHub answers 200 with an error in it.
        why = (answer.get("error_description") or answer.get("error")) if isinstance(answer, dict) else ""
        raise NeedsLogin(f"{host_of(meta['token_endpoint'])} refused the sign-in: {why or 'no token'}")
    try:
        lasts = float(answer.get("expires_in") or 0)
    except (TypeError, ValueError):
        lasts = 0
    return {"access": str(answer["access_token"]), "refresh": str(answer.get("refresh_token") or ""),
            "expires": time.time() + lasts if lasts > 0 else 0}


class Callback(http.server.ThreadingHTTPServer):
    """The page the browser comes back to, on this computer only."""

    allow_reuse_address = True
    daemon_threads = True

    def __init__(self, port, state):
        self.state, self.answer, self.done = state, {}, threading.Event()
        super().__init__(("127.0.0.1", port), CallbackPage)


class CallbackPage(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        parts = urllib.parse.urlsplit(self.path)
        query = {k: v[0] for k, v in urllib.parse.parse_qs(parts.query).items()}
        # Another page's request (or a favicon) neither ends nor feeds this.
        if parts.path != "/callback" or not secrets.compare_digest(
                query.get("state", "").encode(), self.server.state.encode()):
            self.send_error(404)
            return
        ok = bool(query.get("code"))
        title = "Signed in" if ok else "Not signed in"
        text = "You can close this tab and go back to your desktop." if ok else (
            query.get("error_description") or query.get("error") or "The server gave no reason.")
        page = (f"<!doctype html><meta charset=utf-8><title>{title}</title><meta name=color-scheme content='light dark'>"
                "<body style='font:18px system-ui;display:grid;place-content:center;min-height:90vh;text-align:center'>"
                f"<h1>{title}</h1><p>{html.escape(text[:300])}</p>").encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/html; charset=utf-8")
        self.send_header("Content-Length", str(len(page)))
        self.send_header("Referrer-Policy", "no-referrer")
        self.end_headers()
        self.wfile.write(page)
        if not self.server.done.is_set():
            self.server.answer = query
            self.server.done.set()

    def log_message(self, *args):  # the code is in the request line
        pass


def callback_server(state, own_client):
    try:
        return Callback(CALLBACK_PORT, state)
    except OSError:
        if own_client:
            raise McpError(f"port {CALLBACK_PORT}, where the browser comes back to, is taken: "
                           "is another sign-in open?") from None
        return Callback(0, state)


def redirect_uri(port=CALLBACK_PORT):
    return f"http://localhost:{port}/callback"


def login(name, given, show):
    """Signs in to a remote server with the browser; `show(url)` opens it."""
    entry = server(name)
    if entry.get("kind") != "http":
        raise McpError(f"{name} runs on this computer: it has no sign-in page")
    kept = load_secrets(name)
    # Asked again: what it wants may have changed (more scopes).
    challenge = ""
    try:
        Remote(name, entry, {"headers": kept.get("headers") or {}}).initialize()
    except NeedsLogin as e:
        challenge = e.challenge
    found = discover(entry["url"], challenge)
    if not found:
        raise McpError(f"{host_of(entry['url'])} has no sign-in page: give it an API key instead")
    meta = found["meta"]
    scope = " ".join(dict.fromkeys(f"{found['scope']} {entry.get('scope') or ''}".split()))
    client = kept.get("client") or {}
    if given.get("clientId"):
        methods = meta.get("token_endpoint_auth_methods_supported") or ["client_secret_basic"]
        secret = str(given.get("clientSecret") or "").strip()
        client = {"id": str(given["clientId"]).strip(), "secret": secret, "own": True,
                  "method": "none" if not secret else "client_secret_post" if "client_secret_post" in methods
                  else "client_secret_basic"}
    if not client.get("own") and not meta.get("registration_endpoint"):
        update(name, state="client", error=None)
        raise McpError(f"{host_of(entry['url'])} doesn't let apps register themselves: use an API key (a token made on "
                       f"its site), or a client of your own whose redirect address is {redirect_uri()}")
    state, verifier = secrets.token_urlsafe(32), secrets.token_urlsafe(64)
    back = callback_server(state, client.get("own"))
    threading.Thread(target=back.serve_forever, daemon=True).start()
    try:
        redirect = redirect_uri(back.server_address[1])
        if not client.get("own"):
            client = register(meta, redirect, scope)
        query = {"response_type": "code", "client_id": client["id"], "redirect_uri": redirect, "state": state,
                 "code_challenge": base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).rstrip(b"=").decode(),
                 "code_challenge_method": "S256", "resource": found["resource"]}
        if scope:
            query["scope"] = scope
        page = meta["authorization_endpoint"]
        show(page + ("&" if "?" in page else "?") + urllib.parse.urlencode(query))
        if not back.done.wait(LOGIN_TIMEOUT):
            raise McpError("nobody signed in: the page was left open too long")
        answer = back.answer
    finally:
        back.shutdown()
        back.server_close()
    # Another sign-in server answering in this one's place (RFC 9207).
    wanted = str(meta.get("issuer") or "").rstrip("/")
    if (answer.get("iss") or meta.get("authorization_response_iss_parameter_supported")) and wanted \
            and str(answer.get("iss") or "").rstrip("/") != wanted:
        raise McpError("the answer came from another sign-in server: nothing was kept")
    if not answer.get("code"):
        raise McpError("not signed in: " + str(answer.get("error_description") or answer.get("error") or "refused")[:300])
    tokens = token_request(meta, client, {"grant_type": "authorization_code", "code": answer["code"],
                                          "redirect_uri": redirect, "code_verifier": verifier,
                                          "resource": found["resource"]})
    with lock(f"mcp-{name}"):
        kept = load_secrets(name)
        # A bearer key given before would be sent in the sign-in's place.
        headers = {k: v for k, v in (kept.get("headers") or {}).items() if k.lower() != "authorization"}
        save_secrets(name, {**kept, "headers": headers, "tokens": tokens, "client": client})
    update(name, renewed=True, auth="oauth", oauth={"meta": meta, "resource": found["resource"]}, error=None)
    return check(name)


def renew(name, entry, stale):
    """A fresh access token, `stale` being the one refused or run out. One
    process at a time: refresh tokens are often good once, and the chat, a
    script and a routine may each have a relay running."""
    with lock(f"mcp-{name}"):
        kept = load_secrets(name)
        tokens = kept.get("tokens") or {}
        if tokens.get("access") and tokens["access"] != stale:
            return tokens
        if not tokens.get("refresh"):
            raise NeedsLogin("the sign-in ran out")
        oauth = entry.get("oauth") or {}
        fresh = token_request(oauth.get("meta") or {}, kept.get("client") or {},
                              {"grant_type": "refresh_token", "refresh_token": tokens["refresh"],
                               "resource": oauth.get("resource") or entry["url"]})
        fresh["refresh"] = fresh["refresh"] or tokens["refresh"]
        save_secrets(name, {**kept, "tokens": fresh})
        return fresh


# --------------------------------------------------------------------------
# A remote server
# --------------------------------------------------------------------------


class Remote:
    """A Streamable HTTP MCP server, with the user's sign-in."""

    def __init__(self, name, entry, kept=None):
        self.name, self.entry = name, entry
        self.url = entry["url"]
        self.kept = load_secrets(name) if kept is None else kept
        self.session = ""
        self.protocol = PROTOCOL
        self.hello = None
        self.guard = threading.RLock()  # a new session signs in too

    def hide(self, text):
        text = str(text)
        for value in [*(self.kept.get("headers") or {}).values(), (self.kept.get("tokens") or {}).get("access")]:
            for part in str(value or "").split():
                if len(part) > 7:
                    text = text.replace(part, "***")
        return text

    def token(self):
        with self.guard:
            tokens = self.kept.get("tokens") or {}
            if tokens.get("access") and tokens.get("expires") and tokens["expires"] < time.time() + 60 and tokens.get("refresh"):
                tokens = self.kept["tokens"] = renew(self.name, self.entry, tokens["access"])
            return tokens.get("access") or ""

    def open(self, message, timeout):
        """The response to one POSTed message; renews the sign-in once, and
        the session once when the server dropped it."""
        renewed = again = False
        while True:
            token, session = self.token(), self.session
            headers = {"Content-Type": "application/json", "Accept": "application/json, text/event-stream",
                       **(self.kept.get("headers") or {})}
            if token:
                headers["Authorization"] = f"Bearer {token}"
            if message.get("method") != "initialize":
                headers["MCP-Protocol-Version"] = self.protocol
                if session:
                    headers["Mcp-Session-Id"] = session
            try:
                return http_request(self.url, json.dumps(message).encode(), headers, timeout=timeout)
            except urllib.error.HTTPError as e:
                challenge = e.headers.get("WWW-Authenticate") or ""
                more = e.code == 403 and challenge_param(challenge, "error") == "insufficient_scope"
                if e.code == 401 and token and not renewed:
                    renewed = True
                    with self.guard:
                        self.kept["tokens"] = renew(self.name, self.entry, token)
                    continue
                if e.code == 401 or more:
                    why = said(e)
                    raise NeedsLogin(f"{host_of(self.url)} wants " + ("more permissions" if more else "a sign-in")
                                     + (f" ({why})" if why else ""), challenge,
                                     challenge_param(challenge, "scope") if more else "") from None
                if e.code == 404 and session and not again and self.hello:
                    again = True
                    with self.guard:
                        if self.session == session:
                            self.session = ""
                            self.initialize(self.hello)
                    continue
                why = self.hide(said(e))
                raise HttpError(f"{host_of(self.url)} answered HTTP {e.code}" + (f": {why}" if why else ""), e.code) from None

    def send(self, message, emit, timeout=CALL_TIMEOUT):
        """Sends a message; `emit` gets each JSON-RPC message that comes back."""
        with self.open(message, timeout) as r:
            if message.get("method") == "initialize":
                self.session = r.headers.get("Mcp-Session-Id") or ""
            try:
                if "text/event-stream" in (r.headers.get("Content-Type") or ""):
                    data = []
                    for raw in r:
                        line = raw.decode("utf-8", "replace").rstrip("\r\n")
                        if line.startswith("data:"):
                            data.append(line[5:].removeprefix(" "))
                        elif not line and data:
                            self.emit("\n".join(data), emit)
                            data = []
                    if data:
                        self.emit("\n".join(data), emit)
                else:
                    self.emit(r.read(BODY_MAX).decode("utf-8", "replace"), emit)
            except (OSError, http.client.HTTPException) as e:
                raise McpError(f"{host_of(self.url)} stopped answering: {e}") from None

    @staticmethod
    def emit(text, emit):
        try:
            got = json.loads(text)
        except ValueError:
            return
        for message in got if isinstance(got, list) else [got]:
            if isinstance(message, dict):
                emit(message)

    def ask(self, method, params, timeout=TIMEOUT, ident="nixbook"):
        got = {}

        def emit(message):
            if message.get("id") == ident and ("result" in message or "error" in message):
                got.update(message)

        self.send({"jsonrpc": "2.0", "id": ident, "method": method, "params": params}, emit, timeout)
        if "error" in got:
            raise McpError(f"{host_of(self.url)}: {self.hide((got['error'] or {}).get('message'))[:300]}")
        if "result" not in got:
            raise McpError(f"{host_of(self.url)} doesn't answer as an MCP server: is the address right?")
        return got["result"] or {}

    def initialize(self, params=None):
        self.hello = params or {"protocolVersion": PROTOCOL, "capabilities": {},
                                "clientInfo": {"name": "nixbook-mcp", "title": CLIENT_NAME, "version": VERSION}}
        result = self.ask("initialize", self.hello)
        self.protocol = str(result.get("protocolVersion") or PROTOCOL)
        self.send({"jsonrpc": "2.0", "method": "notifications/initialized"}, lambda m: None, TIMEOUT)
        return result

    def close(self):
        if not self.session:
            return
        headers = {"Mcp-Session-Id": self.session, "MCP-Protocol-Version": self.protocol, **(self.kept.get("headers") or {})}
        token = (self.kept.get("tokens") or {}).get("access")
        if token:
            headers["Authorization"] = f"Bearer {token}"
        with contextlib.suppress(McpError, OSError, urllib.error.HTTPError):
            http_request(self.url, headers=headers, method="DELETE", timeout=2).close()


def signed_out(name, error):
    """Marks a server as needing its sign-in again, for Settings and the chat."""
    entry = read_store().get(name) or {}
    # Not one used without an account: a tool of its own may want one.
    state = {"oauth": "login", "key": "key"}.get(entry.get("auth"))
    if state:
        update(name, state=state, error=str(error),
               scope=" ".join(dict.fromkeys(f"{entry.get('scope') or ''} {error.scope}".split())) or None)


def relay(name, entry):
    """Stdio to HTTP. Requests go side by side (a slow tool holds nobody up),
    the initialization alone first."""
    remote, out = None, threading.Lock()

    def emit(message):
        with out:
            sys.stdout.write(json.dumps(message, ensure_ascii=False) + "\n")
            sys.stdout.flush()

    def handle(message):
        answered = []

        def pass_on(reply):
            if reply.get("id") == message.get("id") and "method" not in reply:
                answered.append(True)
                if message.get("method") == "initialize" and isinstance(reply.get("result"), dict):
                    remote.protocol = str(reply["result"].get("protocolVersion") or PROTOCOL)
            emit(reply)

        try:
            if message.get("method") == "initialize":
                remote.hello = message.get("params") or {}
            remote.send(message, pass_on, CALL_TIMEOUT if message.get("id") is not None else TIMEOUT)
            error = "the server gave no answer"
        except NeedsLogin as e:
            signed_out(name, e)
            error = f"{e}: the user signs in to {name} again in {SETTINGS}"
        except (McpError, OSError) as e:
            error = str(e)
        if message.get("id") is not None and "method" in message and not answered:
            emit({"jsonrpc": "2.0", "id": message["id"], "error": {"code": -32000, "message": error}})

    remote = Remote(name, entry)
    workers = []
    for line in sys.stdin:
        try:
            message = json.loads(line)
        except ValueError:
            continue
        if not isinstance(message, dict):
            continue
        if message.get("method") == "initialize" or message.get("id") is None:
            handle(message)  # in order
            continue
        worker = threading.Thread(target=handle, args=(message,), daemon=True)
        worker.start()
        workers = [w for w in workers if w.is_alive()] + [worker]
    deadline = time.monotonic() + 30
    for w in workers:
        w.join(max(0.0, deadline - time.monotonic()))
    remote.close()


# --------------------------------------------------------------------------
# A local server
# --------------------------------------------------------------------------


def local_env(entry, kept):
    env = {k: v for k, v in os.environ.items() if not k.startswith("NIXBOOK_")}
    # The shell runs as a service: the user's own programs aren't on its PATH.
    user = os.environ.get("USER") or ""
    more = [os.path.expanduser("~/.nix-profile/bin"), os.path.expanduser("~/.local/bin"), f"/etc/profiles/per-user/{user}/bin",
            "/run/wrappers/bin", "/run/current-system/sw/bin"]
    here = env.get("PATH", "").split(":")
    env["PATH"] = ":".join([p for p in here if p] + [p for p in more if p not in here])
    env.update({k: str(v) for k, v in (kept.get("env") or {}).items()})
    return env


def local_command(entry, env):
    program = os.path.expanduser(entry["command"])
    found = shutil.which(program, path=env["PATH"])
    if not found:
        needs = {"npx": "nodejs", "node": "nodejs", "uvx": "uv", "uv": "uv", "python": "python3"}.get(program)
        raise McpError(f"{program} isn't installed" + (f": add pkgs.{needs} to your packages" if needs else ""))
    return [found, *entry.get("args", [])]


def local_tools(name, entry, kept):
    """Starts a local server just to count its tools."""
    env = local_env(entry, kept)
    proc = subprocess.Popen(local_command(entry, env), stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                            stderr=subprocess.PIPE, env=env, start_new_session=True)
    deadline, buffer, errors = time.monotonic() + LOCAL_TIMEOUT, b"", []
    drain = threading.Thread(target=lambda: errors.append(proc.stderr.read()[-4000:]), daemon=True)
    drain.start()

    def ask(ident, method, params):
        nonlocal buffer
        write({"jsonrpc": "2.0", "id": ident, "method": method, "params": params})
        while True:
            while b"\n" in buffer:
                line, buffer = buffer.split(b"\n", 1)
                with contextlib.suppress(ValueError):
                    reply = json.loads(line)
                    if isinstance(reply, dict) and reply.get("id") == ident and "method" not in reply:
                        if reply.get("error"):
                            raise McpError(f"{name}: {str(reply['error'].get('message'))[:300]}")
                        return reply.get("result") or {}
            left = deadline - time.monotonic()
            if left <= 0 or not select.select([proc.stdout], [], [], left)[0]:
                raise McpError(f"{name} started but gave no answer")
            chunk = os.read(proc.stdout.fileno(), 65536)
            if not chunk:
                drain.join(2)
                lines = (errors[0].decode("utf-8", "replace") if errors else "").strip().splitlines()
                why = lines[-1][:300] if lines else ""
                for value in (kept.get("env") or {}).values():
                    if len(str(value)) > 7:
                        why = why.replace(str(value), "***")
                raise McpError(f"{name} stopped as it started" + (f": {why}" if why else ""))
            buffer += chunk

    def write(message):
        with contextlib.suppress(OSError):
            proc.stdin.write(json.dumps(message).encode() + b"\n")
            proc.stdin.flush()

    try:
        ask(1, "initialize", {"protocolVersion": PROTOCOL, "capabilities": {},
                              "clientInfo": {"name": "nixbook-mcp", "version": VERSION}})
        write({"jsonrpc": "2.0", "method": "notifications/initialized"})
        return count_tools(lambda params, n: ask(n + 2, "tools/list", params))
    finally:
        # Its whole group: npx leaves the server itself behind.
        with contextlib.suppress(OSError):
            os.killpg(proc.pid, 15)
        try:
            proc.wait(3)
        except subprocess.TimeoutExpired:
            with contextlib.suppress(OSError):
                os.killpg(proc.pid, 9)
            proc.wait()


# --------------------------------------------------------------------------
# Adding one: what the user pastes
# --------------------------------------------------------------------------


def name_from(text):
    name = re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-")[:40].strip("-")
    return name or "server"


def name_from_url(url):
    """https://mcp.notion.com/mcp -> notion."""
    host = (urllib.parse.urlsplit(url).hostname or "").lower()
    if re.fullmatch(r"[\d.]+|localhost|.*:.*", host):
        return name_from(host)
    labels = host.split(".")
    if len(labels) > 1:
        labels = labels[:-1]
        if len(labels) > 1 and labels[-1] in ("co", "com", "org", "net"):
            labels = labels[:-1]
    kept = [part for part in labels if part not in ("mcp", "api", "www", "app", "ai")] or labels
    return name_from(kept[-1])


def name_from_command(command, args):
    """npx -y @modelcontextprotocol/server-filesystem ~ -> filesystem."""
    base = os.path.basename(command)
    if base in ("npx", "uvx", "bunx", "pnpx", "uv", "docker", "podman", "node", "python", "python3", "nix"):
        words = [a for a in args if not a.startswith("-") and a not in ("run", "tool", "dlx", "-m", "exec")]
        if base in ("docker", "podman"):
            words = [a for a in words if "/" in a and "=" not in a and not a.startswith(("/", "~", "."))] or words
        if words:
            scope, _, base = words[0].rstrip("/").rpartition("/")
            base = re.split(r"[@:=\[#]", base)[0]
            base = re.sub(r"\.(js|mjs|py|ts)$", "", base)
            if base in ("mcp", "mcp-server", "server") and scope:
                base = scope.rpartition("/")[2].lstrip("@")
    short = re.sub(r"^(mcp-server-|server-|mcp-)|(-mcp-server|-mcp|-server)$", "", base.lower())
    return name_from(short or base)


def from_config(name, config):
    """One server of a client's configuration, as (name, entry, secrets)."""
    if not isinstance(config, dict):
        raise McpError("that configuration isn't a server's: it has neither an address nor a command")
    url = config.get("url") or config.get("serverUrl") or config.get("httpUrl")
    values = config.get("headers") if url else config.get("env")
    values = {str(k): "" if v is None else str(v) for k, v in values.items()} if isinstance(values, dict) else {}
    blank = [k for k, v in values.items() if PLACEHOLDER.search(v.strip())]
    filled = {k: v for k, v in values.items() if k not in blank}
    if url:
        url = web_url(url)
        entry = {"kind": "http", "url": url, "where": host_of(url)}
        kept = {"headers": filled}
        name = name or name_from_url(url)
    else:
        command, args = config.get("command"), config.get("args") or []
        if isinstance(command, list):
            command, args = (command or [""])[0], [*command[1:], *args]
        if not isinstance(command, str) or not command.strip() or not isinstance(args, list):
            raise McpError("that configuration isn't a server's: it has neither an address nor a command")
        args = [str(a) for a in args]
        left = next((a for a in args if re.search(r"<[^<>]+>|\$\{[^}]*\}|\byour[-_ ]|/path/to/", a, re.I)), None)
        if left:
            raise McpError(f"put your own value in place of {left!r} first")
        entry = {"kind": "local", "command": command.strip(), "args": args,
                 "where": " ".join([os.path.basename(command.strip()), *hide_keys(args)])[:120]}
        kept = {"env": filled}
        name = name or name_from_command(command.strip(), args)
    if url:  # what the server says it wants decides: its sign-in, or a key
        blank = [k for k in blank if k.lower() != "authorization"]
    if blank:
        entry["needs"] = blank
    if filled:
        entry["auth"] = "key"
    return name, entry, kept


KEY_ARGUMENT = re.compile(r"^(--?[\w-]*(?:key|token|secret|password|passwd|auth|bearer)[\w-]*)(=.*)?$", re.I)


def hide_keys(args):
    """A command's arguments as shown (Settings, `list`): a key given as one
    is dots there."""
    shown, hide = [], False
    for a in args:
        m = KEY_ARGUMENT.match(a)
        if hide and not a.startswith("-"):
            shown.append("•••")
        else:
            shown.append(f"{m[1]}=•••" if m and m[2] else a)
        hide = bool(m and not m[2])
    return shown


def split_pairs(words):
    """NAME=value words at the front of a command, and the rest."""
    env, rest = {}, list(words)
    while rest and re.match(r"[A-Za-z_]\w*=", rest[0]):
        k, _, v = rest.pop(0).partition("=")
        env[k] = v
    return env, rest


def from_claude_line(words):
    """`claude mcp add [--transport http] NAME URL [--header …]`, `… NAME
    [-e K=V] -- COMMAND ARGS`, `claude mcp add-json NAME JSON`."""
    if words[2] == "add-json":
        rest = [w for w in words[3:] if not w.startswith("-") and w not in ("user", "local", "project")]
        try:
            return from_config(rest[0], json.loads(rest[1]))
        except (IndexError, ValueError):
            raise McpError("that claude mcp add-json line has no JSON after its name") from None
    env, headers, plain, words = {}, {}, [], words[3:]
    while words:
        word = words.pop(0)
        if word == "--":
            plain += words
            break
        flag, eq, value = word.partition("=")
        # A local command's own flags are its arguments.
        if word.startswith("-") and (len(plain) < 2 or re.match(r"https?://", plain[1])):
            if flag in ("-t", "--transport", "-s", "--scope", "-e", "--env", "-H", "--header", "--client-id", "--callback-port"):
                value = value if eq else words.pop(0) if words else ""
            if flag in ("-e", "--env"):
                k, _, v = value.partition("=")
                env[k] = v
            elif flag in ("-H", "--header"):
                k, _, v = value.partition(":")
                headers[k.strip()] = v.strip()
            continue
        plain.append(word)
    if len(plain) < 2:
        raise McpError("that claude mcp add line has no address or command after its name")
    if re.match(r"https?://", plain[1]):
        return from_config(plain[0], {"url": plain[1], "headers": headers})
    return from_config(plain[0], {"command": plain[1], "args": plain[2:], "env": env})


def parse(text):
    """Every server in what was pasted: [(name, entry, secrets)]."""
    text = str(text or "").strip()
    # A page's code block, with its prompt sign.
    text = re.sub(r"^```\w*\n|\n?```$", "", text).strip()
    text = re.sub(r"^[$>] ", "", text)
    if not text:
        raise McpError("paste the server's address, its command or its configuration")
    if re.fullmatch(r"https?://\S+", text):
        return [from_config("", {"url": text})]
    if re.fullmatch(r"(localhost|[\w-]+(\.[\w-]+)+)(:\d+)?(/\S*)?", text) and not re.search(r"\.(js|py|sh|ts)$", text):
        home = re.match(r"localhost\b|[\d.]+(:|/|$)|[^/:]*\.(local|lan|home|internal)(:|/|$)", text)
        return [from_config("", {"url": f"{'http' if home else 'https'}://{text}"})]
    if text[0] in "{\"":
        data = None
        for attempt in (text, "{" + text.rstrip().rstrip(",") + "}"):
            # Trailing commas, as people leave them.
            with contextlib.suppress(ValueError):
                data = json.loads(re.sub(r",(\s*[}\]])", r"\1", attempt))
                break
        if not isinstance(data, dict):
            raise McpError("that JSON can't be read: copy the whole block")
        for key in ("mcpServers", "servers", "context_servers", "mcp"):
            if isinstance(data.get(key), dict):
                data = data[key]
                if isinstance(data.get("servers"), dict):
                    data = data["servers"]
                break
        if any(isinstance(data.get(k), (str, list)) for k in ("url", "serverUrl", "httpUrl", "command")):
            return [from_config("", data)]
        if not data:
            raise McpError("there is no server in that JSON")
        return [from_config(str(k), v) for k, v in data.items()]
    try:
        words = shlex.split(text.replace("\\\n", " "))
    except ValueError as e:
        raise McpError(f"that command can't be read: {e}") from None
    if words[:2] == ["claude", "mcp"] and len(words) > 3 and words[2] in ("add", "add-json"):
        return [from_claude_line(words)]
    env, rest = split_pairs(words)
    if not rest:
        raise McpError("that is neither an address, a command nor a configuration")
    return [from_config("", {"command": rest[0], "args": rest[1:], "env": env})]


def taken_names():
    """The names Nix's servers have (assistant-mcp.json), and ours."""
    names = {"desktop"}
    path = os.path.join(xdg("XDG_CONFIG_HOME", "~/.config"), "nixbook-shell", "assistant-mcp.json")
    with contextlib.suppress(OSError, ValueError, AttributeError):
        with open(path, encoding="utf-8") as f:
            names |= set(json.load(f).get("mcpServers") or {})
    return names


def add(given):
    parsed = parse(given.get("text"))
    if given.get("name") and len(parsed) == 1:
        parsed = [(str(given["name"]), *parsed[0][1:])]
    added = []
    reserved = taken_names()
    for name, entry, kept in parsed:
        name = name_from(name)
        same = {k: entry.get(k) for k in ("url", "command", "args")}
        with change_store() as servers:
            # The same one under another name is a second account.
            twin = servers.get(name)
            if twin and {k: twin.get(k) for k in same} == same:
                raise McpError(f"{name} is already there")
            base, n = name[:36].rstrip("-"), 2
            while name in servers or name in reserved:
                name, n = f"{base}-{n}", n + 1
            save_secrets(name, kept)
            servers[name] = {**entry, "state": "checking", "added": int(time.time()), "rev": secrets.token_hex(4)}
        added.append(name)
    results = [check(name) for name in added]
    return {"ok": True, "servers": results}


# --------------------------------------------------------------------------
# Commands
# --------------------------------------------------------------------------


def count_tools(ask):
    count, cursor = 0, None
    for n in range(20):
        result = ask({"cursor": cursor} if cursor else {}, n)
        count += len(result.get("tools") or [])
        cursor = result.get("nextCursor")
        if not cursor:
            break
    return count


def view(name, entry):
    """A server as shown: never its whole address (keys are put in there) nor
    its command's arguments beyond `where`."""
    keep = ("kind", "where", "auth", "state", "tools", "error", "needs", "rev")
    return {"name": name, **{k: entry[k] for k in keep if entry.get(k) is not None}}


def check(name):
    """Connects to a server and says how it stands: ready, login (sign in
    with the browser), key (an API key), client (an OAuth client of the
    user's own, or a key), fill (values left blank), error."""
    entry = server(name)
    fields = {"error": None}
    try:
        if entry.get("needs"):
            fields["state"] = "fill"
        elif entry["kind"] == "local":
            fields.update(tools=local_tools(name, entry, load_secrets(name)), state="ready")
        else:
            fields.update(check_remote(name, entry))
    except McpError as e:
        fields.update(state="error", error=str(e))
    except OSError as e:
        fields.update(state="error", error=f"it doesn't start: {e}")
    update(name, renewed=fields["state"] == "ready" and entry.get("state") != "ready", **fields)
    return view(name, server(name))


def check_remote(name, entry):
    def tools():
        remote = Remote(name, entry)
        try:
            remote.initialize()
            return count_tools(lambda params, n: remote.ask("tools/list", params, ident=f"tools-{n}"))
        finally:
            remote.close()

    try:
        try:
            return {"tools": tools(), "state": "ready"}
        except HttpError as e:
            # The older transport's address: most servers answer on /mcp too.
            if e.code not in (400, 404, 405) or not re.search(r"/sse/?$", entry["url"]):
                raise
            entry = {**entry, "url": re.sub(r"/sse/?$", "/mcp", entry["url"])}
            return {"tools": tools(), "state": "ready", "url": entry["url"]}
    except NeedsLogin as e:
        update(name, url=entry["url"])
        if entry.get("auth") == "oauth":
            return {"state": "login", "error": str(e)}
        if entry.get("auth") == "key":
            return {"state": "key", "error": f"{host_of(entry['url'])} refused the key"}
        found = discover(entry["url"], e.challenge)
        if not found:
            return {"state": "key"}
        return {"state": "login" if found["meta"].get("registration_endpoint") else "client"}


def set_secret(name, given):
    entry = server(name)
    with lock(f"mcp-{name}"):
        kept = load_secrets(name)
        headers, env = dict(kept.get("headers") or {}), dict(kept.get("env") or {})
        key = str(given.get("key") or "").strip()
        if key:
            headers["Authorization"] = key if " " in key else f"Bearer {key}"
            # The key replaces the sign-in.
            kept.pop("tokens", None)
            kept.pop("client", None)
        for k, v in (given.get("headers") or {}).items():
            v = str(v).strip()
            headers[k] = f"Bearer {v}" if k.lower() == "authorization" and v and " " not in v else v
        env.update({k: str(v).strip() for k, v in (given.get("env") or {}).items()})
        if any("\n" in str(v) or "\r" in str(v) for v in headers.values()):
            raise McpError("a key is one line")
        save_secrets(name, {**kept, "headers": headers, "env": env})
    have = {k for k, v in {**headers, **env}.items() if v}
    needs = [n for n in entry.get("needs") or [] if n not in have]
    fields = {"needs": needs or None}
    if key or entry.get("auth") != "oauth":
        fields.update(auth="key", oauth=None, scope=None)
    update(name, renewed=True, **fields)
    return check(name)


def revoke(name, entry):
    """Tells the sign-in server too, when it has a way."""
    kept, meta = load_secrets(name), (entry.get("oauth") or {}).get("meta") or {}
    tokens, client = kept.get("tokens") or {}, kept.get("client") or {}
    if not meta.get("revocation_endpoint") or not tokens or not client.get("id"):
        return
    form = {"token": tokens.get("refresh") or tokens.get("access"), "client_id": client["id"]}
    if client.get("secret"):
        form["client_secret"] = client["secret"]
    with contextlib.suppress(McpError, OSError, urllib.error.HTTPError):
        http_request(meta["revocation_endpoint"], urllib.parse.urlencode(form).encode(),
                     {"Content-Type": "application/x-www-form-urlencoded"}, timeout=8).close()


def logout(name):
    entry = server(name)
    revoke(name, entry)
    with lock(f"mcp-{name}"):
        kept = load_secrets(name)
        blank = sorted({*(entry.get("needs") or []), *(kept.get("env") or {}),
                        *(k for k in kept.get("headers") or {} if k.lower() != "authorization")})
        # A client the user made by hand is theirs to use again.
        own = kept.get("client") if (kept.get("client") or {}).get("own") else None
        save_secrets(name, {"client": own})
    update(name, renewed=True, auth=None, oauth=None, scope=None, tools=None, error=None,
           needs=blank or None)
    return check(name)


def remove(name):
    revoke(name, server(name))
    with change_store() as servers:
        servers.pop(name, None)
    save_secrets(name, {})
    with contextlib.suppress(OSError):
        os.unlink(os.path.join(os.path.dirname(store_path()), f".mcp-{name}.lock"))


def serve(name):
    entry = server(name)
    if entry["kind"] == "http":
        relay(name, entry)
        return
    env = local_env(entry, load_secrets(name))
    command = local_command(entry, env)
    os.execvpe(command[0], command, env)


def say(answer):
    print(json.dumps(answer, ensure_ascii=False), flush=True)


def stdin_json():
    if sys.stdin.isatty():
        return {}
    text = sys.stdin.read().strip()
    try:
        data = json.loads(text) if text else {}
    except ValueError:
        raise McpError("stdin isn't JSON") from None
    return data if isinstance(data, dict) else {}


def main(argv):
    what, args = (argv[0], argv[1:]) if argv else ("", [])
    named = {"login", "secret", "test", "logout", "remove", "serve"}
    if what not in {"list", "add"} | named or (what in named and not args):
        print(__doc__, file=sys.stderr)
        return 2
    name = args[0] if args else ""
    try:
        if what in named and not NAME_RE.fullmatch(name):
            raise McpError(f"no MCP server named {name!r}")
        # A server is a program DAI may use, or an account of the user's: an
        # agent doesn't give itself one (as with `trust set`).
        if what not in ("list", "test", "serve") and (
                os.environ.get("CLAUDECODE") or os.environ.get("CLAUDE_CODE_ENTRYPOINT")):
            raise McpError(f"only the user adds, changes or signs in to MCP servers: {SETTINGS}")
        if what == "serve":
            serve(name)
        elif what == "list":
            say([view(n, e) for n, e in sorted(read_store().items())])
        elif what == "add":
            say(add(stdin_json()))
        elif what == "login":
            def show(url):
                say({"url": url})
                if "--no-open" not in args:
                    subprocess.Popen(["xdg-open", url], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                                     stderr=subprocess.DEVNULL, start_new_session=True)
            say({"ok": True, **login(name, stdin_json(), show)})
        elif what == "secret":
            say({"ok": True, **set_secret(name, stdin_json())})
        elif what == "test":
            say({"ok": True, **check(name)})
        elif what == "logout":
            say({"ok": True, **logout(name)})
        elif what == "remove":
            remove(name)
            say({"ok": True})
    except McpError as e:
        if what == "serve":
            print(f"nixbook-mcp: {e}", file=sys.stderr)
        else:
            say({"ok": False, "error": str(e)})
        return 1
    except (KeyboardInterrupt, BrokenPipeError):
        return 130
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
