"""The trust ladder's gate (scripts/desktop-mcp.py: trust_gate, the
helper's /trust hook) against a real helper: Claude Code's PreToolUse
events posted as it does, the shell's answers on the helper's stdin."""
import json, os, shutil, subprocess, sys, threading, urllib.request, queue, tempfile
dm = sys.argv[1]
home = tempfile.mkdtemp()
failed = []
env = dict(os.environ, XDG_STATE_HOME=home + "/state", XDG_CONFIG_HOME=home + "/cfg", XDG_RUNTIME_DIR=home + "/run", HOME=home)
os.makedirs(home + "/run", mode=0o700)
[env.pop(k, None) for k in list(env) if k.startswith("CLAUDE")]
p = subprocess.Popen([sys.executable, dm, "helper"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, env=env)
lines = queue.Queue()
threading.Thread(target=lambda: [lines.put(json.loads(l)) for l in p.stdout], daemon=True).start()
hello = lines.get(timeout=10)
url, token = hello["hook"].replace("/hook", "/trust"), hello["token"]
def post(name, inp, results):
    ev = {"hook_event_name": "PreToolUse", "tool_name": name, "tool_input": inp, "session_id": "S1"}
    req = urllib.request.Request(url, data=json.dumps(ev).encode(), headers={"Authorization": "Bearer " + token, "Content-Type": "application/json"})
    results.append(json.loads(urllib.request.urlopen(req, timeout=200).read() or b"{}"))
def call(name, inp):
    r = []; post(name, inp, r); return r[0]
def send(o):
    p.stdin.write(json.dumps(o) + "\n"); p.stdin.flush()
def check(label, got, want):
    print(("ok  " if got == want else "FAIL") + f" {label}: {got!r}" + ("" if got == want else f" (want {want!r})"))
    if got != want:
        failed.append(label)
dec = lambda a: (a.get("hookSpecificOutput") or {}).get("permissionDecision")
# 1. reads: silent, nothing sent
check("read tool passes", call("mcp__jellyfin__search", {"query": "x"}), {})
# 2. acting desktop step: tell -> told line
check("acting step passes", call("mcp__desktop__close_window", {"id": 3}), {})
check("told line", list(lines.get(timeout=5).keys()), ["told"])
# 3. risky other-server step: asked; answer allow
r = []; t = threading.Thread(target=post, args=("mcp__seerr__cancel_request", {"id": 4}, r)); t.start()
a = lines.get(timeout=5); check("approval asked", list(a.keys()), ["approval"]); check("its class", a["approval"]["class"], "seerr__cancel_request")
send({"approvalAnswer": a["approval"]["id"], "allow": True}); t.join(10)
check("allowed", dec(r[0]), "allow")
# 4. same, answered no
r = []; t = threading.Thread(target=post, args=("mcp__seerr__cancel_request", {"id": 5}, r)); t.start()
a = lines.get(timeout=5); send({"approvalAnswer": a["approval"]["id"], "allow": False}); t.join(10)
check("denied", dec(r[0]), "deny")
# 5. desktop risky (a mail sent): the server asks itself: the gate stays out
check("desktop send left to the server", call("mcp__desktop__mail_edit", {"action": "send", "to": ["ann@example.org"], "subject": "s", "body": "hi"}), {})
# 6. Always: the shell sets tell, then the next one isn't asked
send({"id": 9, "argv": ["trust", "set", "seerr__cancel_request", "tell"], "stdin": ""})
check("set via helper", json.loads(lines.get(timeout=5)["stdout"]), {"class": "seerr__cancel_request", "level": "tell"})
check("no longer asked", call("mcp__seerr__cancel_request", {"id": 6}), {})
check("told instead", list(lines.get(timeout=5).keys()), ["told"])
# 7. mail send raised by the user: told, and ask_user_yes skips
send({"id": 10, "argv": ["trust", "set", "mail_edit:send", "tell"], "stdin": ""}); lines.get(timeout=5)
check("mail send told", call("mcp__desktop__mail_edit", {"action": "send", "to": ["ann@example.org"], "subject": "s", "body": "hi"}), {})
check("told line", list(lines.get(timeout=5).keys()), ["told"])
send({"id": 11, "argv": ["trust", "set", "mail_edit:send", "silent"], "stdin": ""})
check("silent refused for a send", "error" in json.loads(lines.get(timeout=5)["stdout"]), True)
# 8. an agent can't set a level
out = subprocess.run([sys.executable, dm, "trust", "set", "close_window", "silent"], capture_output=True, text=True, env=dict(env, CLAUDECODE="1"))
check("agent refused", "error" in out.stdout, True)
# 9. streak: 3 yeses -> trustSuggest
for i in range(3):
    r = []; t = threading.Thread(target=post, args=("mcp__seerr__decline_request", {"id": i}, r)); t.start()
    a = lines.get(timeout=5); send({"approvalAnswer": a["approval"]["id"], "allow": True}); t.join(10)
check("suggest after 3", list(lines.get(timeout=5).keys()), ["trustSuggest"])
# 10. another server's writes: said, those that share, send out or go
# through its general API asked
check("a write passes", call("mcp__dawarich__edit_visit", {"id": 1}), {})
check("and is told", list(lines.get(timeout=5).keys()), ["told"])
for name, args in (("paperless__document_metadata", {"id": 7}), ("paperless__document_list", {"text": "lease"})):
    check(name + " reads", call("mcp__" + name, args), {})
check("paperless: a tag added", call("mcp__paperless__document_bulk_edit", {"documents": [7], "method": "add_tag"}), {})
check("the reads said nothing, it did", lines.get(timeout=5).get("told", {}).get("class"), "paperless__document_bulk_edit")
for name, args in (("paperless__document_edit_pdf", {"documents": [7], "delete_original": True}),
                   ("paperless__trash_action", {"action": "empty", "all": True})):
    r = []; t = threading.Thread(target=post, args=("mcp__" + name, args, r)); t.start()
    a = lines.get(timeout=5); check(name + " asked", list(a.keys()), ["approval"])
    if "approval" in a:
        send({"approvalAnswer": a["approval"]["id"], "allow": False})
    t.join(10)
for name in ("paperless__document_email", "paperless__share_link_create", "paperless__workflow_run",
             "paperless__mail_rule_create", "paperless__tag_delete", "dawarich__create_webhook", "airtrail__create_share", "airtrail__edit_share", "dawarich__api_write", "dawarich__merge_visits"):
    r = []; t = threading.Thread(target=post, args=("mcp__" + name, {"id": 1}, r)); t.start()
    a = lines.get(timeout=5); check(name + " asked", list(a.keys()), ["approval"])
    if "approval" in a:
        send({"approvalAnswer": a["approval"]["id"], "allow": False})
    t.join(10)
# 11. desktop tools that don't ask the user themselves: asked here; an
# extra "read" action doesn't hide what a tool does
for name, args in (("desktop__calendar", {"action": "delete", "id": "e1"}), ("desktop__contacts", {"action": "delete", "id": "c1"}),
                   ("desktop__tasks", {"action": "delete_list", "list": "l1"}), ("desktop__mail_edit", {"action": "delete_draft", "id": "d1"}),
                   ("desktop__shell_ipc", {"target": "notificationHistory", "function": "clear"}),
                   ("seerr__decline_request", {"id": 4, "action": "list"}), ("acme__delete_file", {"id": 1, "action": "read"})):
    r = []; t = threading.Thread(target=post, args=("mcp__" + name, args, r)); t.start()
    a = lines.get(timeout=5); check(name + " asked", list(a.keys()), ["approval"])
    if "approval" in a:
        send({"approvalAnswer": a["approval"]["id"], "allow": False})
    t.join(10)
check("run_steps isn't a read by an action it hasn't", call("mcp__desktop__run_steps", {"steps": [], "action": "list"}), {})
check("told", list(lines.get(timeout=5).keys()), ["told"])
p.kill()
# 12. the functions themselves
os.environ.update({k: env[k] for k in ("XDG_STATE_HOME", "XDG_CONFIG_HOME", "XDG_RUNTIME_DIR", "HOME")})
import importlib.machinery, importlib.util, zipfile
loader = importlib.machinery.SourceFileLoader("dm", dm)
m = importlib.util.module_from_spec(importlib.util.spec_from_loader("dm", loader)); loader.exec_module(m)
for args, want in (({"target": " slack", "action": "press", "name": "Message"}, True),
                   ({"target": "slack", "action": "press", "value": "Enter+", "name": "Message"}, True),
                   ({"target": "slack", "action": "press", "value": "Shift+Enter", "name": "Message"}, False),
                   ({"target": "zen", "action": "press", "value": "Enter", "name": "Search"}, False)):
    check(f"page_act risky {args}", m.page_act_risky(args), want)
state = home + "/state/nixbook-shell/desktop-memory.json"
os.makedirs(os.path.dirname(state), exist_ok=True)
open(state, "w").write('{"notes": [{"id": "n1"')
with m.Memory() as mem:
    check("a damaged memory starts empty", mem.data["notes"], [])
check("and is kept aside", len([f for f in os.listdir(os.path.dirname(state)) if ".corrupt-" in f]), 1)
m.privacy_vocab(); key = m._PRIVACY["key"]
check("the vocabulary keeps the files' stamps", isinstance(key, tuple), True)
check("and its words", m.privacy_vocab_words() is m.privacy_vocab_words(), True)
doc = home + "/big.docx"
with zipfile.ZipFile(doc, "w", zipfile.ZIP_DEFLATED) as z:
    z.writestr("word/document.xml", "<w:p>" + "a" * (m.DOC_XML_MAX * 3) + "</w:p>")
check("a small file unpacking to a lot is cut", len(m.doc_zip_text(doc, "docx")) <= m.DOC_XML_MAX, True)
shutil.rmtree(home, ignore_errors=True)
sys.exit(1 if failed else 0)
