# Part of nixbook-desktop-mcp (see ../desktop-mcp.py). The parts run in
# order in one module namespace, as one file: a name defined in any part
# is visible in every other, and tests may replace any function.
#
# run_script: "code mode". Every tool call of an agent is a round trip:
# the model re-reads its whole conversation for each, and every reply stays
# in it for every later step (DAI's transcripts, 2026-11: 77M tokens re-read
# from the cache against 0.9M written; the conversations of 5 calls or more,
# a quarter of them, 91% of it). A script does that work in one step: it
# calls the tools itself, in a loop if need be, and only what it prints
# comes back to the model.
#
# The script is Python, run by bubblewrap with nothing of the machine but
# the Nix store and an empty /tmp: no network, no home, no session bus, no
# Wayland. Its only way out is a pipe to this server: tools.NAME(**args)
# (this server's tools) and servers.NAME.TOOL(**args) (the side panel's
# other MCP servers, as the chat has them: assistant_servers), each call
# going through what the model's own calls go through: the tool groups, the pause, the privacy
# mask, the audit log, the rate limit, the tools' own asking (ask_user_yes)
# and, in the shell's sessions, the trust ladder (the helper's /trust, as
# Claude Code's hook would ask it: NIXBOOK_DESKTOP_MCP_TRUST_URL/TOKEN).

import collections

SCRIPT_TIMEOUT = 180
SCRIPT_TIMEOUT_MAX = 900
SCRIPT_CALLS_MAX = 300
SCRIPT_OUTPUT_MAX = 30000
SCRIPT_CODE_MAX = 40000
SCRIPT_MEMORY = 1 << 30
SCRIPT_RESULT_MAX = 2_000_000
SCRIPT_TMP_MAX = 64 << 20
# Processes the script may start beyond the user's own (no fork loop).
SCRIPT_PROCS = 64
# Not from a script: itself, and what only a person at the model's side
# should see (pictures go nowhere from here).
SCRIPT_REFUSED = {"run_script"}

# The script's side: the RPC over its stdin/stdout, print() kept apart.
SCRIPT_BOOT = r'''
import io, json, sys
_rpc_in, _rpc_out = sys.stdin, sys.__stdout__
_printed = io.StringIO()
sys.stdout = _printed
sys.stdin = io.StringIO("")

class ToolError(Exception):
    """A tool refused or failed: its message (a step the user said no to too)."""

def _ask(msg):
    _rpc_out.write(json.dumps(msg) + "\n")
    _rpc_out.flush()
    line = _rpc_in.readline()
    if not line:
        raise SystemExit("the server went away")
    reply = json.loads(line)
    if "error" in reply:
        raise ToolError(reply["error"])
    return reply.get("ok")

class _Tools:
    def __getattr__(self, name):
        if name.startswith("_"):
            raise AttributeError(name)
        return lambda **args: _ask({"op": "call", "name": name, "args": args})
    def __call__(self, name, **args):
        return _ask({"op": "call", "name": name, "args": args})
    def catalog(self):
        """[{name, description}]: this server's tools the script may call."""
        return _ask({"op": "catalog"})
    def describe(self, *names):
        """This server's tools' signatures and descriptions as text."""
        return _ask({"op": "describe", "server": "", "names": list(names)})

def search(words):
    """The tools (this server's and the other servers') about these words, as signatures."""
    return _ask({"op": "search", "query": str(words)})

class _Server:
    def __init__(self, server):
        self._server = server
    def __getattr__(self, tool):
        if tool.startswith("_"):
            raise AttributeError(tool)
        return lambda **args: _ask({"op": "mcp", "server": self._server, "tool": tool, "args": args})
    def __call__(self, tool, **args):
        return _ask({"op": "mcp", "server": self._server, "tool": tool, "args": args})
    def tools(self):
        """[{name, description, arguments}]: the server's tools and what they take."""
        return _ask({"op": "tools", "server": self._server})
    def describe(self, *names):
        """Its tools' signatures and descriptions as text (all without names)."""
        return _ask({"op": "describe", "server": self._server, "names": list(names)})

class _Servers:
    def __getattr__(self, server):
        if server.startswith("_"):
            raise AttributeError(server)
        return _Server(server)
    def __getitem__(self, server):
        return _Server(server)
    def list(self):
        """The other MCP servers the script may call, by name."""
        return _ask({"op": "servers"})

tools, servers = _Tools(), _Servers()
_code = json.loads(_rpc_in.readline())["code"]
_error = None
try:
    exec(compile(_code, "<script>", "exec"), {"__name__": "__script__", "tools": tools, "servers": servers,
                                              "search": search, "ToolError": ToolError})
except SystemExit:
    pass
except BaseException as e:
    import traceback
    tb = traceback.extract_tb(e.__traceback__)
    where = next((f"line {f.lineno}" for f in reversed(tb) if f.filename == "<script>"), "")
    _error = f"{type(e).__name__}: {e}" + (f" ({where})" if where else "")
_rpc_out.write(json.dumps({"op": "done", "printed": _printed.getvalue()[:200000], "error": _error}) + "\n")
_rpc_out.flush()
'''


