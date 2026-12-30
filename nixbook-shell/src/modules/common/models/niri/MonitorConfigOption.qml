pragma ComponentBehavior: Bound
import QtQml
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import "../"

/**
 * Monitor settings backed by niri.
 * Fetches via `niri msg -j outputs`, applies live via `niri msg output`,
 * persists via NiriConfig (qssettings/outputs.kdl).
 */
NestableObject {
    id: root

    property var monitors: []

    readonly property var transformNames: ["normal", "90", "180", "270"]

    Component.onCompleted: fetchProc.running = true

    function updateMonitor(index, changes) {
        let m = root.monitors.slice()
        m[index] = Object.assign({}, m[index], changes)
        root.monitors = m
    }

    function save() {
        if (root.monitors.length === 0) return
        NiriConfig.generateOutputsKdl(root.monitors)
    }

    function applyMonitor(m) {
        if (!m.name) return
        if (m.disabled) {
            Quickshell.execDetached(["niri", "msg", "output", m.name, "off"])
            return
        }
        const mode = m.currentMode.replace(/Hz$/, "")
        // Values as arguments, not spliced into the script.
        // Each on its own: several monitors move at once (MonitorCanvas).
        Quickshell.execDetached(["sh", "-c",
            'niri msg output "$1" on && niri msg output "$1" mode "$2" && niri msg output "$1" scale "$3"'
            + ' && niri msg output "$1" transform "$4" && niri msg output "$1" position set "$5" "$6"',
            "_", m.name, mode, String(m.scale), root.transformNames[m.transform] ?? "normal", String(m.x), String(m.y)])
    }

    function applyAndSave(index) {
        root.applyMonitor(root.monitors[index])
        root.save()
    }

    function logicalWidth(m) {
        return ((m.transform === 1 || m.transform === 3) ? m.height : m.width) / (m.scale || 1)
    }

    function logicalHeight(m) {
        return ((m.transform === 1 || m.transform === 3) ? m.width : m.height) / (m.scale || 1)
    }

    Process {
        id: fetchProc
        command: ["niri", "msg", "-j", "outputs"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const outputs = JSON.parse(text)
                    root.monitors = Object.entries(outputs).map(([connector, o]) => {
                        const current = o.modes?.[o.current_mode] ?? null
                        const refresh = current ? current.refresh_rate / 1000 : 60
                        return {
                            name:          connector,
                            description:   [o.make, o.model].filter(s => s && s !== "Unknown").join(" "),
                            width:         current?.width ?? 1920,
                            height:        current?.height ?? 1080,
                            refreshRate:   refresh,
                            x:             o.logical?.x ?? 0,
                            y:             o.logical?.y ?? 0,
                            scale:         o.logical?.scale ?? 1.0,
                            transform:     Math.max(0, root.transformNames.indexOf(o.logical?.transform ?? "normal")),
                            disabled:      o.logical === null,
                            vrr:           o.vrr_enabled ?? false,
                            availableModes: (o.modes ?? []).map(mode => `${mode.width}x${mode.height}@${(mode.refresh_rate / 1000).toFixed(3)}Hz`),
                            currentMode:   current ? `${current.width}x${current.height}@${refresh.toFixed(3)}Hz` : ""
                        }
                    })
                } catch (e) {
                    console.log("[NiriMonitorConfig] Error parsing outputs JSON:", e)
                }
            }
        }
    }

}
