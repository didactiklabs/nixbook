"""sparkyfitness-mcp: the user's SparkyFitness (self-hosted calorie, macro,
exercise and health tracker, https://github.com/CodeWithCJ/SparkyFitness)
for MCP clients and nixbook-shell's desktop widgets. Stdlib only.

  sparkyfitness-mcp                  the MCP server, JSON-RPC lines on stdin/stdout
  sparkyfitness-mcp configured       {"configured"}; exit 1 when not configured
  sparkyfitness-mcp credentials status|forget
  sparkyfitness-mcp credentials save|test URL
                                     the API key on stdin (empty: the saved one),
                                     checked on the server; save keeps it in the
                                     keyring and the URL in its state file
  sparkyfitness-mcp summary [DATE] [--days N]
                                     the day (food, macros, water, workouts) and
                                     the last N days (84) of activity, as
                                     JSON for the widgets
  sparkyfitness-mcp water ML [--date D]
                                     adds water drunk (the server's log_water)
  sparkyfitness-mcp call TOOL [JSON] one of the server's tools

The MCP server relays SparkyFitness's own MCP endpoint (`/mcp`, which every
server since 1.13 has: food and meals, exercises and workouts, goals, water,
weight and check-ins, sleep, fasting, reports, coaching… ~60 tools): its tool
list and calls go through as they are, so the tools are always the ones of
the server's version and the key's scope (a read-only key gets the read
tools). What this adds is the key kept out of the client's configuration.

The server is SPARKYFITNESS_URL, else the URL `credentials save` kept
($XDG_STATE_HOME/sparkyfitness-mcp/login.json); the URL of the web app
(it proxies /api and /mcp), `/api` at its end dropped. The API key
(SparkyFitness: Settings > API keys) is SPARKYFITNESS_API_KEY, else the file
SPARKYFITNESS_API_KEY_FILE names, else the keyring's service=sparkyfitness-mcp
secret (secret-tool; nixbook-shell's Settings saves it there). It is never
printed, logged, put in a tool result or on a command line.
"""

import concurrent.futures
import datetime
import hashlib
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

VERSION = "0.1.0"
SERVER_NAME = "sparkyfitness-mcp"
PROTOCOL_VERSIONS = ["2025-06-18", "2025-03-26", "2024-11-05"]
UPSTREAM_PROTOCOL = "2025-06-18"
SECRET_TOOL = "secret-tool"
SECRET_ATTRS = ["service", "sparkyfitness-mcp"]
TIMEOUT = float(os.environ.get("SPARKYFITNESS_TIMEOUT", "30"))
ACTIVE_CALORIES = "Active Calories"  # device-synced burn, not a workout
NOT_SET_UP = ("SparkyFitness isn't set up: turn it on and enter its address and an API key in "
              "Settings > Apps & accounts > SparkyFitness (or SPARKYFITNESS_URL and SPARKYFITNESS_API_KEY).")
REFUSED = ("SparkyFitness refused the API key (HTTP {code}): check it in Settings > Apps & accounts > "
           "SparkyFitness (SparkyFitness: Settings > API keys)")
STATUS_TOOL = "sparkyfitness_status"
# The tool list is fetched once an hour at most (cache_path): Claude Code
# starts this server for every message of the shell's chat, and each start
# used to fetch ~60 tools' schemas before the first word.
TOOLS_FRESH = 3600
# The widgets' activity: the whole history read once an hour (and when the
# day or the account changes), the newest sessions in between.
HISTORY_FULL_EVERY = 3600
HISTORY_RECENT = 30


class SparkyError(Exception):
    """A failure reported to the caller."""


class HttpError(SparkyError):
    def __init__(self, message, code):
        super().__init__(message)
        self.code = code


# --------------------------------------------------------------------------
# Settings and credentials
# --------------------------------------------------------------------------


def state_path():
    base = os.environ.get("XDG_STATE_HOME") or os.path.join(os.path.expanduser("~"), ".local", "state")
    return os.path.join(base, "sparkyfitness-mcp", "login.json")