def script_sandbox():
    """How the script runs: bubblewrap with nothing but the Nix store, or
    (NIXBOOK_DESKTOP_MCP_SCRIPT_UNSANDBOXED=1, the tests: a CI runner may
    have no user namespaces) a plain isolated Python."""
    py = [sys.executable, "-I", "-S", "-c", SCRIPT_BOOT]
    if os.environ.get("NIXBOOK_DESKTOP_MCP_SCRIPT_UNSANDBOXED") == "1":
        return py
    bwrap = shutil.which("bwrap")
    if not bwrap:
        raise ToolError("run_script needs bubblewrap (bwrap), which isn't installed: make the calls one by one")
    return [bwrap, "--unshare-all", "--die-with-parent", "--new-session",
            # /tmp holds at most 64 MB (a tmpfs is memory, beyond RLIMIT_AS).
            "--ro-bind", "/nix/store", "/nix/store", "--proc", "/proc", "--dev", "/dev",
            "--size", str(SCRIPT_TMP_MAX), "--tmpfs", "/tmp",
            "--clearenv", "--setenv", "HOME", "/tmp", "--setenv", "PATH", "/nonexistent", "--setenv", "LANG", "C.UTF-8",
            "--chdir", "/tmp", "--", *py]


def user_processes():
    """How many tasks the user has: RLIMIT_NPROC counts every thread of
    every process of theirs (a desktop's are thousands), not processes."""
    uid, n = os.getuid(), 0
    for e in os.scandir("/proc"):
        if e.name.isdigit():
            with contextlib.suppress(OSError):
                if e.stat().st_uid == uid:
                    n += len(os.listdir(f"/proc/{e.name}/task"))
    return n


def script_limits(seconds):
    procs = user_processes() + SCRIPT_PROCS

    def apply():
        import resource
        for what, value in ((resource.RLIMIT_AS, SCRIPT_MEMORY), (resource.RLIMIT_CPU, seconds + 5),
                            (resource.RLIMIT_FSIZE, 64 << 20), (resource.RLIMIT_NOFILE, 64),
                            (resource.RLIMIT_NPROC, procs)):
            try:
                resource.setrlimit(what, (value, value))
            except (ValueError, OSError):
                pass
    return apply


def script_value(content):
    """A tool's reply as the script gets it: the JSON of its text, else the
    text; a picture is only said."""
    parts = []
    for c in content or []:
        if not isinstance(c, dict):
            continue
        if c.get("type") == "text":
            parts.append(c.get("text") or "")
        elif c.get("type") == "image":
            parts.append("[a picture: scripts get none; take the screenshot as its own call]")
    if len(parts) == 1:
        try:
            return json.loads(parts[0])
        except ValueError:
            return parts[0]
    out = []
    for p in parts:
        try:
            out.append(json.loads(p))
        except ValueError:
            out.append(p)
    return out if out else None


def script_trust(server, tool, args):
    """The trust ladder for one step of a script, in the shell's sessions:
    the helper's /trust answers as it does Claude Code's hook (reads go on,
    `tell` is shown after, `ask` waits for the user's Allow). Not reached
    (no shell, the helper down): the step goes on, as the hook would."""
    url, token = os.environ.get("NIXBOOK_DESKTOP_MCP_TRUST_URL"), os.environ.get("NIXBOOK_DESKTOP_MCP_TRUST_TOKEN")
    if not url or not token or not url.startswith("http://127.0.0.1:"):
        return
    event = {"hook_event_name": "PreToolUse", "tool_name": f"mcp__{server}__{tool}", "tool_input": args,
             "session_id": os.environ.get("NIXBOOK_DESKTOP_MCP_SESSION", "")}
    import urllib.request
    req = urllib.request.Request(url, data=json.dumps(event).encode(), method="POST",
                                 headers={"Content-Type": "application/json", "Authorization": f"Bearer {token}"})
    try:
        with urllib.request.urlopen(req, timeout=TRUST_ASK_TIMEOUT + 30) as r:
            answer = json.loads(r.read() or b"{}")
    except (OSError, ValueError) as e:
        log(f"run_script: trust: {e!r}")
        return
    out = (answer or {}).get("hookSpecificOutput") or {}
    if out.get("permissionDecision") == "deny":
        raise ToolError(out.get("permissionDecisionReason") or "Not done: the user said no.")


