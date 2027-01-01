import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * DAI's chat (and the translator, when on) in a window of its own: where its
 * speech bubble expands to, with more room, tabs and the whole history.
 * Mod+Space opens it, calls it back, closes it (GlobalStates.toggleChat). It
 * was a panel on the left edge until 2027-01-02, with its own pin, width and
 * place on the screen: a window is given all that by niri.
 *
 * It opens floating (niri's window rule); tiled by hand, it opens tiled the
 * next time, with the same width (Persistent.states.chatWindow).
 */
Scope {
    id: root
    readonly property string title: "DAI"
    readonly property var saved: Persistent.states.chatWindow
    readonly property real defaultWidth: root.saved.width > 0 ? root.saved.width : 720 * Math.max(1, Appearance.textScale)
    readonly property real defaultHeight: root.saved.height > 0 ? root.saved.height : 860

    // The window as the compositor has it; null while closed (or under one
    // that doesn't say).
    readonly property var win: WM.windowList.find(w => w.appId === "org.quickshell" && w.title === root.title) ?? null
    readonly property bool floating: root.win?.floating ?? false
    // Put away while a part of the screen is picked for the chat (tiled, it
    // is beside what is picked, not over it).
    property bool snipping: false

    Binding {
        target: GlobalStates
        property: "chatWindowSeen"
        value: GlobalStates.chatWindowOpen && !GlobalStates.screenLocked
            && (root.win === null || WM.workspaces.some(ws => ws.id === root.win.workspaceId && ws.is_active))
    }
    Binding {
        target: GlobalStates
        property: "chatWindowFocused"
        value: GlobalStates.chatWindowOpen && (root.win?.focused ?? windowLoader.item?.active ?? false)
    }

    // Tiled the last time: again (the rule opened it floating). What the user
    // makes of it after that is kept for the next time.
    property bool tiling: false
    property string knownId: ""
    onWinChanged: root.follow()
    function follow() {
        const id = root.win?.id ?? "";
        if (id === root.knownId) {
            if (id !== "" && !root.tiling) root.saved.tiled = !root.win.floating;
            return;
        }
        root.knownId = id;
        root.tiling = id !== "" && root.saved.tiled && root.win.floating;
        if (!root.tiling) {
            // Floating after it was tiled: a window opens at the size it had.
            const w = Math.round(root.defaultWidth), h = Math.round(root.defaultHeight);
            if (id !== "" && root.win.floating && (Math.abs(root.win.width - w) > 1 || Math.abs(root.win.height - h) > 1))
                Quickshell.execDetached(["sh", "-c",
                    'niri msg action set-window-width --id "$1" "$2"; niri msg action set-window-height --id "$1" "$3"; niri msg action center-window --id "$1"',
                    "size", id, String(w), String(h)]);
            return;
        }
        tilingOver.restart();
        Quickshell.execDetached(["sh", "-c",
            'niri msg action move-window-to-tiling --id "$1"; [ "$2" -gt 0 ] && niri msg action set-window-width --id "$1" "$2"; niri msg action focus-window --id "$1"',
            "tile", id, String(Math.round(root.saved.tiledWidth))]);
    }
    Timer {
        id: tilingOver
        interval: 1500
        onTriggered: root.tiling = false
    }
    // Its size, a moment after it settled.
    function sizeChanged() {
        if (root.win !== null && !root.tiling) keepSize.restart();
    }
    Timer {
        id: keepSize
        interval: 600
        onTriggered: {
            const w = windowLoader.item;
            if (!w || !w.visible || root.win === null || root.tiling) return;
            if (root.floating) {
                root.saved.width = w.width;
                root.saved.height = w.height;
            } else {
                root.saved.tiledWidth = w.width;
            }
        }
    }

    Connections {
        target: GlobalStates
        function onChatWindowOpenChanged() {
            if (GlobalStates.chatWindowOpen) windowLoader.everOpened = true;
            root.sync();
        }
        // To the front, wherever it is.
        function onAiChatRequested() {
            if (root.win !== null && !root.win.focused) WM.focusWindow(root.win.id);
        }
        function onChatSnippingChanged() {
            root.snipping = GlobalStates.chatSnipping && root.floating;
            root.sync();
        }
    }
    function sync() {
        if (windowLoader.item) windowLoader.item.visible = GlobalStates.chatWindowOpen && !root.snipping;
    }

    Loader {
        id: windowLoader
        property bool everOpened: false
        active: everOpened || Preloader.chat

        sourceComponent: FloatingWindow {
            id: chatWindow
            readonly property bool active: body.Window.active
            title: root.title
            visible: false
            implicitWidth: Math.round(root.defaultWidth)
            implicitHeight: Math.round(root.defaultHeight)
            minimumSize: Qt.size(360, 420)
            color: Appearance.colors.colWindow

            Component.onCompleted: Qt.callLater(root.sync)
            onWidthChanged: root.sizeChanged()
            onHeightChanged: root.sizeChanged()
            // Closed by the compositor (Mod+A…), not put away for a snip.
            onClosed: if (!root.snipping) GlobalStates.chatWindowOpen = false
            onVisibleChanged: {
                if (visible) Qt.callLater(content.focusActiveItem);
                else if (!root.snipping && GlobalStates.chatWindowOpen) GlobalStates.chatWindowOpen = false;
            }

            Item {
                id: body
                anchors.fill: parent

                // Floating it is a dialog: Escape closes it. Tiled it is part
                // of the layout, and stays.
                Keys.onEscapePressed: event => {
                    if (root.win !== null && !root.floating) event.accepted = false;
                    else GlobalStates.chatWindowOpen = false;
                }

                // The theme's character, small, as on the side panel.
                ChiikawaDecor { anchors.fill: parent }
                GhibliDecor { anchors.fill: parent }

                ChatWindowContent {
                    id: content
                }

                // An agent is at work on the desktop: its clicks never press
                // anything here (its keys are refused in the shell's windows).
                MouseArea {
                    anchors.fill: parent
                    visible: MakeWay.active
                    z: 100
                    acceptedButtons: Qt.AllButtons
                    hoverEnabled: true
                    onWheel: wheel => wheel.accepted = true
                    Rectangle {
                        anchors.top: parent.top
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.topMargin: 8
                        width: makeWayLabel.implicitWidth + 24
                        height: makeWayLabel.implicitHeight + 10
                        radius: Math.min(height / 2, Appearance.rounding.full)
                        color: Appearance.colors.colPrimary
                        StyledText {
                            id: makeWayLabel
                            anchors.centerIn: parent
                            text: Translation.tr("DAI is using your desktop · Mod+Shift+Esc stops it")
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colOnPrimary
                        }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "chat"
        function toggle(): void { GlobalStates.toggleChat(); }
        function open(): void { GlobalStates.openChat(); }
        function close(): void { GlobalStates.chatWindowOpen = false; }
        function status(): string {
            return JSON.stringify({ open: GlobalStates.chatWindowOpen, onScreen: GlobalStates.chatWindowSeen,
                focused: GlobalStates.chatWindowFocused, tiled: root.win !== null && !root.floating });
        }
    }
    // Its name as a panel: key bindings made before.
    IpcHandler {
        target: "sidebarLeft"
        function toggle(): void { GlobalStates.toggleChat(); }
        function open(): void { GlobalStates.openChat(); }
        function close(): void { GlobalStates.chatWindowOpen = false; }
    }
}
