#!/usr/bin/env python3
"""dawarich-mcp and airtrail-mcp: the user's location history (Dawarich) and
flight log (AirTrail) for MCP clients.

  dawarich-mcp [serve]          the MCP server (stdio)
  dawarich-mcp configured       {"configured"}; exit 1 when not configured
  dawarich-mcp credentials status|forget
  dawarich-mcp credentials save|test URL
                                the API key on stdin (empty: the saved one),
                                checked on the server; save keeps it in the
                                keyring and the URL in its state file
  dawarich-mcp tools            the tools, as JSON
  dawarich-mcp call TOOL [JSON] one of them
(airtrail-mcp the same; `server.py dawarich|airtrail …` without the wrappers)

AirTrail's own MCP endpoint (/api/mcp) reads and writes everything a user
does: its tools are relayed as they are, their airtrail_ prefix dropped, and
edit_flight / edit_share are added (its update_* replace the whole record,
what isn't sent is emptied). Dawarich's (/api/v1/mcp) only reads, a few
tools: they are relayed, and the rest of its REST API (points, visits,
places, trips, notes, tracks, imports, digests, webhooks, settings…) are
tools of this file (DAWARICH_TOOLS). api_get, api_write and api_delete reach
what has no tool of its own on either; the account's own endpoints are
refused.

Names matter: nixbook-shell's trust ladder takes another server's tool named
for reading (get_…, list_…, …_status, …_details) as one that only reads, so
nothing here that writes is named so (tests/test.sh checks it).

The server is DAWARICH_URL / AIRTRAIL_URL, else the URL `credentials save`
kept ($XDG_STATE_HOME/<name>-mcp/login.json). The API key (Dawarich:
Settings > account; AirTrail: Settings > Security > API Keys) is
<APP>_API_KEY, else the file <APP>_API_KEY_FILE names, else the keyring's
service=<name>-mcp secret (secret-tool; nixbook-shell's Settings saves it
there). It is never printed, logged, put in a tool result or on a command
line, and never follows a redirect.
"""

import datetime
import hashlib
import json
import os
import re
import secrets
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

VERSION = "0.1.0"
PROTOCOL_VERSIONS = ["2025-06-18", "2025-03-26", "2024-11-05"]
UPSTREAM_PROTOCOL = "2025-06-18"
SECRET_TOOL = "secret-tool"
TIMEOUT = float(os.environ.get("TRAVEL_MCP_TIMEOUT", "60"))
# The server's own tool list, fetched once an hour at most: Claude Code may
# start this server for every message.
TOOLS_FRESH = 3600
IMPORT_MAX = 1 << 30
IMPORT_TYPES = (".gpx", ".geojson", ".json", ".kml", ".kmz", ".rec", ".csv", ".tcx", ".fit", ".zip")
# What a reply never carries (a webhook's signing secret, another app's key).
SECRET_KEY = re.compile(r"(api_?key|secret|token|password)$", re.I)


class AppError(Exception):
    """A failure reported to the caller."""


class HttpError(AppError):
    def __init__(self, message, code):
        super().__init__(message)
        self.code = code


# --------------------------------------------------------------------------
# The two apps
# --------------------------------------------------------------------------


class App:
    def __init__(self, name, title, mcp_path, tails, key_where, prefix, renamed, instructions):
        self.name, self.title, self.mcp_path, self.tails = name, title, mcp_path, tails
        self.key_where, self.prefix, self.renamed, self.instructions = key_where, prefix, renamed, instructions
        self.service = f"{name}-mcp"
        self.env = name.upper()

    @property
    def not_set_up(self):
        return (f"{self.title} isn't set up: turn it on and enter its address and an API key in Settings > "
                f"Apps & accounts > {self.title} (or {self.env}_URL and {self.env}_API_KEY).")

    def refused(self, code):
        return (f"{self.title} refused the API key (HTTP {code}): check it in Settings > Apps & accounts > "
                f"{self.title} ({self.title}: {self.key_where})")


APPS = {
    "dawarich": App(
        "dawarich", "Dawarich", "/api/v1/mcp", ("/api/v1", "/api"), "Settings > account, API key", "", {},
        "The user's Dawarich: where they have been. GPS points, tracks (movements) and visits (stays at a place, "
        "`suggested` until the user confirms them), places, trips, notes, imports, statistics, their flights as "
        "imported from AirTrail. Times are ISO 8601; a date alone is the whole day in the user's own time zone. Lists "
        "answer {items, page, total_pages}. Where they are and have been is personal: say it to them only, and "
        "change or delete only what they asked for."),
    "airtrail": App(
        "airtrail", "AirTrail", "/api/mcp", ("/api/v1", "/api/mcp", "/api"),
        "Settings > Security > API Keys, Full access to let DAI write", "airtrail_",
        # It writes (fills a flight's empty fields): not named for reading.
        {"lookup_flight_details": "fill_flight"},
        "The user's AirTrail: the flights they took and will take. A new flight needs airport ids (search_airports, "
        "by IATA code), airline and aircraft ids (search_airlines, search_aircraft) and its passengers (the user's "
        "own id: get_profile); fill_flight then looks its details up from the flight number. To change one, "
        "edit_flight (update_flight replaces all of it). Times are ISO 8601 with their UTC offset."),
}


def base_dir(var, *default):
    return os.environ.get(var) or os.path.join(os.path.expanduser("~"), *default)


def state_path(app):
    return os.path.join(base_dir("XDG_STATE_HOME", ".local", "state"), app.service, "login.json")


def cache_path(app):
    return os.path.join(base_dir("XDG_CACHE_HOME", ".cache"), app.service, "tools.json")


def read_json(path):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return None


def write_private(path, payload):
    os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
    tmp = f"{path}.{os.getpid()}.tmp"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(payload, f)
    os.replace(tmp, path)


def clean_url(app, url):
    url = (url or "").strip().rstrip("/")
    if not url:
        return ""
    if not url.startswith(("http://", "https://")):
        raise AppError(f"the {app.title} address must start with http:// or https://")
    for tail in app.tails:
        if url.endswith(tail):
            url = url[: -len(tail)]
    return url


def server_url(app):
    saved = read_json(state_path(app))
    saved = saved.get("url", "") if isinstance(saved, dict) else ""
    return clean_url(app, os.environ.get(f"{app.env}_URL", "") or saved)


def keyring(*args, secret=None):
    try:
        run = subprocess.run([SECRET_TOOL, *args], input=secret, capture_output=True, text=True, timeout=30,
                             stdin=None if secret is not None else subprocess.DEVNULL)
    except (OSError, subprocess.TimeoutExpired) as exc:
        return None, str(exc)
    return run, run.stderr.strip()


