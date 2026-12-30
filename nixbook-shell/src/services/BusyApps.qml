pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

/**
 * What uses the processor and the memory now, for the resources popup: `top`
 * streaming only while a popup asks for it (`watch`), its processes grouped
 * by program (a browser's or a compiler's many are one line).
 */
Singleton {
    id: root

    // The busiest first: [{name, cpu (share of the whole machine, 0-1),
    // memory (bytes), pids, own (the user's, and safe to end)}].
    property var apps: []
    property bool measured: false
    readonly property string user: Quickshell.env("USER") ?? ""

    property var _watchers: []
    function watch(item, shown) {
        const others = root._watchers.filter(w => w && w !== item);
        root._watchers = shown ? [...others, item] : others;
    }
    readonly property bool watched: root._watchers.length > 0
    onWatchedChanged: {
        if (root.watched) return;
        root.apps = [];
        root.measured = false;
    }

    // Never ended from here: the session and the shell themselves, and what
    // runs other programs (every terminal's shell, every Python script on the
    // computer, the desktop's helpers among them, is one line).
    readonly property var keep: /^(systemd|\(sd-pam\)|niri|sway|quickshell|nixbook-|qs$|dbus-|pipewire|wireplumber|[xX]wayland|greetd|xdg-|(ba|z|fi|da|k)?sh$|python|node$|perl|ruby|java$|electron$)/

    // "1356308", "1.2g", "512.0m": top's memory, kibibytes when bare.
    function bytes(text) {
        const unit = { m: 1024, g: 1024 * 1024, t: 1024 * 1024 * 1024 }[text.slice(-1).toLowerCase()] ?? 1;
        return parseFloat(text) * unit * 1024;
    }
    // Nix wraps programs: ".kitty-wrapped" is kitty (cut at 15 characters).
    function programName(command) {
        return command.replace(/^\./, "").replace(/-w(r(a(p(p(e(d)?)?)?)?)?)?_?$/, "") || command;
    }
    // Firefox's own processes (Zen's too): its tabs, extensions and helpers,
    // counted with the browser.
    readonly property var browserPart: /^(Isolated (Web|Serv)|WebExtensions|Web Content|Privileged Cont|RDD Process|Socket Process|Utility Process|GPU Process|forkserver|file:)/
    readonly property var browser: /^(zen|firefox|librewolf|floorp|waterfox)/i

    function end(app) {
        if (app.own && app.pids.length > 0)
            Quickshell.execDetached(["kill", "-TERM", ...app.pids]);
    }

    property var _lines: []
    property int _frame: 0
    property int _cores: 1
    function _read(line) {
        if (line.startsWith("cores ")) {
            root._cores = parseInt(line.slice(6)) || 1;
        } else if (/^\W*top - /.test(line)) {
            root._lines = [];
            root._frame++;
        } else if (/^\s*\d+\s/.test(line)) {
            root._lines.push(line);
        }
        frameEnd.restart();
    }
    // top writes a whole frame at once: parsed when it has all come.
    Timer {
        id: frameEnd
        interval: 40
        onTriggered: {
            // The first frame counts since each process started.
            if (root._frame < 2 || !root.watched) return;
            const byName = {};
            const rows = root._lines.map(line => line.trim().split(/\s+/)).filter(f => f.length >= 12);
            const nameOf = f => root.programName(f.slice(11).join(" "));
            const browser = rows.map(nameOf).find(n => root.browser.test(n));
            for (const f of rows) {
                const own = nameOf(f);
                const name = browser && root.browserPart.test(own) ? browser : own;
                if (name === "top") continue;
                if (!byName[name]) byName[name] = { name: name, cpu: 0, memory: 0, pids: [], own: !root.keep.test(name) };
                const app = byName[name];
                app.cpu += parseFloat(f[8]) / 100 / root._cores;
                // Without what it shares (counted once per process otherwise).
                app.memory += Math.max(0, root.bytes(f[5]) - root.bytes(f[6]));
                app.pids.push(f[0]);
                // top cuts a long user name: "alexandr+".
                if (!root.user.startsWith(f[1].replace(/\+$/, ""))) app.own = false;
            }
            root.apps = Object.values(byName).sort((a, b) => b.cpu - a.cpu || b.memory - a.memory).slice(0, 5);
            root.measured = true;
        }
    }

    Process {
        running: root.watched
        // The user's own toprc would change the columns.
        environment: ({ LC_ALL: "C", HOME: "/var/empty", XDG_CONFIG_HOME: "/var/empty" })
        command: ["bash", "-c", "echo \"cores $(nproc)\"; exec top -b -d 1.5 -w 512"]
        onRunningChanged: if (running) { root._frame = 0; root._lines = [] }
        stdout: SplitParser { onRead: line => root._read(line) }
    }
}
