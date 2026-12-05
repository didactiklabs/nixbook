pragma Singleton
pragma ComponentBehavior: Bound

import qs
import qs.modules.common
import Quickshell
import Quickshell.Io
import QtQuick

/**
 * SparkyFitness, the user's self-hosted fitness tracker
 * (https://github.com/CodeWithCJ/SparkyFitness), through the helper nixbook
 * installs (`sparkyfitness-mcp`, also DAI's tools for it). No AI here: the
 * Activity and Nutrition desktop widgets read `summary` (today's food,
 * macros, water and workouts, and 84 days of time trained for the activity
 * heatmap) every 5 minutes while one is on screen. The only thing logged
 * from here is water (addWater); workouts come from the watch's sync, food
 * from the app. Turned on, with the server's address and an API key, in
 * Settings > Apps & accounts > SparkyFitness (sparkyFitness.enable/url; the
 * key goes to the keyring, never config.json).
 */
Singleton {
    id: root

    // The helper's path, from the shell's MCP server list (nixbook installs
    // it there with nixbookShellConfig.sparkyFitnessMcp.enable): "" = not here.
    readonly property string bin: Ai.assistantMcpServers.sparkyfitness?.command ?? ""
    readonly property bool available: root.bin !== ""
    readonly property bool enabled: Config.options?.sparkyFitness?.enable ?? false
    readonly property string url: Config.options?.sparkyFitness?.url ?? ""
    readonly property var env: Ai.sparkyFitnessEnv
    // An address and a key are set.
    property bool ready: false

    // The last `summary`: {date, nutrition: {calories {eaten, goal, burned,
    // remaining, progress}, protein/carbs/fat/fiber {eaten, goal}, water {ml,
    // goal}, meals}, activity: {today {minutes, calories, sessions: [{id,
    // kind, name, minutes, calories, exercises, sets}]}, week {minutes,
    // calories, sessions, days}, streak, burned}, days: [{date, minutes,
    // calories, sessions}] (84, oldest first)}.
    property var data: null
    property real dataAt: 0
    property bool loading: false
    property string error: ""

    readonly property string _signature: root.available && root.enabled ? `${root.bin} ${JSON.stringify(root.env)}` : ""
    on_SignatureChanged: root.check()
    Component.onCompleted: root.check()
    // Created at startup (shell.qml), for its IPC target.
    function load() {}

    function check() {
        if (!root.available || !root.enabled) {
            root.ready = false;
            return;
        }
        const run = ++root._checkRun;
        checkComponent.createObject(root, { run: run, command: [root.bin, "configured"], environment: root.env });
    }
    property int _checkRun: 0
    Component {
        id: checkComponent
        Process {
            id: check
            property int run: 0
            running: true
            onExited: code => {
                if (check.run === root._checkRun) {
                    root.ready = code === 0;
                    if (root.ready && root.watching > 0) root.refresh(true);
                }
                check.destroy();
            }
        }
    }
    onReadyChanged: if (!root.ready) root.data = null

    // The widgets on screen (watch(item, shown)): polled only meanwhile.
    property var _watchers: ({})
    property int watching: 0
    function watch(item, shown) {
        const key = String(item);
        const had = root._watchers[key] === true;
        if (shown && !had) root._watchers[key] = true;
        else if (!shown && had) delete root._watchers[key];
        else return;
        root.watching = Object.keys(root._watchers).length;
        if (root.watching > 0) root.refresh(false);
    }
    Timer {
        interval: 5 * 60 * 1000
        repeat: true
        running: root.ready && root.watching > 0 && !Idle.screensOff
        onTriggered: root.refresh(true)
    }
    // Back on screen after the screens slept, or a new day.
    Connections {
        target: Idle
        function onScreensOffChanged() {
            if (!Idle.screensOff && root.watching > 0) root.refresh(false);
        }
    }

    // `summary`, unless the last one is under a minute old (force: anyway).
    function refresh(force) {
        if (!root.ready || root.loading) return;
        const today = Qt.formatDate(new Date(), "yyyy-MM-dd");
        if (!force && root.data && root.data.date === today && Date.now() - root.dataAt < 60 * 1000) return;
        root.loading = true;
        root.run(["summary"], "", (ok, answer) => {
            root.loading = false;
            if (ok) {
                root.data = answer;
                root.dataAt = Date.now();
                root.error = "";
            } else root.error = answer?.error ?? "";
        });
    }

    // Water drunk today, added to the day's total (the Nutrition widget's
    // buttons and field); then(ok, error). The day is read again after it.
    property bool addingWater: false
    function addWater(ml, then) {
        if (root.addingWater) return;
        root.addingWater = true;
        root.run(["water", String(ml)], "", (ok, answer) => {
            root.addingWater = false;
            if (ok) root.refresh(true);
            if (then) then(ok, ok ? "" : (answer?.error ?? ""));
        });
    }

    // Settings: the key (on stdin, "" = the saved one) checked on `url`; save
    // keeps it. then(ok, answer {server, tools, readOnly, calorieGoal} or {error}).
    function saveCredentials(url, key, then) {
        root.run(["credentials", "save", url.trim()], key, (ok, answer) => {
            if (ok) {
                Config.options.sparkyFitness.url = answer.url ?? url.trim();
                root.check();
            }
            if (then) then(ok, answer);
        });
    }
    function testCredentials(then) {
        root.run(["credentials", "test", root.url], "", then);
    }
    function forget(then) {
        root.run(["credentials", "forget"], "", (ok, answer) => {
            root.check();
            if (then) then(ok, answer);
        });
    }
    function credentialsStatus(then) {
        root.run(["credentials", "status"], "", then);
    }

    // Settings > Apps & accounts, at SparkyFitness.
    function openSettings() {
        GlobalStates.settingsOpen = true;
        GlobalStates.settingsPage = "Apps & accounts:SparkyFitness";
    }

    // The web app, in the browser.
    function open(path) {
        if (root.url.length > 0) AppLaunch.openUrl(root.url + (path ?? ""));
    }

    // `sparkyfitness-mcp ARGS`, `input` on stdin; then(ok, answer).
    function run(args, input, then) {
        if (!root.available) {
            if (then) then(false, { error: Translation.tr("SparkyFitness isn't installed on this computer") });
            return;
        }
        runner.createObject(root, { input: input ?? "", then: then ?? null, command: [root.bin, ...args],
            environment: root.env });
    }
    Component {
        id: runner
        Process {
            id: proc
            property string input
            property var then
            stdinEnabled: true
            stdout: StdioCollector { id: out }
            Component.onCompleted: proc.running = true
            onRunningChanged: {
                if (!proc.running) return;
                proc.write(proc.input + "\n");
                proc.stdinEnabled = false;
            }
            onExited: code => {
                let answer = null;
                try {
                    answer = JSON.parse(out.text);
                } catch (e) {}
                const done = proc.then;
                proc.destroy();
                if (done) done(code === 0 && !!answer?.ok, answer ?? { error: Translation.tr("Couldn't run the SparkyFitness helper") });
            }
        }
    }

    // `nixbook-shell ipc call sparkyFitness status|refresh|open`.
    IpcHandler {
        target: "sparkyFitness"
        function status(): string {
            return JSON.stringify({ available: root.available, enabled: root.enabled, ready: root.ready,
                url: root.url, loading: root.loading, error: root.error, data: root.data });
        }
        function refresh(): string {
            root.refresh(true);
            return root.ready ? "ok" : "not set up";
        }
        function open(): void {
            root.open("");
        }
    }
}