def load_key(app):
    """(key, source): env, file, keyring, or ("", None)."""
    key = os.environ.get(f"{app.env}_API_KEY", "").strip()
    if key:
        return key, "env"
    path = os.environ.get(f"{app.env}_API_KEY_FILE", "").strip()
    if path:
        try:
            with open(os.path.expanduser(path), encoding="utf-8") as f:
                key = f.read().strip()
        except OSError:
            key = ""
        if key:
            return key, "file"
    run, _ = keyring("lookup", "service", app.service)
    key = run.stdout.strip() if run is not None and run.returncode == 0 else ""
    return (key, "keyring") if key else ("", None)


# --------------------------------------------------------------------------
# HTTP: REST and the server's own MCP endpoint
# --------------------------------------------------------------------------


class NoRedirect(urllib.request.HTTPRedirectHandler):
    """The key goes to the address the user gave, never where that sends."""

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


OPENER = urllib.request.build_opener(NoRedirect)


def refusal(body):
    """(what the server said, its code) of an error's JSON body."""
    try:
        data = json.loads(body)
    except ValueError:
        return "", ""
    if not isinstance(data, dict):
        return "", ""
    err = data.get("error")
    if isinstance(err, dict):
        said = str(err.get("message") or "")
        if err.get("details"):
            said += " " + json.dumps(err["details"], ensure_ascii=False)
        return said, str(err.get("code") or "")
    said = [str(err)] if err else []
    if isinstance(data.get("errors"), list):
        said += [str(e) for e in data["errors"]]
    if data.get("message"):
        said.append(str(data["message"]))
    return ": ".join(said), ""


class Client:
    def __init__(self, app, url, key):
        self.app = app
        self.url = clean_url(app, url)
        self.key = key
        self._id = 0

    def hide(self, value):
        text = str(value)
        return text.replace(self.key, "***") if self.key else text

    def ready(self):
        if not self.url or not self.key:
            raise AppError(self.app.not_set_up)

    def open(self, method, path, query=None, data=None, headers=None):
        """(headers, body) of one request; path under the server's root."""
        self.ready()
        pairs = []
        for k, v in (query or {}).items():
            if v is None:
                continue
            if isinstance(v, (list, tuple)):
                pairs += [(f"{k}[]", x) for x in v]
            else:
                pairs.append((k, str(v).lower() if isinstance(v, bool) else v))
        url = self.url + path + (f"?{urllib.parse.urlencode(pairs)}" if pairs else "")
        req = urllib.request.Request(url, data=data, method=method, headers={
            "Authorization": f"Bearer {self.key}", "Accept": "application/json",
            "User-Agent": f"{self.app.service}/{VERSION}", **(headers or {})})
        title = self.app.title
        try:
            with OPENER.open(req, timeout=TIMEOUT) as resp:
                return resp.headers, resp.read()
        except urllib.error.HTTPError as exc:
            body = exc.read()[:4000].decode("utf-8", "replace")
            said, code = refusal(body)
            if 300 <= exc.code < 400:
                raise HttpError(f"{title} at {self.url} sends elsewhere ({exc.headers.get('Location', '?')}): "
                                "enter that address if it is the right one", exc.code) from None
            if exc.code == 401 and (not said or code == "unauthorized"):
                raise HttpError(self.app.refused(exc.code), exc.code) from None
            if exc.code == 404 and not said:
                said = f"no {path} here: is the address right, and the server recent enough?"
            raise HttpError(self.hide(f"{title} answered HTTP {exc.code}: {said or body[:300]}"), exc.code) from None
        except (urllib.error.URLError, OSError) as exc:
            raise AppError(f"couldn't reach {title} at {self.url}: {getattr(exc, 'reason', exc)}") from None

    def rest(self, method, path, query=None, body=None):
        """(headers, JSON) of a REST call; None for an empty answer."""
        data = None if body is None else json.dumps(body).encode()
        headers, raw = self.open(method, "/api/v1" + path, query, data,
                                 {"Content-Type": "application/json"} if data is not None else None)
        if not raw:
            return headers, None
        try:
            return headers, json.loads(raw)
        except ValueError:
            raise AppError(f"{self.app.title} gave {path} an answer that isn't JSON") from None

    def rpc(self, method, params=None):
        """One JSON-RPC call to the server's stateless MCP endpoint."""
        self._id += 1
        payload = {"jsonrpc": "2.0", "id": self._id, "method": method, "params": params or {}}
        headers, raw = self.open("POST", self.app.mcp_path, None, json.dumps(payload).encode(), {
            "Content-Type": "application/json", "Accept": "application/json, text/event-stream",
            "MCP-Protocol-Version": UPSTREAM_PROTOCOL})
        text = raw.decode("utf-8", "replace")
        lines = ([ln[5:] for ln in text.splitlines() if ln.startswith("data:")]
                 if "text/event-stream" in headers.get("Content-Type", "") else [text])
        for line in lines:
            try:
                answer = json.loads(line)
            except ValueError:
                continue
            if isinstance(answer, dict) and answer.get("id") == self._id:
                if answer.get("error"):
                    err = answer["error"]
                    raise AppError(self.hide(f"{self.app.title}: {err.get('message', err) if isinstance(err, dict) else err}"))
                return answer.get("result") or {}
        raise AppError(f"{self.app.title}'s MCP endpoint gave an answer that isn't JSON-RPC: is the address right?")

    def native_tools(self):
        found, cursor = [], None
        for _ in range(20):
            result = self.rpc("tools/list", {"cursor": cursor} if cursor else {})
            found += result.get("tools") or []
            cursor = result.get("nextCursor")
            if not cursor:
                break
        return found

    def native_call(self, name, args):
        """The JSON (else the text) a tool of the server's own answers."""
        result = self.rpc("tools/call", {"name": name, "arguments": args})
        said = "\n".join(c.get("text", "") for c in result.get("content") or [] if c.get("type") == "text")
        if result.get("isError"):
            raise AppError(self.hide(f"{self.app.title}: {said or 'it failed'}"))
        try:
            return json.loads(said)
        except ValueError:
            return said


def scrub(value):
    if isinstance(value, dict):
        return {k: "***" if v and isinstance(v, str) and SECRET_KEY.search(k) else scrub(v) for k, v in value.items()}
    if isinstance(value, list):
        return [scrub(v) for v in value]
    return value


# --------------------------------------------------------------------------
# This file's own tools
# --------------------------------------------------------------------------


def s(about, **more):
    return {"type": "string", "description": about, **more}


def i(about, **more):
    return {"type": "integer", "description": about, **more}


def n(about, **more):
    return {"type": "number", "description": about, **more}


