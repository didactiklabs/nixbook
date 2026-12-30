pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Launches user applications outside the shell's own process tree.
 *
 * DesktopEntry.execute() / Quickshell.execDetached() spawn apps as children of
 * the shell, i.e. inside the nixbook-shell.service cgroup (so restarting the shell
 * killed Discord, the browser, ...) and with the shell's environment (the
 * quickshell wrapper's QT_PLUGIN_PATH / QML import paths / tool PATH leak into
 * every Qt app, which then loads the shell's Qt plugin set).
 *
 * niri spawns the app instead (`niri msg action spawn`): it gets its own
 * app-niri-*.scope, the session environment, and an activation token, exactly
 * like apps started from a niri keybind. Under sway (anya) `swaymsg exec`
 * does the same.
 */
Singleton {
    id: root

    readonly property bool underNiri: (Quickshell.env("NIRI_SOCKET") ?? "").length > 0

    function quote(arg) {
        return `'${StringUtils.shellSingleQuoteEscape(String(arg))}'`;
    }

    // Run an argv list as a detached application.
    function spawn(argv, workingDirectory = "") {
        if (!argv || argv.length === 0)
            return;
        if (workingDirectory && workingDirectory.length > 0) {
            root.spawnShell(`cd ${root.quote(workingDirectory)} && exec ${argv.map(a => root.quote(a)).join(" ")}`);
            return;
        }
        if (root.underNiri) Quickshell.execDetached(["niri", "msg", "action", "spawn", "--", ...argv]);
        else root.spawnShell(`exec ${argv.map(a => root.quote(a)).join(" ")}`);
    }

    // Run a shell command line (Config.options.apps.* style strings).
    function spawnShell(command) {
        if (!command || command.length === 0)
            return;
        if (root.underNiri) Quickshell.execDetached(["niri", "msg", "action", "spawn-sh", "--", command]);
        else Quickshell.execDetached(["sh", "-c", 'swaymsg -- exec "$1" >/dev/null 2>&1 || exec setsid -f sh -c "$1"', "_", command]);
    }

    function spawnInTerminal(argv, workingDirectory = "") {
        const cmd = `${Config.options.apps.terminal} -e ${argv.map(a => root.quote(a)).join(" ")}`;
        if (workingDirectory && workingDirectory.length > 0)
            root.spawnShell(`cd ${root.quote(workingDirectory)} && ${cmd}`);
        else
            root.spawnShell(cmd);
    }

    // Replacement for Qt.openUrlExternally(): the browser/file manager xdg-open
    // starts must not end up in the shell's cgroup either.
    // A web link also brings the browser to the front: a running one opens
    // the tab in its window without being focused (niri doesn't activate a
    // window for the remote call), so the link seemed to do nothing.
    function openUrl(url) {
        const u = String(url ?? "");
        if (u.length === 0)
            return;
        // A music app's own link opens in the app, never through the
        // browser (nor the link router): YouTube Music's command takes it
        // (its Electron bridge opens it in the app, the window raised),
        // open.spotify.com becomes the spotify: link Spotify handles.
        if (root.openInMusicApp(u))
            return;
        root.spawn(["xdg-open", u]);
        if (/^https?:\/\//i.test(u)) {
            if (!browserQuery.queried) {
                browserQuery.queried = true;
                browserQuery.running = true;
            }
            browserFocus.tries = 0;
            browserFocus.restart();
        }
    }

    // A search with the engine of Settings > Services, its excluded sites left out.
    function searchWeb(query) {
        const terms = [String(query ?? "").trim(), ...(Config.options.search.excludedSites ?? []).map(s => `-site:${s}`)];
        root.openUrl(Config.options.search.engineBaseUrl + encodeURIComponent(terms.join(" ")));
    }

    function openInMusicApp(u) {
        if (/^https?:\/\/music\.youtube\.com\//i.test(u)) {
            const entry = ["com.github.th-ch.youtube-music", "pear-desktop"].map(id => DesktopEntries.byId(id)).find(e => !!e);
            if (!entry || (entry.command ?? []).length === 0)
                return false;
            root.spawn([...entry.command, u]);
            return true;
        }
        const sp = u.match(/^https?:\/\/open\.spotify\.com\/(?:intl-[a-z]+\/)?(track|album|playlist|artist|episode|show)\/([A-Za-z0-9]+)/i);
        if (sp && (DesktopEntries.byId("spotify") || DesktopEntries.byId("com.spotify.Client"))) {
            root.spawn(["xdg-open", `spotify:${sp[1].toLowerCase()}:${sp[2]}`]);
            return true;
        }
        return false;
    }

    // The default browser's app ids (its desktop entry's StartupWMClass,
    // else the entry's name), from xdg-mime, read once.
    property var browserAppIds: []
    Process {
        id: browserQuery
        property bool queried: false
        command: ["xdg-mime", "query", "default", "x-scheme-handler/https"]
        stdout: StdioCollector {
            onStreamFinished: {
                const id = text.trim().replace(/\.desktop$/, "");
                if (id.length === 0)
                    return;
                const entry = DesktopEntries.byId(id);
                root.browserAppIds = [...new Set([entry?.startupClass, id, id.split(".").pop()]
                    .filter(a => a && a.length > 0).map(a => a.toLowerCase()))];
            }
        }
    }
    // Its most recent window, focused once the tab is opened (and again a
    // moment later: a browser just started maps its window late).
    Timer {
        id: browserFocus
        property int tries: 0
        interval: 350
        onTriggered: {
            const wins = WM.windowList.filter(w => root.browserAppIds.includes((w.appId ?? "").toLowerCase()));
            const win = wins.find(w => w.focused) ?? wins.sort((a, b) => b.focusedAt - a.focusedAt)[0];
            if (win && !win.focused)
                WM.focusWindow(win.id);
            if (!win && ++browserFocus.tries < 6)
                browserFocus.restart();
        }
    }

    // DesktopEntry (or DesktopAction, which has no workingDirectory/runInTerminal).
    function launchEntry(entry, parent = null) {
        if (!entry)
            return;
        const argv = entry.command;
        if (!argv || argv.length === 0) {
            entry.execute();
            return;
        }
        const cwd = entry.workingDirectory ?? parent?.workingDirectory ?? "";
        if (entry.runInTerminal ?? parent?.runInTerminal ?? false)
            root.spawnInTerminal(argv, cwd);
        else
            root.spawn(argv, cwd);
    }
}
