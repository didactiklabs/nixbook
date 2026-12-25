pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

/**
 * The MCP servers the user adds for DAI in Settings > Assistant > MCP servers
 * (those of Nix are in Ai.nixMcpServers). `nixbook-mcp` (scripts/mcp-servers.py)
 * does the work: it reads what was pasted, signs in with the browser, keeps
 * keys and tokens in the keyring, and is what DAI starts for each server
 * (`nixbook-mcp serve NAME`), so no secret passes here but a key as typed, on
 * its stdin. Its file of servers is watched: an address or a command, the
 * state and the number of tools.
 */
Singleton {
    id: root

    readonly property string bin: "nixbook-mcp"
    property string binPath: ""
    // {name: {kind: http|local, where, auth: oauth|key, state: ready|login|key|
    // client|fill|checking|error, tools, error, needs, rev}}
    property var servers: ({})
    readonly property var names: Object.keys(root.servers).sort()
    // What each one is doing now: {name: "login" | "test" | …}; "" is an add.
    property var busy: ({})
    // The page of each sign-in under way, to open again: {name: url}.
    property var loginPages: ({})

    // For Claude Code's mcpServers. The revision changes with the sign-in and
    // the keys: whoever kept the server's tool list asks again.
    readonly property var entries: {
        const out = {};
        if (root.binPath === "") return out;
        for (const name of root.names) {
            out[name] = { command: root.binPath, args: ["serve", name], env: { NIXBOOK_MCP_REV: root.servers[name].rev ?? "" } };
        }
        return out;
    }
    function ready(name) {
        return root.servers[name]?.state === "ready";
    }

    // Well-known servers, one click away: their public addresses, each checked
    // to let DAI register itself (GitHub: a token), or to need no account.
    readonly property var popular: [
        { name: "notion", title: "Notion", url: "https://mcp.notion.com/mcp" },
        { name: "linear", title: "Linear", url: "https://mcp.linear.app/mcp" },
        { name: "github", title: "GitHub", url: "https://api.githubcopilot.com/mcp/", keyPage: "https://github.com/settings/personal-access-tokens" },
        { name: "gitlab", title: "GitLab", url: "https://gitlab.com/api/v4/mcp" },
        { name: "atlassian", title: "Jira & Confluence", url: "https://mcp.atlassian.com/v1/mcp" },
        { name: "todoist", title: "Todoist", url: "https://ai.todoist.net/mcp" },
        { name: "airtable", title: "Airtable", url: "https://mcp.airtable.com/mcp" },
        { name: "canva", title: "Canva", url: "https://mcp.canva.com/mcp" },
        { name: "sentry", title: "Sentry", url: "https://mcp.sentry.dev/mcp" },
        { name: "cloudflare", title: "Cloudflare", url: "https://mcp.cloudflare.com/mcp" },
        { name: "context7", title: "Context7", url: "https://mcp.context7.com/mcp" },
        { name: "deepwiki", title: "DeepWiki", url: "https://mcp.deepwiki.com/mcp" }
    ]
    function title(name) {
        return root.popular.find(p => p.name === name)?.title ?? name;
    }

    function _setBusy(name, what) {
        const next = Object.assign({}, root.busy);
        if (what) next[name] = what;
        else delete next[name];
        root.busy = next;
    }
    function _setPage(name, url) {
        const next = Object.assign({}, root.loginPages);
        if (url) next[name] = url;
        else delete next[name];
        root.loginPages = next;
    }

    // `then(answer)`: {ok, error?, …}, the helper's last line.
    function _run(name, args, input, then) {
        if (root.busy[name]) return;
        root._setBusy(name, args[0]);
        runner.createObject(root, { name: name, input: input ? JSON.stringify(input) : "", then: then ?? null,
            command: [root.bin, ...args] });
    }
    // What the user pasted; a server that wants a sign-in opens it at once.
    function add(text, name, then) {
        root._run("", ["add"], { text: text, name: name ?? "" }, answer => {
            if (then) then(answer);
            const waiting = (answer.servers ?? []).filter(s => s.state === "login");
            if (waiting.length === 1) root.login(waiting[0].name);
        });
    }
    // `client`: {clientId, clientSecret} of the user's own.
    function login(name, client, then) {
        root._run(name, ["login", name, "--no-open"], client ?? {}, then);
    }
    function cancel(name) {
        root.cancelled(name);
    }
    signal cancelled(string name)
    function test(name) {
        root._run(name, ["test", name]);
    }
    // {key} or {headers} / {env} for what its configuration left blank.
    function secret(name, values, then) {
        root._run(name, ["secret", name], values, then);
    }
    function logout(name) {
        root._run(name, ["logout", name]);
    }
    function remove(name) {
        root._run(name, ["remove", name], null, answer => {
            if (!answer.ok || NixManaged.isPinned("ai.claudeCode.mcpServersOff")) return;
            const off = Array.from(Config.options.ai.claudeCode.mcpServersOff ?? []);
            if (off.includes(name)) Config.options.ai.claudeCode.mcpServersOff = off.filter(n => n !== name);
        });
    }
    // The last failure of each one, until its next try: {name: text}.
    property var errors: ({})

    Component {
        id: runner
        Process {
            id: proc
            required property string name
            property string input
            property var then
            property var answer: null
            property bool stopped: false
            stdinEnabled: true
            stdout: SplitParser {
                onRead: line => {
                    let said = null;
                    try {
                        said = JSON.parse(line);
                    } catch (e) {
                        return;
                    }
                    if (said.url) {
                        root._setPage(proc.name, said.url);
                        AppLaunch.openUrl(said.url);
                    } else proc.answer = said;
                }
            }
            Component.onCompleted: proc.running = true
            onRunningChanged: {
                if (!proc.running) return;
                proc.write(proc.input);
                proc.input = "";
                proc.stdinEnabled = false;
            }
            property Connections stop: Connections {
                target: root
                function onCancelled(name) {
                    if (name !== proc.name) return;
                    proc.stopped = true;
                    proc.signal(15);
                }
            }
            onExited: {
                const answer = proc.answer ?? { ok: false,
                    error: proc.stopped ? "" : Translation.tr("Couldn't run the %1 helper").arg("MCP") };
                const errors = Object.assign({}, root.errors);
                if (answer.ok) delete errors[proc.name];
                else errors[proc.name] = answer.error ?? "";
                root.errors = errors;
                root._setBusy(proc.name, "");
                root._setPage(proc.name, "");
                const done = proc.then;
                proc.destroy();
                if (done) done(answer);
            }
        }
    }

    Process {
        running: true
        command: ["sh", "-c", `command -v ${root.bin}`]
        stdout: StdioCollector {
            onStreamFinished: root.binPath = this.text.trim()
        }
    }

    FileView {
        id: file
        path: `${Quickshell.env("XDG_STATE_HOME") || `${Quickshell.env("HOME")}/.local/state`}/nixbook-shell/mcp-servers.json`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                root.servers = JSON.parse(file.text()).servers ?? {};
            } catch (e) {
                console.log("[McpServers] mcp-servers.json unreadable:", e);
            }
        }
        onLoadFailed: root.servers = {}
    }
    // The first server makes the file: a file that isn't there isn't watched.
    onBusyChanged: if (Object.keys(root.busy).length === 0 && root.names.length === 0) file.reload()
}