def b(about, **more):
    return {"type": "boolean", "description": about, **more}


def ids(about):
    return {"type": "array", "items": {"type": "integer"}, "description": about}


class Tool:
    """A tool: a REST call (method, path with {arguments}; the other
    arguments its query for GET, its JSON body else, under `wrap`), or `run`
    (client, args)."""

    def __init__(self, name, about, fields=None, required=(), method="GET", path="", wrap=None, paged=False,
                 shape=None, run=None, reads=None, destroys=None):
        self.name, self.about, self.fields, self.required = name, about, dict(fields or {}), list(required)
        self.method, self.path, self.wrap, self.paged = method, path, wrap, paged
        self.shape, self.run = shape, run
        self.reads = (method == "GET" and run is None) if reads is None else reads
        self.destroys = method == "DELETE" if destroys is None else destroys
        if paged:
            self.fields.setdefault("page", i("page, from 1"))
            self.fields.setdefault("per_page", i("items per page (default 100)"))

    def spec(self):
        return {"name": self.name, "description": self.about,
                "inputSchema": {"type": "object", "properties": self.fields, "required": self.required,
                                "additionalProperties": False},
                "annotations": {"readOnlyHint": self.reads, "destructiveHint": self.destroys}}

    def check(self, args):
        unknown = [k for k in args if k not in self.fields]
        if unknown:
            raise AppError(f"{self.name} has no argument {', '.join(unknown)}; it takes {', '.join(self.fields) or 'none'}")
        missing = [k for k in self.required if args.get(k) in (None, "")]
        if missing:
            raise AppError(f"{self.name} needs {', '.join(missing)}")

    def call(self, client, args):
        self.check(args)
        if self.run:
            return self.run(client, args)
        args = dict(args)
        geometry = args.pop("geometry", False) if self.shape else True
        named = re.findall(r"\{(\w+)\}", self.path)
        path = self.path.format(**{k: urllib.parse.quote(str(args.pop(k)), safe="") for k in named})
        if self.method == "GET":
            if self.paged:
                args.setdefault("page", 1)
                args.setdefault("per_page", 100)
            headers, answer = client.rest("GET", path, {k: whole_day(k, v) for k, v in args.items()})
            if self.shape and not geometry:
                answer = self.shape(answer)
            return paged(headers, answer) if self.paged else answer
        if self.method != "DELETE" and not args and named:
            raise AppError(f"{self.name}: nothing to change; it takes {', '.join(k for k in self.fields if k not in named)}")
        body = {self.wrap: args} if self.wrap else args
        _, answer = client.rest(self.method, path, None, body if args else None)
        return {"ok": True} if answer is None else answer


def whole_day(name, value):
    """An end given as a date alone is that whole day (Dawarich reads it as
    its first instant)."""
    if name == "end_at" and isinstance(value, str) and re.fullmatch(r"\d{4}-\d{2}-\d{2}", value):
        return value + "T23:59:59"
    return value


def paged(headers, answer):
    def count(name):
        v = headers.get(name)
        return int(v) if v and v.isdigit() else None

    out = {"items": answer} if isinstance(answer, list) else dict(answer or {})
    for key, name in (("page", "X-Current-Page"), ("total_pages", "X-Total-Pages"), ("total", "X-Total-Count")):
        if count(name) is not None:
            out[key] = count(name)
    return out


def without_geometry(answer):
    """A GeoJSON collection as its features' properties: a year of tracks
    with their lines is megabytes."""
    if not isinstance(answer, dict) or not isinstance(answer.get("features"), list):
        return answer
    items = []
    for f in answer["features"]:
        item = dict(f.get("properties") or {})
        if "id" not in item and f.get("id") is not None:
            item["id"] = f["id"]
        items.append(item)
    return {"items": items}


# What the generic tools never write: accounts, sign-ins, roles and billing,
# on either server.
ACCOUNT_PATHS = re.compile(r"^/(users|auth|subscriptions|oauth|roles)([/.]|$)", re.I)


def api_path(app, path, writes):
    path = "/" + str(path or "").strip().lstrip("/")
    path = re.sub(r"^/api/v1(?=/|$)", "", path) or "/"
    if not re.fullmatch(r"/[\w./~:@%+-]*", path) or "%" in path or re.search(r"/(/|\.)", path):
        raise AppError("path: a path of the REST API such as /visits/12 (no query in it: give `query`)")
    if writes and ACCOUNT_PATHS.match(path):
        raise AppError(f"accounts, sign-ins, roles and billing are changed in {app.title} itself")
    return path


def api_get(client, args):
    headers, answer = client.rest("GET", api_path(client.app, args["path"], False), args.get("query"))
    return paged(headers, answer) if headers.get("X-Current-Page") else answer


def api_write(client, args):
    path = api_path(client.app, args["path"], True)
    body = args.get("body") or {}
    if client.app.name == "dawarich" and path.startswith("/settings"):
        no_addresses({"body": body, "query": args.get("query")})
    _, answer = client.rest(args.get("method", "POST"), path, args.get("query"), body)
    return {"ok": True} if answer is None else answer


def api_delete(client, args):
    _, answer = client.rest("DELETE", api_path(client.app, args["path"], True), args.get("query"), args.get("body"))
    return {"ok": True} if answer is None else answer


def generic_tools(app):
    anything = {"type": "object", "additionalProperties": True}
    path = s("the path under /api/v1, e.g. /visits/12")
    query = {**anything, "description": "query parameters"}
    return [
        Tool("api_get", f"Read any endpoint of {app.title}'s REST API that has no tool of its own.",
             {"path": path, "query": query}, ["path"], run=api_get, reads=True),
        Tool("api_write", f"Create or change through any endpoint of {app.title}'s REST API that has no tool of its "
             "own (the user is asked first; never the account or its sign-ins).",
             {"path": path, "body": {**anything, "description": "the JSON body, as the endpoint takes it"},
              "method": s("default POST", enum=["POST", "PUT", "PATCH"]), "query": query}, ["path"],
             method="POST", run=api_write),
        Tool("api_delete", f"Delete through any endpoint of {app.title}'s REST API that has no tool of its own (the "
             "user is asked first).",
             {"path": path, "query": query, "body": {**anything, "description": "a JSON body, when it takes one"}},
             ["path"], method="DELETE", run=api_delete),
    ]


# --- Dawarich ---------------------------------------------------------------

START, END = s("from, ISO 8601 date or time"), s("until (included), ISO 8601 date or time")
RANGE = {"start_at": START, "end_at": END}
UNIT = s("default: the user's own", enum=["km", "mi"])
VISIT_STATUS = ["suggested", "confirmed", "declined"]
GEOMETRY = b("their lines too, as GeoJSON (big)")


