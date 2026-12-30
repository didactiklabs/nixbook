pragma Singleton
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

/**
 * Idle inhibition (the idle toggle) and screens-off detection.
 */
Singleton {
    id: root

    property alias inhibit: idleInhibitor.enabled
    inhibit: false

    // The screens are off: no input for as long as hypridle waits before
    // `niri msg action power-off-monitors` (niriConfig.nix, 300 s), with the
    // same idle inhibitors honoured (a playing video, the idle toggle). Polls
    // and per-second redraws that only feed what is on screen pause on it
    // (resources, network speed, VPN status, media position, the clock's
    // seconds…) and refresh as soon as there is input again.
    readonly property int screenOffTimeout: 300
    readonly property bool screensOff: idleMonitor.isIdle
    IdleMonitor {
        id: idleMonitor
        timeout: root.screenOffTimeout
        respectInhibitors: true
    }

    Connections {
        target: Persistent
        function onReadyChanged() {
            root.inhibit = Persistent.states.idle.inhibit;
        }
    }

    function toggleInhibit(active = null) {
        if (active !== null) {
            root.inhibit = active;
        } else {
            root.inhibit = !root.inhibit;
        }
        Persistent.states.idle.inhibit = root.inhibit;
    }

    // Also said to the system (logind), which hypridle asks: it keeps running,
    // so that the session still locks when the computer goes to sleep.
    Process {
        running: root.inhibit
        command: ["systemd-inhibit", "--what=idle", "--who=nixbook-shell", "--why=Kept awake by the user", "sleep", "infinity"]
    }

    IpcHandler {
        target: "idle"
        function toggle(): string {
            root.toggleInhibit();
            Quickshell.execDetached(["notify-send", "-h", "string:x-canonical-private-synchronous:idle-inhibit", "-u", "low", "-t", "1500",
                root.inhibit ? Translation.tr("Kept awake") : Translation.tr("No longer kept awake"),
                root.inhibit ? Translation.tr("No auto-lock or suspend; it still locks when it sleeps") : Translation.tr("Auto-lock and suspend are back on")]);
            return status();
        }
        function status(): string { return root.inhibit ? "on" : "off"; }
    }

    IdleInhibitor {
        id: idleInhibitor
        window: PanelWindow {
            // Inhibitor requires a "visible" surface
            // Actually not lol
            implicitWidth: 0
            implicitHeight: 0
            color: "transparent"
            // Just in case...
            anchors {
                right: true
                bottom: true
            }
            // Make it not interactable
            mask: Region {
                item: null
            }
        }
    }
}