def runtime_path(name):
    """A file in $XDG_RUNTIME_DIR/sparkyfitness-mcp (memory, the user's
    only, gone at logout): what is cached of the user's own data."""
    base = os.environ.get("XDG_RUNTIME_DIR") or os.path.join(os.path.expanduser("~"), ".cache")
    return os.path.join(base, "sparkyfitness-mcp", name)


def fingerprint(sp):
    """Which server and key a cache belongs to (never the key itself)."""
    return hashlib.sha256(f"{sp.url}\n{sp.key}".encode()).hexdigest()[:16]


def cache_path():
    base = os.environ.get("XDG_CACHE_HOME") or os.path.join(os.path.expanduser("~"), ".cache")
    return os.path.join(base, "sparkyfitness-mcp", "tools.json")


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


def clean_url(url):
    url = (url or "").strip().rstrip("/")
    if not url:
        return ""
    if not url.startswith(("http://", "https://")):
        raise SparkyError("the SparkyFitness address must start with http:// or https://")
    for tail in ("/api", "/mcp"):
        if url.endswith(tail):
            url = url[: -len(tail)]
    return url


def saved_url():
    saved = read_json(state_path())
    return saved.get("url", "") if isinstance(saved, dict) else ""


def server_url():
    return clean_url(os.environ.get("SPARKYFITNESS_URL", "") or saved_url())


def keyring(*args, secret=None):
    try:
        run = subprocess.run([SECRET_TOOL, *args], input=secret, capture_output=True, text=True, timeout=30,
                             stdin=None if secret is not None else subprocess.DEVNULL)
    except (OSError, subprocess.TimeoutExpired) as exc:
        return None, str(exc)
    return run, run.stderr.strip()


def load_key():
    """(key, source): env, file, keyring, or ("", None)."""
    key = os.environ.get("SPARKYFITNESS_API_KEY", "").strip()
    if key:
        return key, "env"
    path = os.environ.get("SPARKYFITNESS_API_KEY_FILE", "").strip()
    if path:
        try:
            with open(os.path.expanduser(path), encoding="utf-8") as f:
                key = f.read().strip()
        except OSError:
            key = ""
        if key:
            return key, "file"
    run, _ = keyring("lookup", *SECRET_ATTRS)
    key = run.stdout.strip() if run is not None and run.returncode == 0 else ""
    return (key, "keyring") if key else ("", None)


# --------------------------------------------------------------------------
# The SparkyFitness API: REST under /api, MCP under /mcp
# --------------------------------------------------------------------------