def visits(client, args):
    """Its index wants both ends of the range, and a box as four corners."""
    box = [args.get(k) for k in ("min_lat", "min_lng", "max_lat", "max_lng")]
    if any(v is not None for v in box) and any(v is None for v in box):
        raise AppError("an area is all four of min_lat, min_lng, max_lat, max_lng")
    tomorrow = (datetime.date.today() + datetime.timedelta(days=1)).isoformat()
    query = {"start_at": args.get("start_at") or "1970-01-02", "end_at": whole_day("end_at", args.get("end_at") or tomorrow),
             "page": args.get("page", 1), "per_page": args.get("per_page", 100)}
    if box[0] is not None:
        query.update(selection="true", sw_lat=box[0], sw_lng=box[1], ne_lat=box[2], ne_lng=box[3])
    return paged(*client.rest("GET", "/visits", query))


def a_moment(value):
    """A point's time with its offset: one without is this computer's."""
    if isinstance(value, (int, float)) and not isinstance(value, bool):
        return int(value)
    try:
        when = datetime.datetime.fromisoformat(str(value))
    except ValueError:
        raise AppError(f"timestamp: ISO 8601 or Unix seconds, not {value!r}") from None
    return (when if when.tzinfo else when.astimezone()).isoformat()


def add_points(client, args):
    rename = {"accuracy": "horizontal_accuracy"}
    locations = []
    for p in args["points"] if isinstance(args["points"], list) else []:
        if not isinstance(p, dict) or any(p.get(k) is None for k in ("latitude", "longitude", "timestamp")):
            raise AppError("each point needs latitude, longitude and timestamp")
        rest = {rename.get(k, k): v for k, v in p.items() if k not in ("latitude", "longitude", "timestamp") and v is not None}
        locations.append({"type": "Feature",
                          "geometry": {"type": "Point", "coordinates": [p["longitude"], p["latitude"]]},
                          "properties": {"timestamp": a_moment(p["timestamp"]), **rest}})
    if not locations:
        raise AppError("points: a list of {latitude, longitude, timestamp}")
    _, answer = client.rest("POST", "/points", None, {"locations": locations})
    return {"added": len((answer or {}).get("data") or []), "sent": len(locations)}


def no_addresses(settings):
    """Where Dawarich sends its other keys (its Immich's) isn't an agent's
    to change, nor the keys."""
    kept = []

    def look(value):
        if isinstance(value, dict):
            for k, v in value.items():
                if SECRET_KEY.search(re.sub(r"[\[\]]", "", k)) or re.search(r"(^|_|\[)url\]?$", k, re.I):
                    kept.append(k)
                look(v)
        elif isinstance(value, list):
            for v in value:
                look(v)

    look(settings)
    if kept:
        raise AppError(f"{', '.join(kept)}: set in Dawarich itself (Settings > Integrations, Map)")


def update_settings(client, args):
    if not isinstance(args["settings"], dict) or not args["settings"]:
        raise AppError("settings: the ones to change, as get_settings names them")
    no_addresses(args["settings"])
    return client.rest("PATCH", "/settings", None, {"settings": args["settings"]})[1]


def import_file(client, args):
    """A file of the user's home (never a hidden one) as a multipart upload,
    read as it goes."""
    home = os.path.realpath(os.path.expanduser("~"))
    path = os.path.realpath(os.path.expanduser(str(args["path"])))
    inside = os.path.relpath(path, home)
    if inside.startswith("..") or any(part.startswith(".") for part in inside.split(os.sep)):
        raise AppError("path: a file in the user's home, not in a hidden folder")
    if not path.lower().endswith(IMPORT_TYPES):
        raise AppError(f"Dawarich imports {', '.join(IMPORT_TYPES)}")
    try:
        size = os.path.getsize(path)
        f = open(path, "rb")
    except OSError as exc:
        raise AppError(f"couldn't read {args['path']}: {exc.strerror}") from None
    if not os.path.isfile(path) or size > IMPORT_MAX:
        f.close()
        raise AppError("not a file, or over 1 GB: import it on Dawarich's page")
    boundary = secrets.token_hex(16)
    name = re.sub(r'[\r\n"\\]', "_", os.path.basename(path))
    head = (f'--{boundary}\r\nContent-Disposition: form-data; name="file"; filename="{name}"\r\n'
            "Content-Type: application/octet-stream\r\n\r\n").encode()
    tail = f"\r\n--{boundary}--\r\n".encode()

    def parts():
        yield head
        with f:
            while chunk := f.read(1 << 20):
                yield chunk
        yield tail

    _, raw = client.open("POST", "/api/v1/imports", None, parts(), {
        "Content-Type": f"multipart/form-data; boundary={boundary}",
        "Content-Length": str(len(head) + size + len(tail))})
    return json.loads(raw) if raw else {"ok": True}


PLACE = {"name": s("its name"), "latitude": n("latitude"), "longitude": n("longitude"), "note": s("a note"),
         "visit_radius": i("metres around it that count as being there"),
         "geofence": b("record entering and leaving it"), "archived": b("hidden from the map and lists"),
         "tag_ids": ids("its tags (list_places shows the ids)")}
TRIP = {"name": s("its name"), "started_at": s("start, ISO 8601"), "ended_at": s("end, ISO 8601"),
        "description": s("a description")}
NOTE = {"title": s("title"), "body": s("the text"), "noted_at": s("when, ISO 8601"), "latitude": n("where"),
        "longitude": n("where"), "attachable_type": s("what it is attached to, with attachable_id"),
        "attachable_id": i("the id of what it is attached to")}
WEBHOOK = {"name": s("its name"), "url": s("the address called"), "active": b("on"),
           "event_types": ids("0 enter, 1 leave"), "place_ids": ids("for these places (none: all)")}
ID = {"id": i("its id")}


def edited(fields, *left_out):
    return {**ID, **{k: v for k, v in fields.items() if k not in left_out}}


