import QtQuick
import Quickshell
import qs
import qs.services

/**
 * A bar widget's panel opened from elsewhere (GlobalStates.barPanelAsked), on
 * the screen in use: `summoned` shows the widget, were it hidden for having
 * nothing to say, until its panel closes. Left alone, it closes after a while.
 */
Item {
    id: root
    property string name
    required property HoverPanel opens
    property bool summoned: false
    visible: false

    Connections {
        target: GlobalStates
        function onBarPanelAsked(name) {
            const here = root.QsWindow.window?.screen?.name ?? "";
            if (name !== root.name || (WM.focusedMonitor && here !== WM.focusedMonitor.name)) return;
            root.summoned = true;
            openLater.restart();
        }
    }
    // Once the widget has its place in the bar.
    Timer {
        id: openLater
        interval: 60
        onTriggered: {
            root.opens.open = true;
            unused.restart();
        }
    }
    Timer {
        id: unused
        interval: 10000
        onTriggered: if (!root.opens.near) root.opens.open = false
    }
    Connections {
        target: root.opens
        function onOpenChanged() {
            if (!root.opens.open) root.summoned = false;
        }
    }
}