class ScriptServers:
    """The side panel's other MCP servers a script talks to (as the chat has
    them, read once for the script): each started once, kept for the
    script, stopped at its end."""

    def __init__(self):
        self.procs = {}
        self._servers = None

    @property
    def servers(self):
        if self._servers is None:
            self._servers = assistant_servers()
        return self._servers

    def running(self, name):
        servers = self.servers
        if name not in servers:
            raise ToolError(f"no MCP server {name!r} here" + (f" (there are: {', '.join(sorted(servers))})"
                                                                  if servers else ""))
        s = self.procs.get(name)
        if s is None or s["proc"].poll() is not None:
            s = self.start(name, servers[name])
        return s

    def call(self, name, tool_name, args, timeout=120):
        s = self.running(name)
        s["id"] += 1
        msg = {"jsonrpc": "2.0", "id": s["id"], "method": "tools/call", "params": {"name": tool_name, "arguments": args}}
        reply = self.exchange(s, msg, timeout)
        if reply.get("error"):
            raise ToolError(f"{name} refused: {short(str(reply['error'].get('message')), 300)}")
        res = reply.get("result") or {}
        return res.get("content") or [], bool(res.get("isError"))

    def tools(self, name, timeout=60):
        """The server's tools: name, description, argument schema."""
        s = self.running(name)
        found, cursor = [], None
        for _ in range(10):
            s["id"] += 1
            msg = {"jsonrpc": "2.0", "id": s["id"], "method": "tools/list", "params": {"cursor": cursor} if cursor else {}}
            reply = self.exchange(s, msg, timeout)
            if reply.get("error"):
                raise ToolError(f"{name} refused: {short(str(reply['error'].get('message')), 300)}")
            res = reply.get("result") or {}
            found += [{"name": t.get("name"), "description": t.get("description") or "",
                       "arguments": t.get("inputSchema") or {}} for t in res.get("tools") or [] if isinstance(t, dict)]
            cursor = res.get("nextCursor")
            if not cursor:
                break
        return found

    def start(self, name, server):
        env = server_env(server)
        try:
            proc = subprocess.Popen([server["command"], *[str(a) for a in server.get("args") or []]],
                                    stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                                    text=True, env=env)
        except OSError as e:
            raise ToolError(f"the MCP server {name} didn't start: {e}")
        s = {"proc": proc, "id": 1}
        self.procs[name] = s
        self.exchange(s, {"jsonrpc": "2.0", "id": 1, "method": "initialize",
                          "params": {"protocolVersion": PROTOCOL_VERSIONS[0], "capabilities": {},
                                     "clientInfo": {"name": "nixbook-run-script", "version": VERSION}}}, 30)
        proc.stdin.write(json.dumps({"jsonrpc": "2.0", "method": "notifications/initialized"}) + "\n")
        proc.stdin.flush()
        return s

    def exchange(self, s, msg, timeout):
        proc, got = s["proc"], {}

        def talk():
            try:
                proc.stdin.write(json.dumps(msg) + "\n")
                proc.stdin.flush()
                for line in proc.stdout:
                    try:
                        reply = json.loads(line)
                    except ValueError:
                        continue
                    if reply.get("id") == msg["id"]:
                        got["reply"] = reply
                        return
            except (OSError, ValueError):
                pass

        worker = threading.Thread(target=talk, daemon=True)
        worker.start()
        worker.join(timeout)
        if "reply" not in got:
            proc.kill()
            raise ToolError("the MCP server gave no answer" + (" in time" if worker.is_alive() else ""))
        return got["reply"]

    def close(self):
        for s in self.procs.values():
            try:
                s["proc"].stdin.close()
                s["proc"].wait(3)
            except (OSError, subprocess.TimeoutExpired):
                s["proc"].kill()


