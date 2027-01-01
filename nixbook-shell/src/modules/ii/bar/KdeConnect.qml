pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import qs
import QtQuick
import QtQuick.Layouts
import Quickshell

// KDE Connect ("Phone Connect", ported from DankMaterialShell's DankKDEConnect
// plugin). Bar: device icon + battery of the connected phone. Left click opens
// a panel with every paired device (battery, signal) and its actions: find
// (ring), ping, send clipboard, send a file, browse files, messages, photo,
// plus pairing requests. Right click refreshes. State: services/KdeConnect.qml.
MouseArea {
    id: root
    property bool vertical: Config.options.bar.vertical

    readonly property var device: KdeConnect.primaryDevice
    readonly property bool connected: device?.reachable ?? false
    readonly property int battery: device?.battery ?? -1
    readonly property bool lowBattery: connected && battery >= 0 && battery <= 15 && !(device?.charging ?? false)

    visible: !Config.options.bar.onlyWhenNeeded.phone || root.connected || panel.open
        || KdeConnect.pairRequests.length > 0

    readonly property color fg: !KdeConnect.available || !connected ? Appearance.colors.colOnLayer2
        : lowBattery ? Appearance.m3colors.m3error
        : Appearance.colors.colOnLayer1

    implicitWidth: vertical ? Appearance.sizes.verticalBarWidth : (contentLoader.item?.implicitWidth ?? 0)
    implicitHeight: vertical ? (contentLoader.item?.implicitHeight ?? 0) : Appearance.sizes.barHeight

    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    hoverEnabled: true

    // A click opens it: it has actions on the phone.
    HoverPanel {
        id: panel
        hoverOpens: false
        near: root.containsMouse || phonePopup.hovered
    }

    onClicked: mouse => {
        if (mouse.button === Qt.LeftButton) {
            panel.clicked();
            if (panel.open) KdeConnect.refresh();
        } else {
            KdeConnect.refresh();
        }
    }

    Component.onCompleted: KdeConnect.load()

    Loader {
        id: contentLoader
        anchors.centerIn: parent
        sourceComponent: root.vertical ? colContent : rowContent
    }

    Component {
        id: rowContent
        RowLayout {
            spacing: 4
            MaterialSymbol {
                Layout.alignment: Qt.AlignVCenter
                text: !KdeConnect.available ? "phonelink_off" : KdeConnect.deviceIcon(root.device)
                iconSize: Appearance.font.pixelSize.normal
                fill: root.connected ? 1 : 0
                color: root.fg
            }
            StyledText {
                Layout.alignment: Qt.AlignVCenter
                visible: root.connected && root.battery >= 0
                text: root.battery + "%"
                color: root.fg
            }
            MaterialSymbol {
                Layout.alignment: Qt.AlignVCenter
                visible: root.connected && (root.device?.charging ?? false)
                text: "bolt"
                iconSize: Appearance.font.pixelSize.small
                color: root.fg
            }
        }
    }

    Component {
        id: colContent
        ColumnLayout {
            spacing: 2
            MaterialSymbol {
                Layout.alignment: Qt.AlignHCenter
                text: !KdeConnect.available ? "phonelink_off" : KdeConnect.deviceIcon(root.device)
                iconSize: Appearance.font.pixelSize.normal
                fill: root.connected ? 1 : 0
                color: root.fg
            }
            StyledText {
                Layout.alignment: Qt.AlignHCenter
                visible: root.connected && root.battery >= 0
                text: root.battery
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: root.fg
            }
        }
    }


    StyledPopup {
        id: phonePopup
        hoverTarget: root
        hoverMargin: 10
        shown: panel.open
        openDelay: 0

        PhoneControls {
            panelWidth: Math.round(400 * Math.max(1, Appearance.textScale))
            onLeaving: panel.open = false
        }
    }
}