class Sparky:
    def __init__(self, url, key):
        self.url = clean_url(url)
        self.key = key
        self._id = 0

    def hide(self, value):
        text = str(value)
        return text.replace(self.key, "***") if self.key else text

    def _ready(self):
        if not self.url or not self.key:
            raise SparkyError(NOT_SET_UP)

    def _open(self, req):
        try:
            with urllib.request.urlopen(req, timeout=TIMEOUT) as resp:
                return resp.headers.get("Content-Type", ""), resp.read()
        except urllib.error.HTTPError as exc:
            body = exc.read()[:400].decode("utf-8", "replace")
            if exc.code in (401, 403):
                raise HttpError(REFUSED.format(code=exc.code), exc.code) from None
            if exc.code == 404:
                raise HttpError(f"SparkyFitness has no {urllib.parse.urlsplit(req.full_url).path} (HTTP 404): "
                                "is the address the web app's, and the server 1.13 or newer?", 404) from None
            try:
                body = json.loads(body).get("error") or body
            except (ValueError, AttributeError):
                pass
            raise HttpError(self.hide(f"SparkyFitness answered HTTP {exc.code}: {body}"), exc.code) from None
        except (urllib.error.URLError, OSError) as exc:
            reason = getattr(exc, "reason", exc)
            raise SparkyError(f"couldn't reach SparkyFitness at {self.url}: {reason}") from None

    def headers(self, accept="application/json"):
        return {"Authorization": f"Bearer {self.key}", "Accept": accept,
                "User-Agent": f"{SERVER_NAME}/{VERSION}"}

    def get(self, path, **query):
        self._ready()
        query = {k: v for k, v in query.items() if v is not None}
        url = f"{self.url}/api{path}" + (f"?{urllib.parse.urlencode(query)}" if query else "")
        _, body = self._open(urllib.request.Request(url, headers=self.headers()))
        try:
            return json.loads(body) if body else None
        except ValueError:
            raise SparkyError(f"SparkyFitness gave {path} an answer that isn't JSON: is the address right?") from None

    def rpc(self, method, params=None):
        """One JSON-RPC call to the server's stateless MCP endpoint."""
        self._ready()
        self._id += 1
        payload = {"jsonrpc": "2.0", "id": self._id, "method": method}
        if params is not None:
            payload["params"] = params
        headers = {**self.headers("application/json, text/event-stream"),
                   "Content-Type": "application/json", "MCP-Protocol-Version": UPSTREAM_PROTOCOL}
        req = urllib.request.Request(f"{self.url}/mcp", data=json.dumps(payload).encode(), headers=headers,
                                     method="POST")
        ctype, body = self._open(req)
        text = body.decode("utf-8", "replace")
        answer = None
        if "text/event-stream" in ctype:
            for line in text.splitlines():
                if line.startswith("data:"):
                    try:
                        msg = json.loads(line[5:].strip())
                    except ValueError:
                        continue
                    if isinstance(msg, dict) and msg.get("id") == self._id:
                        answer = msg
        else:
            try:
                answer = json.loads(text)
            except ValueError:
                answer = None
        if not isinstance(answer, dict):
            raise SparkyError("SparkyFitness's MCP endpoint gave an answer that isn't JSON-RPC: is the address right?")
        if "error" in answer:
            err = answer["error"] or {}
            raise SparkyError(self.hide(f"SparkyFitness: {err.get('message', err)}"))
        return answer.get("result") or {}

    def tools(self):
        found, cursor = [], None
        for _ in range(20):
            result = self.rpc("tools/list", {"cursor": cursor} if cursor else {})
            found += result.get("tools") or []
            cursor = result.get("nextCursor")
            if not cursor:
                break
        return found

    def call(self, name, arguments):
        return self.rpc("tools/call", {"name": name, "arguments": arguments or {}})


def client():
    return Sparky(server_url(), load_key()[0])


# --------------------------------------------------------------------------
# The widgets' view of a day
# --------------------------------------------------------------------------


def num(value):
    try:
        return float(value)
    except (TypeError, ValueError):
        return 0.0


def rounded(value, digits=0):
    value = round(num(value), digits)
    return int(value) if digits == 0 else value


def day_of(value):
    return str(value or "")[:10]


def food_totals(entries):
    """Calories and nutrients eaten: each entry's values are per serving_size,
    logged as quantity (SparkyFitness's own sumFoodEntryCalories)."""
    keys = ("calories", "protein", "carbs", "fat", "dietary_fiber", "sugars", "sodium")
    totals = dict.fromkeys(keys, 0.0)
    meals = {}
    for e in entries or []:
        factor = num(e.get("quantity")) / (num(e.get("serving_size")) or 100)
        for k in keys:
            totals[k] += num(e.get(k)) * factor
        meal = e.get("meal_type") or "Other"
        meals[meal] = meals.get(meal, 0.0) + num(e.get("calories")) * factor
    return totals, meals


