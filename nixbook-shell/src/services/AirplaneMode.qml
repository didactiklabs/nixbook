pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.functions

/**
 * Airplane mode: every radio (Wi-Fi, Bluetooth, mobile, NFC) blocked with
 * the kernel's rfkill switches, and unblocked as they were before: a radio
 * off when it was turned on stays off afterwards. The state is read when the
 * toggle is on screen and after each change, never polled.
 */
Singleton {
    id: root

    // The radios as rfkill lists them: [{id, type, soft, hard}].
    property var radios: []
    readonly property bool available: root.radios.length > 0
    readonly property bool active: root.available && root.radios.every(r => r.soft === "blocked" || r.hard === "blocked")
    readonly property bool busy: change.running

    function refresh() { list.running = true }

    function toggle() { root.set(!root.active) }
    function set(on) {
        if (change.running || !root.available || on === root.active) return;
        const saved = Persistent.states.network;
        if (on) {
            saved.radiosBeforeAirplane = root.radios.filter(r => r.soft !== "blocked").map(r => r.type);
            change.command = ["rfkill", "block", "all"];
        } else {
            // Those it turned off; all of them when it wasn't turned on here
            // (a laptop's own key, rfkill in a terminal).
            const types = Array.from(saved.radiosBeforeAirplane ?? []);
            change.command = ["rfkill", "unblock", ...(types.length > 0 ? [...new Set(types)] : ["all"])];
            saved.radiosBeforeAirplane = [];
        }
        change.running = true;
    }

    Process {
        id: list
        running: true
        command: ["rfkill", "--json", "--output", "ID,TYPE,SOFT,HARD"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    // The key is the command's column set, one list of radios.
                    root.radios = Object.values(JSON.parse(text))[0] ?? [];
                } catch (e) {
                    root.radios = [];
                }
            }
        }
    }
    Process {
        id: change
        stderr: StdioCollector { id: changeError }
        onExited: code => {
            if (code !== 0) console.warn("[AirplaneMode] rfkill:", changeError.text.trim());
            root.refresh();
        }
    }
}