DAWARICH_TOOLS = [
    # Points
    Tool("list_points", "The raw GPS points, newest first: id, latitude, longitude, timestamp (Unix), velocity, "
         "battery, tracker… For where the user was, get_timeline and list_visits say it in fewer items.",
         {**RANGE, "order": s("by time", enum=["asc", "desc"]), "slim": b("only id, position, time and speed"),
          "import_id": i("from this import"), "min_latitude": n("an area: all four"), "max_latitude": n("an area"),
          "min_longitude": n("an area"), "max_longitude": n("an area"),
          "anomalies_only": b("only the points taken for GPS errors"), "include_anomalies": b("those too"),
          "per_page": i("up to 10000 (default 100)")}, paged=True, path="/points"),
    Tool("list_tracked_months", "The years and months that have points.", path="/points/tracked_months"),
    Tool("add_points", "Add GPS points to the history.",
         {"points": {"type": "array", "description": "the points", "items": {
             "type": "object", "required": ["latitude", "longitude", "timestamp"], "properties": {
                 "latitude": n("latitude"), "longitude": n("longitude"),
                 "timestamp": {"type": ["string", "integer"], "description": "ISO 8601 or Unix seconds"},
                 "altitude": n("metres"), "speed": n("m/s"), "accuracy": n("metres"), "device_id": s("the tracker")}}}},
         ["points"], method="POST", run=add_points),
    Tool("move_point", "Move one point.", {**ID, "latitude": n("latitude"), "longitude": n("longitude")},
         ["id", "latitude", "longitude"], method="PATCH", path="/points/{id}", wrap="point"),
    Tool("mark_point_valid", "Keep a point Dawarich took for a GPS error.", ID, ["id"],
         method="PATCH", run=lambda c, a: c.rest("PATCH", f"/points/{int(a['id'])}/mark_valid", None, {})[1]),
    Tool("reapply_anomaly_filter", "Look for GPS errors again over the whole history (in the background).",
         method="POST", path="/points/reapply_anomaly_filter"),
    Tool("delete_points", "Delete points for good (up to 5000).", {"point_ids": ids("their ids")}, ["point_ids"],
         method="DELETE", path="/points/bulk_destroy"),
    # Tracks
    Tool("list_tracks", "The movements between stays, newest first: start, end, distance, speed, mode of transport.",
         {**RANGE, "geometry": GEOMETRY}, paged=True, path="/tracks", shape=without_geometry),
    Tool("get_track", "One track, with its segments per mode of transport.", {**ID, "geometry": GEOMETRY}, ["id"],
         path="/tracks/{id}", shape=without_geometry),
    Tool("list_track_points", "A track's points, in order.", {**ID, "per_page": i("up to 1000 (default 100)")}, ["id"],
         path="/tracks/{id}/points", paged=True),
    Tool("list_track_segments", "A track's segments, their mode of transport, and the modes there are.", ID, ["id"],
         path="/tracks/{id}/segments"),
    Tool("edit_track_segment", "Correct a segment's mode of transport, or let Dawarich detect it again.",
         {"track_id": i("the track"), "id": i("the segment"),
          "transportation_mode": s("one of list_track_segments' enabled_modes"), "reset": b("detect it again")},
         ["track_id", "id"], method="PATCH", path="/tracks/{track_id}/segments/{id}"),
    # Visits
    Tool("list_visits", "Stays at a place, oldest first: place, start, end, duration (minutes), status (suggested: "
         "detected, not confirmed by the user).",
         {**RANGE, "min_lat": n("an area: all four"), "min_lng": n("an area"), "max_lat": n("an area"),
          "max_lng": n("an area"), "per_page": i("up to 500 (default 100)"), "page": i("page, from 1")},
         run=visits, reads=True),
    Tool("get_visit", "One visit.", ID, ["id"], path="/visits/{id}"),
    Tool("list_possible_places", "The places a visit may have been at.", ID, ["id"], path="/visits/{id}/possible_places"),
    Tool("create_visit", "Add a visit.",
         {"name": s("its name"), "latitude": n("latitude"), "longitude": n("longitude"), "started_at": s("ISO 8601"),
          "ended_at": s("ISO 8601"), "status": s("default confirmed", enum=VISIT_STATUS), "place_id": i("a saved place")},
         ["name", "latitude", "longitude", "started_at", "ended_at"], method="POST", path="/visits", wrap="visit"),
    Tool("create_visits", "Add several visits at once (up to 100).",
         {"visits": {"type": "array", "items": {"type": "object"},
                     "description": "each {name, latitude, longitude, started_at, ended_at, status?}"}},
         ["visits"], method="POST", path="/visits/batch"),
    Tool("edit_visit", "Change a visit: only what is given. Editing a suggested one confirms it, unless a status is given.",
         {**ID, "name": s("its name"), "place_id": i("the place it was at"), "status": s("its status", enum=VISIT_STATUS),
          "started_at": s("ISO 8601"), "ended_at": s("ISO 8601")},
         ["id"], method="PATCH", path="/visits/{id}", wrap="visit"),
    Tool("select_visit_place", "Set a visit's place to one of list_possible_places that isn't saved yet (it gets saved).",
         {**ID, "photon": {"type": "object", "description": "the place as list_possible_places gave it"}},
         ["id", "photon"], method="POST", path="/visits/{id}/select_place"),
    Tool("review_visits", "Confirm or decline several visits.",
         {"visit_ids": ids("the visits"), "status": s("what they become", enum=VISIT_STATUS)}, ["visit_ids", "status"],
         method="POST", path="/visits/bulk_update"),
    Tool("merge_visits", "Make one visit of several (it can't be undone).", {"visit_ids": ids("at least two")},
         ["visit_ids"], method="POST", path="/visits/merge", destroys=True),
    Tool("delete_visit", "Delete a visit (its points stay; it isn't suggested again).", ID, ["id"], method="DELETE",
         path="/visits/{id}"),
    # Places
    Tool("list_places", "The user's places, with their tags and number of visits.",
         {"filter": s("default: those shown on the map", enum=["all", "manual", "confirmed", "unconfirmed", "tagged", "archived"]),
          "tag_ids": ids("with any of these tags")}, paged=True, path="/places"),
    Tool("get_place", "One place.", ID, ["id"], path="/places/{id}"),
    Tool("search_places", "Places by name around a point: the user's own and OpenStreetMap's.",
         {"lat": n("latitude"), "lon": n("longitude"), "q": s("a name"), "radius": n("km, up to 5 (default 1)"),
          "limit": i("up to 50")}, ["lat", "lon"], path="/places/search"),
    Tool("create_place", "Save a place.", PLACE, ["name", "latitude", "longitude"], method="POST", path="/places", wrap="place"),
    Tool("edit_place", "Change a place: only what is given (tag_ids: all its tags).", edited(PLACE), ["id"],
         method="PATCH", path="/places/{id}", wrap="place"),
    Tool("delete_place", "Delete a place.", ID, ["id"], method="DELETE", path="/places/{id}"),
    Tool("search_location_history", "When the user was near a point: the stays and passages there.",
         {"lat": n("latitude"), "lon": n("longitude"), "radius_override": i("metres"), "limit": i("default 50"),
          "date_from": s("YYYY-MM-DD"), "date_to": s("YYYY-MM-DD")}, ["lat", "lon"], path="/locations"),
    Tool("search_addresses", "Coordinates of an address or a place anywhere, by name.", {"q": s("what to look for")}, ["q"],
         path="/locations/suggestions"),
    Tool("list_geofence_events", "Arrivals at and departures from places with a geofence.",
         {**RANGE, "place_id": i("this place")}, paged=True, path="/geofence_events"),
    Tool("list_privacy_zone_tags", "The tags that make their places a privacy zone.", path="/tags/privacy_zones"),
    # Trips and notes
    Tool("list_trips", "The trips, newest first.", {**RANGE, "per_page": i("up to 100")}, paged=True, path="/trips"),
    Tool("get_trip", "One trip.", ID, ["id"], path="/trips/{id}"),
    Tool("create_trip", "Create a trip: its route, distance and countries come from the points of those dates.", TRIP,
         ["name", "started_at", "ended_at"], method="POST", path="/trips", wrap="trip"),
    Tool("edit_trip", "Change a trip: only what is given.", edited(TRIP), ["id"], method="PATCH", path="/trips/{id}", wrap="trip"),
    Tool("delete_trip", "Delete a trip (its points stay).", ID, ["id"], method="DELETE", path="/trips/{id}"),
    Tool("list_notes", "The user's notes on places and days.",
         {**RANGE, "attachable_type": s("attached to this kind of thing"), "attachable_id": i("attached to this one"),
          "standalone": b("only those attached to nothing")}, paged=True, path="/notes"),
    Tool("get_note", "One note.", ID, ["id"], path="/notes/{id}"),
    Tool("create_note", "Write a note.", NOTE, ["noted_at"], method="POST", path="/notes", wrap="note"),
    Tool("edit_note", "Change a note: only what is given.", edited(NOTE), ["id"], method="PATCH",
         path="/notes/{id}", wrap="note"),
    Tool("delete_note", "Delete a note.", ID, ["id"], method="DELETE", path="/notes/{id}"),
    # Numbers
    Tool("get_stats", "Totals and distance per year and month, over the whole history.", path="/stats"),
    Tool("get_insights", "A year at a glance: totals, activity per day.", {"year": i("default: the latest"), "distance_unit": UNIT},
         path="/insights"),
    Tool("get_insights_details", "A year compared with the one before, when and how the user travels, most visited places.",
         {"year": i("default: the latest"), "distance_unit": UNIT}, path="/insights/details"),
    Tool("get_distance", "Points and distance over exact dates.", RANGE, ["start_at", "end_at"], path="/maps/statistics"),
    Tool("list_visited_countries", "Countries visited over a period.", RANGE, ["start_at", "end_at"], path="/countries/visited"),
    Tool("list_visited_cities", "Cities visited over a period, by country.", RANGE, ["start_at", "end_at"],
         path="/countries/visited_cities"),
    Tool("get_residency", "Days spent in each country in a year (tax residency).", {"year": i("the year")}, path="/residency"),
    Tool("list_digests", "The yearly digests there are.", path="/digests"),
    Tool("get_digest", "A year's digest.", {"year": i("the year"), "distance_unit": UNIT}, ["year"], path="/digests/{year}"),
    Tool("generate_digest", "Make a year's digest (in the background).", {"year": i("the year")}, ["year"], method="POST",
         path="/digests"),
    Tool("delete_digest", "Delete a year's digest.", {"year": i("the year")}, ["year"], method="DELETE", path="/digests/{year}"),
    Tool("recalculate", "Work out tracks, statistics and digests again (in the background).", {"year": i("only this year")},
         method="POST", path="/recalculations"),
    # Imports, photos, flights
    Tool("list_flights", "Flights Dawarich imported (from AirTrail), by date.", {**RANGE, "geometry": GEOMETRY},
         path="/flights", shape=without_geometry),
    Tool("list_imports", "The imported files and their state.", paged=True, path="/imports"),
    Tool("get_import", "One import and its state.", ID, ["id"], path="/imports/{id}"),
    Tool("import_file", "Import a file of the user's computer (" + ", ".join(IMPORT_TYPES) + ") into the history (in the "
         "background: get_import tells).", {"path": s("the file, e.g. ~/Downloads/Records.json")}, ["path"],
         method="POST", run=import_file),
    Tool("list_photos", "Photos with a place, from the Immich or PhotoPrism Dawarich is connected to.",
         {"start_date": s("YYYY-MM-DD"), "end_date": s("YYYY-MM-DD")}, ["start_date", "end_date"], path="/photos"),
    Tool("scan_immich_photos", "Immich photos without a place, with the one the history gives them.",
         {"start_date": s("YYYY-MM-DD"), "end_date": s("YYYY-MM-DD"), "tolerance": i("seconds around the photo")},
         method="POST", path="/immich/enrich/scan"),
    Tool("enrich_immich_photos", "Write places into Immich photos (scan_immich_photos finds them).",
         {"assets": {"type": "array", "items": {"type": "object"},
                     "description": "each {immich_asset_id, latitude, longitude}"}}, ["assets"], method="POST",
         path="/immich/enrich"),
    # Webhooks and settings
    Tool("list_webhooks", "What is called when a geofence is crossed.", path="/webhooks"),
    Tool("create_webhook", "Call an address each time a geofence is crossed (it is told where the user is).", WEBHOOK,
         ["name", "url"], method="POST", path="/webhooks", wrap="webhook"),
    Tool("update_webhook", "Change a webhook: only what is given.", edited(WEBHOOK), ["id"], method="PATCH",
         path="/webhooks/{id}", wrap="webhook"),
    Tool("test_webhook", "Send a webhook a test event.", ID, ["id"], method="POST",
         run=lambda c, a: c.rest("POST", f"/webhooks/{int(a['id'])}/test", None, {})[1]),
    Tool("delete_webhook", "Delete a webhook.", ID, ["id"], method="DELETE", path="/webhooks/{id}"),
    Tool("get_settings", "Dawarich's settings.", path="/settings"),
    Tool("update_settings", "Change Dawarich's settings (not its other servers' addresses and keys).",
         {"settings": {"type": "object", "description": "the ones to change, as get_settings names them"}}, ["settings"],
         method="PATCH", run=update_settings),
    Tool("get_profile", "The user's Dawarich account: email, time zone, features on.", path="/users/me"),
]


