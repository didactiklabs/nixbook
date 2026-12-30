pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Time spent per app, day by day, for the Screen time desktop widget: from
 * the usage habits recorded on this computer (Settings > Memory > Usage
 * habits; app names and times only, nothing leaves it), as
 * `nixbook-desktop-mcp habits screen-time` gives them. Read when a widget
 * comes on screen and every 10 minutes while one is, never otherwise.
 */
Singleton {
    id: root

    // {enabled, paused, days: [{date, seconds, apps: [{id, name, seconds}]}]},
    // oldest first, today last; null until read.
    property var data: null
    readonly property bool enabled: root.data?.enabled ?? false
    readonly property var days: root.data?.days ?? []

    property var _watchers: []
    property real _readAt: 0
    readonly property bool watched: root._watchers.length > 0 && !Idle.screensOff
    function watch(item, shown) {
        const others = root._watchers.filter(w => w && w !== item);
        root._watchers = shown ? [...others, item] : others;
    }
    onWatchedChanged: if (root.watched && Date.now() - root._readAt > 60000) root.refresh()
    function refresh() { reader.running = true }

    // Turn the recording on (the widget's button), then read.
    function enable() { enabler.running = true }

    // "2 h 05" / "12 min", short enough for a bar's end.
    function text(seconds) {
        const m = Math.round(seconds / 60);
        return m >= 60 ? `${Math.floor(m / 60)} h ${String(m % 60).padStart(2, "0")}` : `${m} min`;
    }

    Timer {
        interval: 600000
        repeat: true
        running: root.watched
        onTriggered: root.refresh()
    }
    Process {
        id: reader
        command: ["nixbook-desktop-mcp", "habits", "screen-time", "7"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.data = JSON.parse(text);
                    root._readAt = Date.now();
                } catch (e) {
                    console.warn("[ScreenTime] can't read the usage habits:", e);
                }
            }
        }
    }
    Process {
        id: enabler
        command: ["nixbook-desktop-mcp", "habits", "on"]
        onExited: root.refresh()
    }
}