def call_script(ctx, args, session=None):
    """run_script outside call_tool_now's lock (its calls take it, one by
    one): the same checks around it."""
    if not isinstance(args, dict):
        args = {}
    if "run_script" not in enabled_tools(ctx.cfg):
        raise KeyError("run_script")
    if ai_policy() == 0:
        audit(ctx.client, "run_script", {}, "AI off")
        return [text("refused: the user turned AI features off (Settings > Assistant > AI features)")], True
    if args.get("help") is True:
        return [text(guide_text("run_script"))], False
    try:
        paused = is_paused()
    except ToolError as e:
        return [text(f"refused: {e}")], True
    if paused:
        audit(ctx.client, "run_script", {}, "paused")
        return [text("refused: desktop control is paused by the user (`nixbook-desktop-mcp resume` to allow it again)")], True
    ctx.session = session
    logged = {"lines": len(str(args.get("code") or "").splitlines())}
    try:
        content = t_run_script(ctx, args)
    except ToolError as e:
        audit(ctx.client, "run_script", logged, f"error: {e}")
        return [text(mask_text(str(e)) if privacy_on() else str(e))], True
    except Exception as e:  # a bug here must not kill the server
        audit(ctx.client, "run_script", logged, f"crash: {e!r}")
        log(f"run_script: {e!r}")
        return [text(mask_text(f"internal error: {e}") if privacy_on() else f"internal error: {e}")], True
    audit(ctx.client, "run_script", logged, "ok")
    count_use("tools", "run_script")
    # The script only ever held masked values; masked again all the same,
    # as every reply that reaches the model, without counting the names
    # again (each reply was counted when it was masked).
    if privacy_on():
        content = mask_obj(content, privacy_vocab(), learn=False)
    return content, False


def script_step(ctx, msg, others):
    """One call of the script: (value, None) or (None, why)."""
    op = msg.get("op")
    args = msg.get("args") if isinstance(msg.get("args"), dict) else {}
    if op == "call":
        name = str(msg.get("name") or "")
        if name in SCRIPT_REFUSED:
            return None, f"{name} can't be called from a script"
        if name not in TOOLS:
            name, args = resolve_alias(name, args)
        if name not in enabled_tools(ctx.cfg):
            return None, f"no tool {name!r} (or its group is turned off); tools.tool_help(name=...) gives a tool's guide"
        if not trust_reads(name, args, True):
            try:
                script_trust("desktop", name, args)
            except ToolError as e:
                return None, str(e)
        try:
            content, failed = call_tool(ctx, name, args, getattr(ctx, "session", None))
        except KeyError:
            return None, f"no tool {name!r}"
        value = script_value(content)
        if failed:
            return None, value if isinstance(value, str) else json.dumps(value, ensure_ascii=False)
        return value, None
    if op == "catalog":
        return [{"name": n, "description": t["spec"]["description"]} for n, t in sorted(enabled_tools(ctx.cfg).items())
                if n not in SCRIPT_REFUSED and not t.get("hidden")], None
    if op == "servers":
        return sorted(others.servers), None
    if op == "search":
        return code_search(ctx, msg.get("query") or "", others), None
    if op == "describe":
        server = str(msg.get("server") or "")
        names = [str(n) for n in msg.get("names") or [] if isinstance(n, str)][:20]
        if not server:
            enabled = enabled_tools(ctx.cfg)
            picked = names or sorted(n for n, t in enabled.items() if not t.get("hidden") and n not in SCRIPT_REFUSED)
            out = []
            for n in picked:
                if n not in enabled:
                    out.append(f"tools.{n}: no such tool")
                    continue
                desc, schema = enabled[n]["guide"] or (enabled[n]["spec"]["description"], enabled[n]["spec"]["inputSchema"])
                out.append(code_describe("tools.", n, schema, desc))
            return "\n\n".join(out), None
        if not re.fullmatch(r"[\w.-]{1,64}", server):
            return None, "servers.NAME.describe(): a server's name"
        try:
            found = others.tools(server)
        except ToolError as e:
            return None, mask_text(str(e)) if privacy_on() else str(e)
        keep_server_tools(server, others.servers[server], found)
        by = {t.get("name"): t for t in found if isinstance(t, dict)}
        out = [code_describe(server_ref(server) + ".", n, by[n].get("arguments"), by[n].get("description"))
               if n in by else f"{server_ref(server)}.{n}: no such tool" for n in (names or list(by))]
        text_ = "\n\n".join(out)
        return (mask_text(text_) if privacy_on() else text_), None
    if op == "tools":
        server = str(msg.get("server") or "")
        if not re.fullmatch(r"[\w.-]{1,64}", server):
            return None, "servers.NAME.tools(): a server's name"
        try:
            found = others.tools(server)
        except ToolError as e:
            return None, mask_text(str(e)) if privacy_on() else str(e)
        keep_server_tools(server, others.servers[server], found)
        return (mask_obj(found, privacy_vocab(), learn=False) if privacy_on() else found), None
    if op == "mcp":
        server, tool_name = str(msg.get("server") or ""), str(msg.get("tool") or "")
        if not re.fullmatch(r"[\w.-]{1,64}", server) or not re.fullmatch(r"[\w.-]{1,128}", tool_name):
            return None, "servers.NAME.TOOL(...): a server's name and one of its tools"
        if ai_policy() == 0:
            return None, "refused: the user turned AI features off"
        if not trust_reads(tool_name, args, False):
            try:
                script_trust(server, tool_name, args)
            except ToolError as e:
                return None, str(e)
        real = unmask_obj(args) if privacy_on() else args
        try:
            content, failed = others.call(server, tool_name, real)
        except ToolError as e:
            audit(ctx.client, f"{server}__{tool_name}", {}, "error")
            # A server's refusal may quote what it was given: the real values.
            return None, mask_text(str(e)) if privacy_on() else str(e)
        audit(ctx.client, f"{server}__{tool_name}", {}, "error" if failed else "ok")
        if privacy_on():
            content = mask_obj(content, privacy_vocab(), paper=server in PAPER_SERVERS)
        value = script_value(content)
        if failed:
            return None, value if isinstance(value, str) else json.dumps(value, ensure_ascii=False)
        return value, None
    return None, "unknown request"