# --- AirTrail ----------------------------------------------------------------

FLIGHT_FIELDS = ("date", "datePrecision", "departure", "arrival", "departureScheduled", "arrivalScheduled",
                 "takeoffScheduled", "takeoffActual", "landingScheduled", "landingActual", "duration",
                 "manualDistanceKm", "departureTerminal", "departureGate", "arrivalTerminal", "arrivalGate",
                 "flightNumber", "aircraftReg", "note")
FLIGHT_REFS = {"fromId": "from", "toId": "to", "airlineId": "airline", "aircraftId": "aircraft"}
SHARE_FIELDS = ("slug", "expiresAt", "showMap", "showStats", "showFlightList", "flightSelection", "dateFrom", "dateTo",
                "showFlightNumbers", "showAirlines", "showAircraft", "showTimes", "showTracks", "showDates", "showSeat")


def flight_input(flight):
    """A flight as AirTrail gives it, as its update takes it. Its track and
    custom fields aren't sent: left as they are."""
    out = {k: flight.get(k) for k in FLIGHT_FIELDS if k in flight}
    if out.get("manualDistanceKm") is None:
        out.pop("manualDistanceKm", None)
    for key, ref in FLIGHT_REFS.items():
        out[key] = (flight.get(ref) or {}).get("id")
    out["passengers"] = [{"id": p.get("id"), "userId": (p.get("user") or {}).get("id"), "guestName": p.get("guestName"),
                          "seat": p.get("seat"), "seatNumber": p.get("seatNumber"), "seatClass": p.get("seatClass"),
                          "flightReason": p.get("flightReason")} for p in flight.get("passengers") or []]
    return out