def session_view(s):
    """A logged session: one exercise or a whole workout (a preset)."""
    if s.get("type") == "preset":
        exercises = s.get("exercises") or []
        return {"id": s.get("id"), "kind": "workout", "name": s.get("name") or "Workout",
                "minutes": rounded(s.get("total_duration_minutes")),
                "calories": rounded(sum(num(x.get("calories_burned")) for x in exercises)),
                "exercises": len(exercises), "sets": sum(len(x.get("sets") or []) for x in exercises),
                "date": day_of(s.get("entry_date"))}
    name = s.get("name") or (s.get("exercise_snapshot") or {}).get("name") or "Exercise"
    return {"id": s.get("id"), "kind": "exercise", "name": name, "minutes": rounded(s.get("duration_minutes")),
            "calories": rounded(s.get("calories_burned")), "exercises": 1, "sets": len(s.get("sets") or []),
            "date": day_of(s.get("entry_date")), "distance": s.get("distance")}


def is_workout(s):
    return not (s.get("type") == "individual" and s.get("name") == ACTIVE_CALORIES)


def streak_of(days):
    """Days in a row with activity, back from today (or from yesterday while
    today has none yet)."""
    active = [d["minutes"] > 0 or d["sessions"] > 0 for d in days]
    if active and not active[-1]:
        active = active[:-1]
    count = 0
    for a in reversed(active):
        if not a:
            break
        count += 1
    return count


def exercise_history(sp, start):
    """Sessions from `start` on (newest first, pages of 100)."""
    sessions = []
    for page in range(1, 11):
        answer = sp.get("/v2/exercise-entries/history", page=page, pageSize=100) or {}
        rows = answer.get("sessions") or []
        sessions += [r for r in rows if day_of(r.get("entry_date")) >= start]
        oldest = day_of(rows[-1].get("entry_date")) if rows else ""
        if not (answer.get("pagination") or {}).get("hasMore") or (oldest and oldest < start):
            break
    return sessions


def day_totals(sessions, start):
    """Workouts per day: {date: {minutes, calories, sessions}}."""
    per_day = {}
    for s in sessions:
        if not is_workout(s):
            continue
        v = session_view(s)
        if v["date"] < start:
            continue
        d = per_day.setdefault(v["date"], {"minutes": 0, "calories": 0, "sessions": 0})
        d["minutes"] += v["minutes"]
        d["calories"] += v["calories"]
        d["sessions"] += 1
    return per_day


def activity_days(sp, start):
    """Workouts per day from `start` on. The whole history is read once an
    hour, and when the day (`start`) or the server or key changes; in
    between only the newest sessions, which replace the days they cover
    whole (every day after the page's oldest), so a session synced from a
    watch, an edit or a deletion there shows at the next refresh. Kept in
    the runtime dir: totals only (minutes, calories, sessions a day)."""
    path = runtime_path("history.json")
    who = fingerprint(sp)
    cached = read_json(path)
    if not (isinstance(cached, dict) and cached.get("who") == who and cached.get("start") == start
            and time.time() - num(cached.get("full")) < HISTORY_FULL_EVERY):
        per_day = day_totals(exercise_history(sp, start), start)
        write_private(path, {"who": who, "start": start, "full": time.time(), "days": per_day})
        return per_day
    answer = sp.get("/v2/exercise-entries/history", page=1, pageSize=HISTORY_RECENT) or {}
    rows = answer.get("sessions") or []
    per_day = dict(cached.get("days") or {})
    # The page holds every session of the days after its oldest one (all of
    # them when there is no next page): those days are the page's.
    whole = not (answer.get("pagination") or {}).get("hasMore")
    oldest = "" if whole or not rows else day_of(rows[-1].get("entry_date"))
    for d in [d for d in per_day if d > oldest]:
        del per_day[d]
    per_day.update({d: v for d, v in day_totals(rows, start).items() if d > oldest})
    write_private(path, {**cached, "days": per_day})
    return per_day