def run_script(ctx, code, seconds):
    """Runs the script; (printed, error, calls by name). Its pipes are read
    and written without blocking, the deadline checked at every wait: a
    script that writes half a line and sleeps, writes without end, or stops
    reading its replies can't hold the call past its time or fill memory."""
    import codecs
    import select
    import tempfile
    calls, others = collections.Counter(), ScriptServers()
    # A file, not a pipe: a script writing to stderr can't fill it and stall.
    errfile = tempfile.TemporaryFile(mode="w+")
    proc = subprocess.Popen(script_sandbox(), stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=errfile,
                            preexec_fn=script_limits(seconds), close_fds=True)
    deadline = time.monotonic() + seconds
    out_fd, in_fd = proc.stdout.fileno(), proc.stdin.fileno()
    os.set_blocking(out_fd, False)
    os.set_blocking(in_fd, False)
    decoder = codecs.getincrementaldecoder("utf-8")("replace")

    def left():
        rest = deadline - time.monotonic()
        if rest <= 0:
            raise ToolError(f"the script ran out of time ({seconds} s): make it do less, or give it a longer timeout")
        return rest

    def send(text_out):
        data = (text_out + "\n").encode()
        while data:
            _, ready, _ = select.select([], [in_fd], [], min(left(), 1.0))
            if not ready:
                if proc.poll() is not None:
                    raise BrokenPipeError
                continue
            try:
                data = data[os.write(in_fd, data):]
            except BlockingIOError:
                continue

    done = None
    buf = ""
    try:
        send(json.dumps({"code": code}))
        while done is None:
            while "\n" not in buf:
                ready, _, _ = select.select([out_fd], [], [], min(left(), 1.0))
                if not ready:
                    if proc.poll() is not None:
                        break
                    continue
                try:
                    chunk = os.read(out_fd, 1 << 16)
                except BlockingIOError:
                    continue
                if not chunk:
                    break
                buf += decoder.decode(chunk)
                if len(buf) > SCRIPT_RESULT_MAX and "\n" not in buf:
                    raise ToolError("the script sent too much at once")
            if "\n" not in buf:
                break  # it ended
            line, buf = buf.split("\n", 1)
            if len(line) > SCRIPT_RESULT_MAX:
                raise ToolError("the script sent too much at once")
            try:
                msg = json.loads(line)
            except ValueError:
                continue
            if msg.get("op") == "done":
                done = msg
                break
            if sum(calls.values()) >= SCRIPT_CALLS_MAX:
                reply = {"error": f"more than {SCRIPT_CALLS_MAX} calls in one script: split the work"}
            else:
                label = (msg.get("name") if msg.get("op") == "call" else
                         f"{msg.get('server')}.{msg.get('tool')}" if msg.get("op") == "mcp" else str(msg.get("op")))
                calls[str(label)[:80]] += 1
                value, why = script_step(ctx, msg, others)
                reply = {"error": why} if why is not None else {"ok": value}
            try:
                data = json.dumps(reply, ensure_ascii=False)
            except (TypeError, ValueError):
                data = json.dumps({"ok": str(reply.get("ok"))})
            if len(data) > SCRIPT_RESULT_MAX:
                data = json.dumps({"error": "that reply was too big for a script (more than 2 MB)"})
            send(data)
    except (BrokenPipeError, OSError):
        pass
    finally:
        others.close()
        if proc.poll() is None:
            proc.kill()
        proc.wait()
        try:
            errfile.seek(0)
            stderr = errfile.read()[-600:]
        except (OSError, ValueError):
            stderr = ""
        errfile.close()
    if done is None:
        why = (stderr or "").strip().splitlines()[-1:] or ["it ended without a word"]
        raise ToolError(f"the script stopped: {short(why[0], 300)}")
    return done.get("printed") or "", done.get("error"), calls