def changes_of(args, allowed, what):
    changes = args["changes"]
    if not isinstance(changes, dict) or not changes:
        raise AppError(f"changes: what to change, e.g. {what}")
    unknown = [k for k in changes if k not in allowed]
    if unknown:
        raise AppError(f"changes: no {', '.join(unknown)}; there are {', '.join(allowed)}")
    return changes


def edit_flight(client, args):
    allowed = [*FLIGHT_FIELDS, *FLIGHT_REFS, "passengers", "customFields"]
    changes = changes_of(args, allowed, '{"note": "window seat"}')
    flight = client.native_call("airtrail_get_flight", {"id": args["id"]})
    new = flight_input(flight)
    if new["fromId"] is None or new["toId"] is None:
        missing = [k for k in ("fromId", "toId") if new[k] is None and k not in changes]
        if missing:
            raise AppError(f"this flight has no {' and '.join(missing)} yet: AirTrail needs both, give them too")
    return client.native_call("airtrail_update_flight", {"id": args["id"], **new, **changes})


def edit_share(client, args):
    changes = changes_of(args, SHARE_FIELDS, '{"showSeat": false}')
    shares = client.native_call("airtrail_list_shares", {})
    shares = shares if isinstance(shares, list) else (shares or {}).get("data") or []
    share = next((x for x in shares if x.get("id") == args["id"]), None)
    if share is None:
        raise AppError("no share with that id")
    now = {k: share[k] for k in SHARE_FIELDS if k in share}
    return client.native_call("airtrail_update_share", {"id": args["id"], **now, **changes})


AIRTRAIL_TOOLS = [
    Tool("edit_flight", "Change a flight: only what is given (the rest, its track and custom fields stay). Use it rather "
         "than update_flight, which empties what isn't sent.",
         {**ID, "changes": {"type": "object", "description": "the fields as create_flight names them: " + ", ".join(
             [*FLIGHT_FIELDS, *FLIGHT_REFS]) + ", customFields; passengers: the whole list"}},
         ["id", "changes"], method="PATCH", run=edit_flight),
    Tool("edit_share", "Change a public share: only what is given.",
         {**ID, "changes": {"type": "object", "description": ", ".join(SHARE_FIELDS)}},
         ["id", "changes"], method="PATCH", run=edit_share),
]

OWN_TOOLS = {"dawarich": DAWARICH_TOOLS, "airtrail": AIRTRAIL_TOOLS}


# --------------------------------------------------------------------------
# The MCP server
# --------------------------------------------------------------------------


class RpcError(Exception):
    def __init__(self, code, message):
        super().__init__(message)
        self.code, self.message = code, message


def error(mid, code, message):
    return {"jsonrpc": "2.0", "id": mid, "error": {"code": code, "message": message}}


class Server:
    def __init__(self, app, client=None):
        self.app = app
        self._client = client
        self.own = {t.name: t for t in [*OWN_TOOLS[app.name], *generic_tools(app)]}
        self._native = None

    def client(self):
        if self._client is None:
            self._client = Client(self.app, server_url(self.app), load_key(self.app)[0])
        return self._client

    def shown(self, name):
        """The name a tool of the server's own has here."""
        name = name.removeprefix(self.app.prefix) if self.app.prefix else name
        return self.app.renamed.get(name, name)

    def native(self):
        """{name here: spec} of the server's own tools: within the hour as
        they were, and as they were when it can't be reached."""
        if self._native is not None:
            return self._native
        client = self.client()
        client.ready()
        who = hashlib.sha256(f"{client.url}\n{client.key}".encode()).hexdigest()[:16]
        kept = read_json(cache_path(self.app))
        kept = kept if isinstance(kept, dict) and kept.get("who") == who and isinstance(kept.get("tools"), list) else None
        if kept and time.time() - kept.get("at", 0) < TOOLS_FRESH:
            tools = kept["tools"]
        else:
            try:
                tools = client.native_tools()
                write_private(cache_path(self.app), {"who": who, "at": time.time(), "tools": tools})
            except HttpError as exc:
                # Answers, without an MCP endpoint (an older Dawarich): this
                # file's tools are still there. A refused key isn't that.
                if exc.code == 401 or (not kept and self.app.name == "airtrail"):
                    raise
                tools = kept["tools"] if kept else []
            except AppError:
                if not kept:
                    raise
                tools = kept["tools"]
        self._native = {self.shown(t["name"]): t for t in tools if isinstance(t, dict) and t.get("name")}
        return self._native

    def list_tools(self):
        out = []
        for name, t in self.native().items():
            if name in self.own:
                continue
            # No outputSchema: the answer is given as text, once.
            about = str(t.get("description") or "")
            if self.app.prefix:
                about = re.sub(rf"\b{self.app.prefix}(\w+)", lambda m: self.shown(m.group(0)), about)
            spec = {"name": name, "description": about,
                    "inputSchema": t.get("inputSchema") or {"type": "object", "properties": {}}}
            if t.get("annotations"):
                spec["annotations"] = t["annotations"]
            out.append(spec)
        return out + [t.spec() for t in self.own.values()]

    def answer(self, name, args):
        client = self.client()
        client.ready()
        tool = self.own.get(name)
        if tool:
            return scrub(tool.call(client, args))
        native = self.native()
        spec = native.get(name) or native.get(self.shown(str(name)))
        if not spec:
            raise AppError(f"no tool {name}")
        return scrub(client.native_call(spec["name"], args))

    def call(self, name, args):
        try:
            value = self.answer(name, args)
            said = value if isinstance(value, str) else json.dumps(value, ensure_ascii=False)
            return {"content": [{"type": "text", "text": said}]}
        except AppError as exc:
            return {"content": [{"type": "text", "text": self.client().hide(exc)}], "isError": True}
        except (TypeError, ValueError, KeyError, AttributeError) as exc:
            # An argument of the wrong shape, not a crash of the server.
            return {"content": [{"type": "text", "text": self.client().hide(f"{name}: {type(exc).__name__}: {exc}")}],
                    "isError": True}

    def handle(self, msg):
        if not isinstance(msg, dict):
            return error(None, -32600, "invalid request")
        mid = msg.get("id")
        if mid is None:
            return None
        try:
            return {"jsonrpc": "2.0", "id": mid, "result": self.dispatch(msg.get("method"), msg.get("params") or {})}
        except RpcError as exc:
            return error(mid, exc.code, exc.message)
        except AppError as exc:
            return error(mid, -32000, self.client().hide(exc))

    def dispatch(self, method, params):
        if method == "initialize":
            asked = params.get("protocolVersion")
            return {"protocolVersion": asked if asked in PROTOCOL_VERSIONS else PROTOCOL_VERSIONS[0],
                    "capabilities": {"tools": {"listChanged": False}},
                    "serverInfo": {"name": self.app.service, "title": self.app.title, "version": VERSION},
                    "instructions": self.app.instructions}
        if method == "ping":
            return {}
        if method == "tools/list":
            # Not set up: an error, not an empty list a client would keep.
            return {"tools": self.list_tools()}
        if method == "tools/call":
            args = params.get("arguments") or {}
            if not isinstance(args, dict):
                raise RpcError(-32602, "arguments must be an object")
            return self.call(params.get("name"), args)
        raise RpcError(-32601, f"method not found: {method}")


