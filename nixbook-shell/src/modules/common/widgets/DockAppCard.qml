pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell

/**
 * What a dock button says of its app. Hovering it: its name and its open
 * windows, each to go to or close. Right click: the same as a menu, with the
 * app's own actions (its .desktop file's), a new window, pinning and closing.
 *
 * The button gives itself (`button`), whether the pointer is on it
 * (`pointed`), its `appId`, `desktopEntry` and
 * `toplevels`; it calls openMenu() on a right click and dismiss() on any other.
 * (No picture of the windows: niri gives none of a window that isn't shown.)
 */
Item {
    id: root
    required property Item button
    property string appId: ""
    property var desktopEntry: null
    property var toplevels: []
    // The button is being dragged: nothing.
    property bool suspended: false

    property bool open: false
    property bool menu: false
    // Clicked: not again until the pointer left.
    property bool dismissed: false
    // The pointer is on the button: said by what sees it there (its
    // InteractionFx covers the button, which itself never knows).
    property bool pointed: false
    readonly property bool near: root.pointed || (popup.item?.hovered ?? false)
    readonly property string name: root.desktopEntry?.name || (root.appId === "org.quickshell" ? "nixbook-shell" : root.appId)
    visible: false

    function openMenu() {
        openTimer.stop();
        root.menu = true;
        root.show();
    }
    function dismiss() {
        openTimer.stop();
        root.dismissed = true;
        root.open = false;
    }
    function show() {
        if (root.suspended) return;
        root.open = true;
        GlobalStates.dockCardOpened(root);
    }
    onPointedChanged: {
        if (!root.pointed) root.dismissed = false;
        else if (!root.open && !root.dismissed) {
            // Going along the dock, the next one comes at once.
            openTimer.interval = Date.now() - GlobalStates.dockCardClosedAt < 300 ? 60 : 350;
            openTimer.restart();
        }
    }
    onNearChanged: {
        if (root.near) closeTimer.stop();
        else {
            openTimer.stop();
            if (root.open) closeTimer.restart();
        }
    }
    onSuspendedChanged: if (root.suspended) root.dismiss()
    onOpenChanged: {
        GlobalStates.dockPopupsOpen += root.open ? 1 : -1;
        if (root.open) return;
        closeTimer.stop();
        GlobalStates.dockCardClosedAt = Date.now();
    }
    Component.onDestruction: if (root.open) GlobalStates.dockPopupsOpen -= 1
    Connections {
        target: GlobalStates
        enabled: root.open
        function onDockCardOpened(card) {
            if (card !== root) root.open = false;
        }
    }
    Timer {
        id: openTimer
        onTriggered: {
            if (!root.pointed || root.dismissed) return;
            root.menu = false;
            root.show();
        }
    }
    Timer {
        id: closeTimer
        interval: root.menu ? 500 : 300
        onTriggered: if (!root.near) root.open = false
    }

    component CardRow: RippleButton {
        id: row
        property string symbol: ""
        property string label: ""
        property bool strong: false
        signal closeClicked()
        property bool closable: false
        Layout.fillWidth: true
        implicitWidth: 40 + rowLabel.implicitWidth + 20 + (row.closable ? 30 : 0)
        implicitHeight: 34
        buttonRadius: Appearance.rounding.small
        contentItem: Item {
            MaterialSymbol {
                id: rowIcon
                x: 4
                anchors.verticalCenter: parent.verticalCenter
                text: row.symbol
                iconSize: Appearance.font.pixelSize.larger
                color: row.strong ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
            }
            StyledText {
                id: rowLabel
                anchors { left: rowIcon.right; leftMargin: 10; right: parent.right; rightMargin: row.closable ? 32 : 4; verticalCenter: parent.verticalCenter }
                text: row.label
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.small
                font.weight: row.strong ? Font.DemiBold : Font.Normal
                color: Appearance.colors.colOnLayer1
            }
        }
        // Over the row's own click.
        RippleButton {
            visible: row.closable
            z: 5
            anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
            implicitWidth: 26
            implicitHeight: 26
            buttonRadius: Appearance.rounding.full
            onClicked: row.closeClicked()
            contentItem: MaterialSymbol {
                horizontalAlignment: Text.AlignHCenter
                text: "close"
                iconSize: Appearance.font.pixelSize.normal
                color: Appearance.colors.colSubtext
            }
        }
    }
    component Line: Rectangle {
        Layout.fillWidth: true
        Layout.topMargin: 4
        Layout.bottomMargin: 4
        implicitHeight: 1
        color: Appearance.colors.colOutlineVariant
    }

    LazyLoader {
        id: popup
        active: root.open
        component: PopupWindow {
            id: window
            readonly property bool hovered: cardHover.hovered
            anchor.item: root.button
            anchor.edges: Edges.Top
            anchor.gravity: Edges.Top
            visible: true
            color: "transparent"
            implicitWidth: card.implicitWidth + Appearance.sizes.elevationMargin * 2
            // Close to the button, without a gap to cross.
            implicitHeight: card.implicitHeight + Appearance.sizes.elevationMargin + 2
            mask: Region { item: hoverArea }

            // Around everything, so that no row keeps the hover from it.
            Item {
            anchors.fill: parent
            HoverHandler { id: cardHover }
            Item {
                id: hoverArea
                anchors { fill: card; bottomMargin: -2 }
            }
            StyledRectangularShadow {
                target: card
                opacity: card.opacity
            }
            Rectangle {
                id: card
                x: Appearance.sizes.elevationMargin
                y: Appearance.sizes.elevationMargin
                implicitWidth: Math.min(340, Math.max(column.implicitWidth + 16, root.menu ? 220 : 0))
                implicitHeight: column.implicitHeight + 16
                radius: Appearance.rounding.normal + 2
                color: Appearance.colors.colPopup
                border.width: Appearance.glass.enabled ? 0 : 1
                border.color: Appearance.colors.colLayer0Border
                // Out of the button.
                property real t: 0
                NumberAnimation on t {
                    to: 1
                    duration: 170
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
                }
                opacity: Math.min(1, card.t * 1.8)
                transform: Scale {
                    origin.x: card.width / 2
                    origin.y: card.height
                    xScale: Appearance.still ? 1 : 0.88 + 0.12 * card.t
                    yScale: xScale
                }

                ColumnLayout {
                    id: column
                    anchors { fill: parent; margins: 8 }
                    spacing: 1
                    StyledText {
                        Layout.fillWidth: true
                        Layout.leftMargin: 8
                        Layout.rightMargin: 8
                        Layout.topMargin: 2
                        Layout.bottomMargin: root.menu || root.toplevels.length > 0 ? 4 : 2
                        text: root.name
                        elide: Text.ElideRight
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer1
                    }
                    Repeater {
                        model: root.toplevels.slice(0, 8)
                        delegate: CardRow {
                            required property var modelData
                            symbol: modelData.activated ? "radio_button_checked" : "web_asset"
                            strong: modelData.activated
                            label: modelData.title || root.name
                            closable: true
                            onClicked: {
                                modelData.activate();
                                root.dismiss();
                            }
                            onCloseClicked: modelData.close()
                        }
                    }
                    Line { visible: root.menu && root.toplevels.length > 0 && root.desktopEntry !== null }
                    Loader {
                        Layout.fillWidth: true
                        active: root.menu
                        visible: active
                        sourceComponent: ColumnLayout {
                            spacing: 1
                            readonly property var actions: Array.from(root.desktopEntry?.actions ?? [])
                            CardRow {
                                visible: root.desktopEntry !== null && !parent.actions.some(a => /^new-?window$/i.test(a.id))
                                symbol: "open_in_new"
                                label: root.toplevels.length > 0 ? Translation.tr("New window") : Translation.tr("Open")
                                onClicked: {
                                    AppLaunch.launchEntry(root.desktopEntry);
                                    root.dismiss();
                                }
                            }
                            Repeater {
                                model: parent.actions.slice(0, 8)
                                delegate: CardRow {
                                    required property var modelData
                                    symbol: "chevron_right"
                                    label: modelData.name
                                    onClicked: {
                                        AppLaunch.launchEntry(modelData, root.desktopEntry);
                                        root.dismiss();
                                    }
                                }
                            }
                            Line { visible: pinRow.visible || root.toplevels.length > 0 }
                            CardRow {
                                id: pinRow
                                visible: root.desktopEntry !== null || pinned
                                readonly property bool pinned: TaskbarApps.isPinned(root.appId)
                                symbol: pinned ? "keep_off" : "keep"
                                label: pinned ? Translation.tr("Remove from the dock") : Translation.tr("Keep in the dock")
                                onClicked: {
                                    root.dismiss();
                                    TaskbarApps.togglePin(root.appId);
                                }
                            }
                            CardRow {
                                visible: root.toplevels.length > 0
                                symbol: "close"
                                label: root.toplevels.length > 1 ? Translation.tr("Close all windows") : Translation.tr("Close the window")
                                onClicked: {
                                    for (const t of Array.from(root.toplevels)) t.close();
                                    root.dismiss();
                                }
                            }
                        }
                    }
                }
            }
            }
        }
    }
}