@tool(
    "run_script",
    "observe",
    "Code mode: run a short Python script that calls the tools itself, for any work of several calls (a loop over "
    "playlists, windows, mails, events, notes…, reading many things to act on a few, a chain of steps). Only what it "
    "print()s comes back to you, so it costs one step instead of one per call: prefer it whenever a task takes 3 "
    "calls or more and you don't need to see each answer to decide the next. In the script: tools.NAME(**args) "
    "calls this server's tool NAME with the same arguments as a direct call (tools.youtube_music_player(action="
    "\"playlists\"), tools.list_windows(), tools.mail(action=\"unread\")…) and returns its answer as Python values "
    "(the JSON parsed, else the text); servers.SERVER.TOOL(**args) calls any other MCP server you have (your "
    "mcp__SERVER__TOOL tools: servers.jellyfin.search(query=\"…\"), servers.sparkyfitness.sparky_get_day_status()…). "
    "A refused or failed call raises ToolError (catch it to go on). No need to look tools up first: "
    "tools.catalog() lists this server's tools, servers.list() the other servers, servers.SERVER.tools() a "
    "server's tools with their arguments, tools.tool_help(name=\"…\") a tool's full guide. Python's standard library, no network, no files, no "
    "pictures (take screenshots as their own call). Each call is checked as yours would be: what sends, pays or "
    "deletes still asks the user. Print a short summary, not raw dumps.",
    obj({
        "code": {"type": "string", "description": "the Python script"},
        "timeout": {"type": "integer", "description": f"seconds it may take (default {SCRIPT_TIMEOUT}, at most {SCRIPT_TIMEOUT_MAX})"},
    }, ["code"]),
)
def t_run_script(ctx, args):
    code = args.get("code")
    if not isinstance(code, str) or not code.strip():
        raise ToolError("`code`: the Python script to run")
    if len(code) > SCRIPT_CODE_MAX:
        raise ToolError(f"`code`: at most {SCRIPT_CODE_MAX} characters")
    seconds = args.get("timeout", SCRIPT_TIMEOUT)
    if not isinstance(seconds, int) or isinstance(seconds, bool) or not 1 <= seconds <= SCRIPT_TIMEOUT_MAX:
        raise ToolError(f"`timeout`: 1 to {SCRIPT_TIMEOUT_MAX} seconds")
    printed, error, calls = run_script(ctx, code, seconds)
    n = sum(calls.values())
    head = f"{n} call{'s' if n != 1 else ''}" + (": " + ", ".join(f"{k}×{v}" if v > 1 else k for k, v in calls.most_common(12))
                                                   if n else "")
    out = printed if len(printed) <= SCRIPT_OUTPUT_MAX else (
        printed[:SCRIPT_OUTPUT_MAX] + f"\n… ({len(printed) - SCRIPT_OUTPUT_MAX} more characters cut: print less)")
    parts = [text(f"({head})"), text(out or "(it printed nothing)")]
    if error:
        parts.append(text(f"The script failed: {error}"))
    return parts


# --------------------------------------------------------------------------
# Code mode as the only way in (NIXBOOK_DESKTOP_MCP_CODE_MODE=1: the shell's
# DAI with ai.claudeCode.codeMode), after Cloudflare's Code Mode: the model
# is given one tool, run_script, whose description is the whole API as
# Python signatures, this server's tools and every other MCP server's (the
# chat's, reached only from scripts: Claude Code isn't given them). Nothing
# to look up (no ToolSearch round trip, no deferred names), intermediate
# answers stay in the script. Measured on 84 tools: the index ~16k
# characters against ~18k for the 20 tools loaded up front before, plus the
# deferred names and every other server's. The tools that answer with a
# picture stay direct (a script gets no pictures).
# --------------------------------------------------------------------------

CODE_MODE_DIRECT = ("screenshot", "page_screenshot")
# Other servers' tool lists, kept a day per server (command, arguments and
# environment): asking each at every message would start them all.
SERVER_TOOLS_TTL = 86400
SERVER_TOOLS_WAIT = 10
CODE_SUMMARY_MAX = 110
# Optional arguments shown per tool (the rest: "…", in its guide).
CODE_OPTIONAL_MAX = 8


def code_mode():
    return os.environ.get("NIXBOOK_DESKTOP_MCP_CODE_MODE") == "1"


def code_summary(description):
    """A tool's description cut to its first sentence."""
    d = re.sub(r"\s+", " ", str(description or "")).strip()
    m = re.match(r"(.{12,%d}?[.;:!?])(\s|$)" % CODE_SUMMARY_MAX, d)
    s = m.group(1) if m else (d if len(d) <= CODE_SUMMARY_MAX else d[:CODE_SUMMARY_MAX - 1].rstrip() + "…")
    return s.rstrip(".;:")