def serve(app):
    server = Server(app)
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        try:
            msg = json.loads(line)
        except ValueError:
            reply = error(None, -32700, "parse error")
        else:
            reply = server.handle(msg)
        if reply is not None:
            sys.stdout.write(json.dumps(reply, ensure_ascii=False) + "\n")
            sys.stdout.flush()


# --------------------------------------------------------------------------
# The CLI, for nixbook-shell's Settings
# --------------------------------------------------------------------------


def out(obj, code=0):
    print(json.dumps(obj, ensure_ascii=False))
    sys.exit(code)


def status(app):
    key, source = load_key(app)
    return {"ok": True, "has_key": bool(key), "key_source": source, "url": server_url(app) or None}


def check(app, url, key):
    """The key tried on the server: {server, user, version, tools, readOnly}."""
    client = Client(app, url, key)
    try:
        if app.name == "dawarich":
            headers, me = client.rest("GET", "/users/me")
            user, version, read_only = ((me or {}).get("user") or {}).get("email"), headers.get("X-Dawarich-Version"), False
        else:
            about = client.rest("GET", "")[1] or {}
            me = (client.rest("GET", "/me")[1] or {}).get("data") or {}
            user, version = me.get("displayName") or me.get("username"), (about.get("instance") or {}).get("version")
            scopes = (me.get("credential") or {}).get("scopes") or []
            read_only = not any(re.search(r"\.(create|update|write)\b", x) for x in scopes)
        tools = Server(app, client).list_tools()
    except AppError as exc:
        out({"ok": False, "error": client.hide(exc)}, 1)
    return {"server": client.url, "user": user or "", "version": version or "", "tools": len(tools), "readOnly": read_only}


def credentials(app, args):
    if args == ["status"]:
        out(status(app))
    if args == ["forget"]:
        run, err = keyring("clear", "service", app.service)
        if run is None:
            out({"ok": False, "error": f"couldn't reach the keyring: {err}"}, 1)
        for path in (state_path(app), cache_path(app)):
            try:
                os.remove(path)
            except OSError:
                pass
        out(status(app))
    if len(args) == 2 and args[0] in ("save", "test"):
        try:
            url = clean_url(app, args[1])
        except AppError as exc:
            out({"ok": False, "error": str(exc)}, 1)
        if not url:
            out({"ok": False, "error": f"the {app.title} address is needed"}, 1)
        new_key = "" if sys.stdin is None or sys.stdin.isatty() else sys.stdin.readline().strip()
        key = new_key or load_key(app)[0]
        if not key:
            out({"ok": False, "error": f"an API key is needed ({app.title}: {app.key_where})"}, 1)
        result = check(app, url, key)
        if args[0] == "save":
            if new_key:
                keyring("clear", "service", app.service)
                run, err = keyring("store", f"--label={app.title} API key ({app.service})", "service", app.service,
                                   "kind", "apikey", secret=new_key)
                if run is None or run.returncode != 0:
                    out({"ok": False, "error": f"couldn't save it in the keyring: {err}".replace(new_key, "***")}, 1)
            write_private(state_path(app), {"url": url})
        out({**status(app), "url": url, "has_key": True, **result})
    out({"ok": False, "error": f"usage: {app.service} credentials status | save URL | test URL (key on stdin) | forget"}, 1)


def main():
    if len(sys.argv) < 2 or sys.argv[1] not in APPS:
        sys.exit("usage: server.py dawarich|airtrail [serve | configured | credentials … | tools | call TOOL [JSON]]")
    app = APPS[sys.argv[1]]
    cmd, rest = (sys.argv[2], sys.argv[3:]) if len(sys.argv) > 2 else ("serve", [])
    if cmd == "serve":
        serve(app)
    elif cmd == "credentials":
        credentials(app, rest)
    elif cmd == "configured":
        st = status(app)
        ok = bool(st["has_key"] and st["url"])
        out({"configured": ok}, 0 if ok else 1)
    elif cmd == "tools":
        server = Server(app)
        try:
            out({"ok": True, "tools": server.list_tools()})
        except AppError as exc:
            out({"ok": False, "error": server.client().hide(exc)}, 1)
    elif cmd == "call" and len(rest) in (1, 2):
        try:
            args = json.loads(rest[1]) if len(rest) == 2 else {}
        except ValueError:
            args = None
        if not isinstance(args, dict):
            out({"ok": False, "error": "the arguments must be a JSON object"}, 1)
        result = Server(app).call(rest[0], args)
        out({"ok": not result.get("isError"), **result}, 1 if result.get("isError") else 0)
    elif cmd in ("--version", "version"):
        print(VERSION)
    else:
        sys.exit(f"usage: {app.service} [serve] | configured | credentials status|save URL|test URL|forget | tools | "
                 "call TOOL [JSON]")


if __name__ == "__main__":
    main()