def summary(sp, date, days):
    first = (datetime.date.fromisoformat(date) - datetime.timedelta(days=days - 1)).isoformat()
    with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
        today_f = pool.submit(sp.get, "/daily-summary", date=date)
        history_f = pool.submit(activity_days, sp, first)
        today = today_f.result() or {}
        per_day = history_f.result()

    goals = today.get("adjustedGoals") or today.get("goals") or {}
    base = today.get("goals") or {}
    totals, meals = food_totals(today.get("foodEntries"))
    supplements = today.get("supplementTotals") or {}
    for k in ("calories", "protein", "carbs", "fat"):
        totals[k] += num(supplements.get(k))
    balance = today.get("calorieBalance") or {}
    eaten = balance.get("eaten", totals["calories"])
    water_goal = goals.get("water_goal_ml", base.get("water_goal_ml"))

    def macro(key, goal_key=None):
        return {"eaten": rounded(totals[key]), "goal": rounded(goals.get(goal_key or key, base.get(goal_key or key)))}

    nutrition = {
        "calories": {"eaten": rounded(eaten), "goal": rounded(balance.get("goal") or goals.get("calories")),
                     "burned": rounded(balance.get("burned")), "remaining": rounded(balance.get("remaining")),
                     "progress": rounded(balance.get("progress"))},
        "protein": macro("protein"), "carbs": macro("carbs"), "fat": macro("fat"),
        "fiber": macro("dietary_fiber", "dietary_fiber"),
        "water": {"ml": rounded(today.get("waterIntake")), "goal": rounded(water_goal)},
        "meals": [{"name": k, "calories": rounded(v)} for k, v in meals.items()],
        "entries": len(today.get("foodEntries") or []),
    }

    today_sessions = [session_view(s) for s in today.get("exerciseSessions") or [] if is_workout(s)]
    per_day[date] = {"minutes": sum(s["minutes"] for s in today_sessions),
                     "calories": sum(s["calories"] for s in today_sessions), "sessions": len(today_sessions)}
    timeline = []
    for i in range(days):
        d = (datetime.date.fromisoformat(first) + datetime.timedelta(days=i)).isoformat()
        timeline.append({"date": d, **per_day.get(d, {"minutes": 0, "calories": 0, "sessions": 0})})
    week = timeline[-7:]
    activity = {
        "today": {"minutes": per_day[date]["minutes"], "calories": per_day[date]["calories"],
                  "sessions": today_sessions},
        "week": {"minutes": sum(d["minutes"] for d in week), "calories": sum(d["calories"] for d in week),
                 "sessions": sum(d["sessions"] for d in week), "days": sum(1 for d in week if d["sessions"] > 0)},
        "streak": streak_of(timeline),
        "burned": rounded(balance.get("burned")),
    }
    return {"ok": True, "date": date, "url": sp.url, "nutrition": nutrition, "activity": activity, "days": timeline}


# --------------------------------------------------------------------------
# The MCP server: SparkyFitness's own tools, relayed
# --------------------------------------------------------------------------


INSTRUCTIONS = (
    "The user's SparkyFitness: their food diary and macros, exercise and workouts (sets, reps, weights), goals, "
    "water, weight and body measurements, sleep, fasting, reports and coaching. The tools are SparkyFitness's own. "
    "Log for today unless the user names another day; log a whole gym session with one log_workout call. "
    "What they eat and weigh is personal: say it to them only.")


class RpcError(Exception):
    def __init__(self, code, message):
        super().__init__(message)
        self.code, self.message = code, message


def text(s):
    return {"type": "text", "text": s}


def error(mid, code, message):
    return {"jsonrpc": "2.0", "id": mid, "error": {"code": code, "message": message}}


STATUS_SPEC = {
    "name": STATUS_TOOL,
    "description": "Why SparkyFitness's tools aren't here: its address, its API key, or the server can't be reached.",
    "inputSchema": {"type": "object", "properties": {}},
    "annotations": {"readOnlyHint": True},
}