def code_type(p):
    """A JSON schema property as a short Python-ish type."""
    if not isinstance(p, dict):
        return "Any"
    if p.get("enum"):
        vals = [json.dumps(e, ensure_ascii=False) for e in p["enum"]]
        return "|".join(vals[:12]) + ("|…" if len(vals) > 12 else "")
    t = p.get("type") or ("dict" if p.get("properties") else "Any")
    names = {"string": "str", "integer": "int", "number": "float", "boolean": "bool", "array": "list",
             "object": "dict", "null": "None"}
    if isinstance(t, list):
        return "|".join(names.get(x, str(x)) for x in t)
    if t == "array" and isinstance(p.get("items"), dict) and p["items"].get("type") in ("string", "integer", "number"):
        return f"list[{names[p['items']['type']]}]"
    return names.get(t, str(t))


def code_signature(prefix, name, schema, description):
    schema = schema if isinstance(schema, dict) else {}
    req = set(schema.get("required") or [])
    args, optional, more = [], 0, False
    for k, p in (schema.get("properties") or {}).items():
        if k in ("help", "screenshot_after", "wait_ms"):
            continue
        if k not in req:
            optional += 1
            if optional > CODE_OPTIONAL_MAX:
                more = True
                continue
        args.append(f"{k}{'' if k in req else '?'}: {code_type(p)}")
    if more:
        args.append("…")
    summary = code_summary(description)
    return f"{prefix}{name}({', '.join(args)})" + (f"  # {summary}" if summary else "")


def server_key(server):
    return hashlib.sha256(json.dumps([server.get("command"), server.get("args") or [], server.get("env") or {}],
                                     sort_keys=True).encode()).hexdigest()[:24]


def server_tools_path():
    base = os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")
    return os.path.join(base, "nixbook-desktop-mcp", "server-tools.json")


def read_server_tools():
    try:
        with open(server_tools_path(), encoding="utf-8") as f:
            data = json.load(f)
        return data if isinstance(data, dict) else {}
    except (OSError, ValueError):
        return {}


