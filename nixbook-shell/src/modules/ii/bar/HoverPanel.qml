import QtQuick
import qs.modules.common

/**
 * When a bar widget's panel with controls is open: hovering the widget opens
 * it (unless popups are off, or shown on click), a click opens it too (and
 * closes it when a click is what shows it), it stays while the pointer is on
 * the widget or the panel, and closes a moment after it left. The widget sets
 * `near`, calls `clicked()` and shows its popup while `open`.
 */
Item {
    id: root
    // The pointer is on the widget or its panel.
    property bool near: false
    property bool open: false
    readonly property bool onHover: Config.options.bar.tooltips.enable && !Config.options.bar.tooltips.clickToShow
    visible: false

    function clicked() {
        openTimer.stop()
        root.open = root.onHover ? true : !root.open
    }
    onNearChanged: {
        if (root.near) {
            closeTimer.stop()
            if (!root.open && root.onHover) openTimer.restart()
        } else {
            openTimer.stop()
            if (root.open) closeTimer.restart()
        }
    }
    Timer {
        id: openTimer
        interval: 120
        onTriggered: if (root.near) root.open = true
    }
    Timer {
        id: closeTimer
        interval: 700
        onTriggered: if (!root.near) root.open = false
    }
}
