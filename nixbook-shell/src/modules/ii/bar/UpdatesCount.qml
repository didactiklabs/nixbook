pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import qs
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell

// NixOS update indicator: its panel (status line, Check / Execute / Logs,
// changelog, live log tail) opens and closes like the battery's: hovering
// opens it (unless popups are off or shown on click), a click opens it too
// (toggles it when a click is what shows them), and it closes a moment after
// the pointer left; right click re-checks.
MouseArea {
    id: root
    property bool vertical: Config.options.bar.vertical
    property bool isMaterial: Config.options.bar.cornerStyle === 3

    implicitWidth: vertical ? Appearance.sizes.verticalBarWidth : (contentLoader.item?.implicitWidth ?? 0)
    implicitHeight: vertical ? (contentLoader.item?.implicitHeight ?? 0) : Appearance.sizes.barHeight

    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    hoverEnabled: true

    readonly property bool busy: UpdateState.checking || UpdateState.updating
    // (A check alone isn't something to say.)
    visible: !Config.options.bar.onlyWhenNeeded.updates || UpdateState.updateAvailable || UpdateState.pendingRestart || UpdateState.updating
        || UpdateState.lastResult === "failed" || panel.open

    // One shared rotation angle: every icon variant binds `rotation` to it,
    // so stopping the check always snaps them back upright (a per-icon
    // RotationAnimation would freeze at its last angle).
    property real spin: 0
    // While it checks (seconds), not while it updates (minutes, an hour): a
    // moving icon in the bar has the whole screen drawn 60 times a second.
    readonly property bool spinning: UpdateState.checking
    onSpinningChanged: {
        if (!spinning) spin = 0
    }

    NumberAnimation on spin {
        from: 0
        to: 360
        duration: 1000
        loops: Animation.Infinite
        running: root.spinning
    }

    // When the panel resizes (a check finished: Execute + changelog appear),
    // the compositor can report a leave without the cursor moving: a leave
    // during a resize waits until it settled (400 ms), then the panel closes
    // as usual if the pointer isn't on it. (It used to wait for the pointer
    // to come back, and stayed open for good when it didn't.)
    property bool resizing: false

    HoverPanel {
        id: panel
        near: root.containsMouse || updatePopup.hovered
        held: root.resizing
    }

    function contentResized() {
        if (!panel.open) return
        root.resizing = true
        settleTimer.restart()
    }

    Timer {
        id: settleTimer
        interval: 400
        onTriggered: root.resizing = false
    }

    onClicked: (mouse) => {
        if (mouse.button === Qt.LeftButton) {
            panel.clicked()
        }
    }

    onPressed: (mouse) => {
        if (mouse.button === Qt.RightButton) {
            UpdateState.checkUpdate();
            mouse.accepted = false
        }
    }

    Loader {
        id: contentLoader
        anchors.centerIn: parent
        sourceComponent: root.vertical ? colContent : rowContent
    }

    Component {
        id: rowContent
        RowLayout {
            spacing: 4

            // Default
            MaterialSymbol {
                visible: !root.isMaterial
                Layout.alignment: Qt.AlignVCenter
                text: "deployed_code_update"
                iconSize: Appearance.font.pixelSize.normal
                color: UpdateState.needsAction ? Appearance.m3colors.m3error
                    : Appearance.colors.colOnLayer1
                rotation: root.spin
            }

            // Material
            Rectangle {
                visible: root.isMaterial
                width: 24
                height: 24
                radius: Appearance.rounding.full
                color: UpdateState.needsAction ? Appearance.m3colors.m3error
                    : Appearance.colors.colPrimary

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "deployed_code_update"
                    iconSize: Appearance.font.pixelSize.normal
                    color: Appearance.colors.colOnPrimary
                    rotation: root.spin
                }
            }
        }
    }

    Component {
        id: colContent
        ColumnLayout {
            spacing: 4

            MaterialSymbol {
                visible: !root.isMaterial
                Layout.alignment: Qt.AlignHCenter
                text: "deployed_code_update"
                iconSize: Appearance.font.pixelSize.normal
                color: UpdateState.needsAction ? Appearance.m3colors.m3error
                    : Appearance.colors.colOnLayer1
                rotation: root.spin
            }

            Rectangle {
                visible: root.isMaterial
                width: 24
                height: 24
                radius: Appearance.rounding.full
                color: UpdateState.needsAction ? Appearance.m3colors.m3error
                    : Appearance.colors.colPrimary
                Layout.alignment: Qt.AlignHCenter

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: "deployed_code_update"
                    iconSize: Appearance.font.pixelSize.normal
                    color: Appearance.colors.colOnPrimary
                    rotation: root.spin
                }
            }
        }
    }

    StyledPopup {
        id: updatePopup
        hoverTarget: root
        hoverMargin: 10
        shown: panel.open
        openDelay: 0

        UpdateControls {
            id: panelContent
            // Wider while a log is shown.
            panelWidth: panelContent.failed ? 600 : 420
            onImplicitWidthChanged: root.contentResized()
            onImplicitHeightChanged: root.contentResized()
        }
    }
}