def keep_server_tools(name, server, found):
    """Remembers a server's tools (its tools() in a script, the index)."""
    path = server_tools_path()
    try:
        os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
        with open(path + ".lock", "a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            data = read_server_tools()
            data[server_key(server)] = {"name": name, "at": int(time.time()), "tools": found}
            # Only what still exists: a server whose settings changed has a new key.
            now = time.time()
            data = {k: v for k, v in data.items() if isinstance(v, dict) and now - v.get("at", 0) < 7 * SERVER_TOOLS_TTL}
            tmp = path + f".{os.getpid()}"
            with open(tmp, "w", encoding="utf-8") as f:
                json.dump(data, f, ensure_ascii=False)
            os.replace(tmp, path)
    except OSError as e:
        log(f"code mode: server tools: {e!r}")


def other_servers_tools(servers):
    """{name: [tools] or None}: each server's tools from the day's copy, the
    missing ones asked together (SERVER_TOOLS_WAIT at most; one that doesn't
    answer is listed without them, its copy kept if any)."""
    kept, out, ask = read_server_tools(), {}, []
    now = time.time()
    for name, server in servers.items():
        entry = kept.get(server_key(server))
        if isinstance(entry, dict) and isinstance(entry.get("tools"), list):
            out[name] = entry["tools"]
            if now - entry.get("at", 0) < SERVER_TOOLS_TTL:
                continue
        else:
            out[name] = None
        ask.append(name)

    def fetch(name):
        others = ScriptServers()
        others._servers = servers
        try:
            found = others.tools(name, timeout=SERVER_TOOLS_WAIT)
            out[name] = found
            keep_server_tools(name, servers[name], found)
        except Exception as e:  # a server that fails mustn't take the list with it
            log(f"code mode: {name}: {e!r}")
        finally:
            others.close()

    workers = [threading.Thread(target=fetch, args=(n,), daemon=True) for n in ask]
    for w in workers:
        w.start()
    deadline = time.monotonic() + SERVER_TOOLS_WAIT + 2
    for w in workers:
        w.join(max(0.0, deadline - time.monotonic()))
    return dict(out)


def code_api(cfg):
    """The API a script has, as Python signatures: what run_script's
    description carries in code mode. Sorted the same each time (Claude
    Code's prompt cache keeps the tools as they were)."""
    lines = ["# This server's tools (each also as tools.NAME(...)):"]
    for name, t in sorted(enabled_tools(cfg).items()):
        if name in SCRIPT_REFUSED or t.get("hidden") or name in CODE_MODE_DIRECT:
            continue
        lines.append(code_signature("tools.", name, t["spec"]["inputSchema"], t["spec"]["description"]))
    servers = assistant_servers()
    if servers:
        # Other servers by tool name only (228 tools with signatures were
        # 37k characters a message): describe() gives the signatures.
        lines.append("# The user's other MCP servers, their tools by name: "
                     "print(servers.NAME.describe(\"TOOL\", …)) for their arguments.")
        found = other_servers_tools(servers)
        for name in sorted(servers):
            names = [t["name"] for t in found.get(name) or [] if isinstance(t, dict) and t.get("name")]
            lines.append(f"{server_ref(name)}: " + (", ".join(names) if names else f"(its tools: {server_ref(name)}.tools())"))
    return "\n".join(lines)


def server_ref(name):
    """How a script names a server: servers.jellyfin, servers["youtube-music"]."""
    return f"servers.{name}" if name.isidentifier() else f"servers[{json.dumps(name)}]"


def code_describe(prefix, name, schema, description):
    """One tool for describe(): its signature (every argument), what it
    does, each argument's description."""
    schema = schema if isinstance(schema, dict) else {}
    req = set(schema.get("required") or [])
    props = {k: p for k, p in (schema.get("properties") or {}).items() if k != "help"}
    sig = ", ".join(f"{k}{'' if k in req else '?'}: {code_type(p)}" for k, p in props.items())
    lines = [f"{prefix}{name}({sig})", "  " + re.sub(r"\s+", " ", str(description or "")).strip()]
    for k, p in props.items():
        d = isinstance(p, dict) and p.get("description")
        if d:
            d = re.sub(r"\s+", " ", str(d)).strip()
            lines.append(f"  - {k}: {d}")
    return "\n".join(lines)


def code_search(ctx, query, others):
    """search(words): the tools of this server and the other servers whose
    name or description has the words, best first (signatures)."""
    words = [w for w in re.findall(r"\w+", str(query).lower()) if len(w) > 1]
    if not words:
        return "search(\"words\"): what the tool is about"
    found = []
    for name, t in enabled_tools(ctx.cfg).items():
        if name in SCRIPT_REFUSED or t.get("hidden"):
            continue
        found.append((f"tools.", name, t["spec"]["inputSchema"], t["spec"]["description"]))
    servers = others.servers
    if servers:
        for server, tools_ in other_servers_tools(servers).items():
            for t in tools_ or []:
                if isinstance(t, dict) and t.get("name"):
                    found.append((server_ref(server) + ".", t["name"], t.get("arguments"), t.get("description")))
    scored = []
    for prefix, name, schema, description in found:
        hay_name, hay = name.lower().replace("_", " "), str(description or "").lower()
        score = sum(3 * (w in hay_name) + (w in hay) for w in words)
        if score:
            scored.append((-score, prefix + name, code_signature(prefix, name, schema, description)))
    scored.sort()
    return "\n".join(s for _, _, s in scored[:12]) or "no tool matches those words"


CODE_MODE_DESCRIPTION = (
    "Code mode: your way to every tool. Write a short Python script that calls the tools itself; only what it "
    "print()s comes back to you, so a whole task is one step: loop, filter, chain calls, and print a short answer "
    "(never raw dumps). Each call returns the tool's answer as Python values (the JSON parsed, else the text); a "
    "refused or failed call raises ToolError (catch it to go on). Arguments are keywords; `?` marks an optional "
    "one, `…` more in its guide. A tool's full guide (every action, argument and what it returns): "
    "print(tools.tool_help(name=\"NAME\")); another server's tools: print(servers.NAME.describe(\"TOOL\")); "
    "search(\"words\") finds a tool anywhere. Python's standard library, no network, no files, no pictures "
    "(screenshot and page_screenshot are their own tools). Each call is checked as yours would be: what sends, "
    "pays or deletes still asks the user. The API:\n"
)


def code_mode_tools(cfg):
    """tools/list in code mode: run_script with the API, and the tools that
    answer with a picture."""
    enabled = enabled_tools(cfg)
    if "run_script" not in enabled:
        return [t["spec"] for t in enabled.values() if not t.get("hidden")]
    spec = json.loads(json.dumps(enabled["run_script"]["spec"]))
    spec["description"] = CODE_MODE_DESCRIPTION + code_api(cfg)
    spec["_meta"]["anthropic/alwaysLoad"] = True
    out = [spec]
    for name in CODE_MODE_DIRECT:
        if name in enabled:
            direct = json.loads(json.dumps(enabled[name]["spec"]))
            direct["_meta"]["anthropic/alwaysLoad"] = True
            out.append(direct)
    return out
