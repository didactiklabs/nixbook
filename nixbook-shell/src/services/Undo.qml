pragma Singleton
import QtQuick
import Quickshell

/**
 * What was just removed can be taken back: offer(text, undo, commit) shows
 * `text` with an Undo button for a few seconds (modules/ii/undo/UndoToast.qml).
 * `undo` puts it back; `commit` (optional) is what makes it final, run once the
 * offer is over: what can't be made again as it was (a task in an account) is
 * only hidden until then. A new offer ends the one before.
 */
Singleton {
    id: root
    // { text, undo, commit }, null when there is none.
    property var current: null
    // The pointer is on it: it stays.
    property bool hovered: false
    readonly property int lifetime: 6000

    function offer(text, undo, commit) {
        root.dismiss();
        root.current = { text: text, undo: undo, commit: commit ?? null };
        timer.restart();
    }
    function take() {
        const was = root.current;
        root.current = null;
        timer.stop();
        was?.undo();
    }
    function dismiss() {
        const was = root.current;
        root.current = null;
        timer.stop();
        was?.commit?.();
    }
    onHoveredChanged: {
        if (!root.current) return;
        if (root.hovered) timer.stop();
        else timer.restart();
    }
    Timer {
        id: timer
        interval: root.lifetime
        onTriggered: root.dismiss()
    }
}
