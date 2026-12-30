import QtQuick
import qs
import qs.modules.common

/**
 * When a bar widget's panel with controls is open. Hovering the widget opens
 * it (unless popups are off, shown on click, or `hoverOpens` is false), a click
 * opens it too (and closes it when a click is what shows it), it stays while
 * the pointer is on the widget or the panel. Put it straight in the widget the
 * popup is for (its `hoverTarget`), set `near`, call `clicked()`, and give the
 * popup `shown: panel.open` and `openDelay: 0`.
 *
 * The waits are the usual ones of hover cards (Radix, Base UI): a short one to
 * open, so crossing the bar opens nothing, and 300 ms to close, enough to
 * cross the gap to the panel or slip off it, too short to be waited for.
 * Another widget's popup coming up closes it at once.
 */
Item {
    id: root
    // The pointer is on the widget or its panel.
    property bool near: false
    property bool open: false
    // Opened by a click only.
    property bool hoverOpens: true
    // Not to be closed now (the panel is being resized: the compositor can
    // report a leave without the pointer moving).
    property bool held: false
    readonly property bool onHover: root.hoverOpens
        && Config.options.bar.tooltips.enable && !Config.options.bar.tooltips.clickToShow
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
            if (root.open && !root.held) closeTimer.restart()
        }
    }
    onHeldChanged: {
        if (root.held) closeTimer.stop()
        else if (root.open && !root.near) closeTimer.restart()
    }
    Timer {
        id: openTimer
        interval: 120
        onTriggered: if (root.near) root.open = true
    }
    Timer {
        id: closeTimer
        interval: 300
        onTriggered: if (!root.near) root.open = false
    }
    Connections {
        target: GlobalStates
        enabled: root.open
        function onBarPopupOpened(hoverTarget) {
            if (hoverTarget !== root.parent) root.open = false
        }
    }
}