class Server:
    def __init__(self, sp=None):
        self.sp = sp
        self.tool_list = None
        self.problem = ""

    def client(self):
        if self.sp is None:
            self.sp = client()
        return self.sp

    def list_tools(self):
        if self.tool_list is not None:
            return self.tool_list
        sp = self.client()
        cached = read_json(cache_path())
        mine = isinstance(cached, dict) and sp.key and cached.get("who") == fingerprint(sp)
        # Fetched within the hour, for this server and key: as it was.
        if mine and time.time() - num(cached.get("at")) < TOOLS_FRESH and cached.get("tools"):
            self.tool_list = cached["tools"]
            return self.tool_list
        try:
            self.tool_list = sp.tools()
            write_private(cache_path(), {"url": sp.url, "who": fingerprint(sp), "at": time.time(),
                                         "tools": self.tool_list})
            self.problem = ""
            return self.tool_list
        except SparkyError as exc:
            self.problem = sp.hide(exc)
        # Unreachable for now: the tools it had last time, so the agent can
        # still try them (each call then says what is wrong).
        if mine:
            return (cached.get("tools") or []) + [STATUS_SPEC]
        return [STATUS_SPEC]

    def call(self, name, args):
        if name == STATUS_TOOL:
            sp = self.client()
            if not sp.url or not sp.key:
                return {"content": [text(NOT_SET_UP)], "isError": True}
            try:
                count = len(sp.tools())
            except SparkyError as exc:
                return {"content": [text(sp.hide(exc))], "isError": True}
            self.tool_list = None
            return {"content": [text(f"SparkyFitness at {sp.url} answers, with {count} tools.")]}
        try:
            return self.client().call(name, args)
        except SparkyError as exc:
            return {"content": [text(self.client().hide(exc))], "isError": True}

    def handle(self, msg):
        if not isinstance(msg, dict):
            return error(None, -32600, "invalid request")
        mid = msg.get("id")
        if mid is None:
            return None
        try:
            result = self.dispatch(msg.get("method"), msg.get("params") or {})
        except RpcError as exc:
            return error(mid, exc.code, exc.message)
        return {"jsonrpc": "2.0", "id": mid, "result": result}

    def dispatch(self, method, params):
        if method == "initialize":
            asked = params.get("protocolVersion")
            return {"protocolVersion": asked if asked in PROTOCOL_VERSIONS else PROTOCOL_VERSIONS[0],
                    "capabilities": {"tools": {"listChanged": False}},
                    "serverInfo": {"name": SERVER_NAME, "title": "SparkyFitness", "version": VERSION},
                    "instructions": INSTRUCTIONS}
        if method == "ping":
            return {}
        if method == "tools/list":
            return {"tools": self.list_tools()}
        if method == "tools/call":
            args = params.get("arguments") or {}
            if not isinstance(args, dict):
                return {"content": [text("arguments must be an object")], "isError": True}
            return self.call(params.get("name"), args)
        raise RpcError(-32601, f"method not found: {method}")


def serve():
    server = Server()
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
# The CLI, for nixbook-shell's Settings and widgets
# --------------------------------------------------------------------------


def out(obj, code=0):
    print(json.dumps(obj, ensure_ascii=False))
    sys.exit(code)


def fail(sp, exc):
    out({"ok": False, "error": sp.hide(exc) if sp else str(exc)}, 1)


def stdin_line():
    return "" if sys.stdin is None or sys.stdin.isatty() else sys.stdin.readline().strip()


def status():
    key, source = load_key()
    return {"ok": True, "has_key": bool(key), "key_source": source, "url": server_url() or None}


def check(url, key):
    sp = Sparky(url, key)
    try:
        today = datetime.date.today().isoformat()
        day = sp.get("/daily-summary", date=today) or {}
        tools = sp.tools()
    except SparkyError as exc:
        fail(sp, exc)
    writes = [t["name"] for t in tools if not (t.get("annotations") or {}).get("readOnlyHint")]
    return {"server": sp.url, "tools": len(tools), "readOnly": not writes,
            "calorieGoal": rounded(((day.get("goals") or {}).get("calories")))}


def credentials(args):
    if args == ["status"]:
        out(status())
    if args == ["forget"]:
        run, err = keyring("clear", *SECRET_ATTRS)
        if run is None:
            out({"ok": False, "error": f"couldn't reach the keyring: {err}"}, 1)
        try:
            os.remove(state_path())
        except OSError:
            pass
        out(status())
    if len(args) == 2 and args[0] in ("save", "test"):
        try:
            url = clean_url(args[1])
        except SparkyError as exc:
            out({"ok": False, "error": str(exc)}, 1)
        if not url:
            out({"ok": False, "error": "the SparkyFitness address is needed"}, 1)
        new_key = stdin_line()
        key = new_key or load_key()[0]
        if not key:
            out({"ok": False, "error": "an API key is needed (SparkyFitness: Settings > API keys)"}, 1)
        result = check(url, key)
        if args[0] == "save":
            if new_key:
                keyring("clear", *SECRET_ATTRS)
                run, err = keyring("store", "--label=SparkyFitness API key (sparkyfitness-mcp)", *SECRET_ATTRS,
                                   "kind", "apikey", secret=new_key)
                if run is None or run.returncode != 0:
                    out({"ok": False, "error": f"couldn't save it in the keyring: {err}".replace(new_key, "***")}, 1)
            write_private(state_path(), {"url": url})
        out({**status(), "url": url, "has_key": True, **result})
    out({"ok": False, "error": "usage: sparkyfitness-mcp credentials status | save URL | test URL (key on stdin) | forget"}, 1)


def option(args, name, default=None):
    if name in args:
        i = args.index(name)
        if i + 1 >= len(args):
            out({"ok": False, "error": f"{name} needs a value"}, 1)
        value = args[i + 1]
        del args[i:i + 2]
        return value
    return default


def a_date(value):
    try:
        return datetime.date.fromisoformat(value).isoformat()
    except (TypeError, ValueError):
        out({"ok": False, "error": f"not a date (YYYY-MM-DD): {value}"}, 1)


def main():
    args = sys.argv[1:]
    cmd, rest = (args[0], args[1:]) if args else ("serve", [])
    if cmd == "credentials":
        credentials(rest)
    if cmd == "configured":
        st = status()
        ok = bool(st["has_key"] and st["url"])
        out({"configured": ok}, 0 if ok else 1)
    if cmd == "serve":
        serve()
        return
    if cmd in ("--version", "version"):
        print(VERSION)
        return
    sp = client()
    try:
        if cmd == "summary":
            days = int(option(rest, "--days", "84"))
            date = a_date(rest[0]) if rest else datetime.date.today().isoformat()
            out(summary(sp, date, max(7, min(days, 366))))
        if cmd == "water" and len(rest) >= 1:
            date = a_date(option(rest, "--date", datetime.date.today().isoformat()))
            ml = num(rest[0])
            if not 0 < ml <= 5000:
                out({"ok": False, "error": "the amount of water must be 1 to 5000 ml"}, 1)
            result = sp.call("sparky_manage_food", {"action": "log_water", "amount_ml": ml, "entry_date": date})
            said = "\n".join(c.get("text", "") for c in result.get("content") or [] if c.get("type") == "text").strip()
            if result.get("isError"):
                out({"ok": False, "error": said or "SparkyFitness didn't log the water"}, 1)
            out({"ok": True, "ml": ml, "date": date, "message": said})
        if cmd == "call" and len(rest) in (1, 2):
            try:
                arguments = json.loads(rest[1]) if len(rest) == 2 else {}
            except ValueError:
                out({"ok": False, "error": "the arguments must be JSON"}, 1)
            result = sp.call(rest[0], arguments)
            out({"ok": not result.get("isError"), **result}, 1 if result.get("isError") else 0)
    except SparkyError as exc:
        fail(sp, exc)
    sys.stderr.write("usage: sparkyfitness-mcp [serve] | configured | credentials … | summary [DATE] [--days N] | "
                     "water ML [--date D] | call TOOL [JSON]\n")
    sys.exit(2)


if __name__ == "__main__":
    main()
