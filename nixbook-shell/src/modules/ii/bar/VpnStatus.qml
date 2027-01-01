pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import qs
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell

// VPN status indicator — port of the DMS vpn-dms plugin
// (formerly in nixbook's assets/dms) to nixbook-shell. Bar shows a lock icon per backend
// (coloured when connected); left click opens a panel with connect/disconnect
// plus Tailscale account/exit-node and NetBird profile switchers.
//
// This file is view-only: all state, caching and process work lives in the
// VpnState singleton (services/VpnState.qml) so the polling runs once for the
// whole shell instead of once per monitor, and so a finished switch can never
// have its refresh dropped by an in-flight poll.
MouseArea {
    id: root
    property bool vertical: Config.options.bar.vertical
    readonly property bool isMaterial: Config.options.bar.cornerStyle === 3

    visible: !Config.options.bar.onlyWhenNeeded.vpn || VpnState.tsConnected || VpnState.nbConnected || VpnState.busy
        || VpnState.opError !== "" || panel.open

    implicitWidth: vertical ? Appearance.sizes.verticalBarWidth : (contentLoader.item?.implicitWidth ?? 0)
    implicitHeight: vertical ? (contentLoader.item?.implicitHeight ?? 0) : Appearance.sizes.barHeight

    cursorShape: Qt.PointingHandCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    hoverEnabled: true

    // A click opens it; hovering shows the summary.
    HoverPanel {
        id: panel
        hoverOpens: false
        near: root.containsMouse || vpnPopup.hovered
        onOpenChanged: {
            if (panel.open) VpnState.panelOpened()
            else VpnState.panelClosed()
        }
    }
    Component.onDestruction: {
        if (panel.open) VpnState.panelClosed()
    }


    onClicked: (mouse) => {
        if (mouse.button === Qt.LeftButton) {
            panel.clicked()
            if (panel.open) {
                VpnState.refreshStatus()
                VpnState.refreshLists(false)
            }
        } else if (mouse.button === Qt.RightButton) {
            VpnState.refresh()
        }
    }

    // ---------------------------------------------------------------- Bar UI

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
                text: "vpn_lock"
                iconSize: Appearance.font.pixelSize.normal
                color: VpnState.tsConnected ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer2
            }
            MaterialSymbol {
                Layout.alignment: Qt.AlignVCenter
                text: "vpn_key"
                iconSize: Appearance.font.pixelSize.normal
                color: VpnState.nbConnected ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer2
            }
        }
    }

    Component {
        id: colContent
        ColumnLayout {
            spacing: 4
            MaterialSymbol {
                Layout.alignment: Qt.AlignHCenter
                text: "vpn_lock"
                iconSize: Appearance.font.pixelSize.normal
                color: VpnState.tsConnected ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer2
            }
            MaterialSymbol {
                Layout.alignment: Qt.AlignHCenter
                text: "vpn_key"
                iconSize: Appearance.font.pixelSize.normal
                color: VpnState.nbConnected ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer2
            }
        }
    }

    // ----------------------------------------------------------------- Panel

    // Hover tooltip: a quick status summary, hidden while the panel is open.
    StyledPopup {
        hoverTarget: root
        shown: !panel.open && root.containsMouse && Config.options.bar.tooltips.enable

        ColumnLayout {
            spacing: 4

            StyledPopupHeaderRow {
                icon: "vpn_lock"
                label: Translation.tr("VPN")
            }

            StyledPopupValueRow {
                Layout.fillWidth: true
                icon: VpnState.tsConnected ? "check_circle" : "cancel"
                label: "Tailscale"
                value: VpnState.tsConnected
                    ? (VpnState.tsSelectedNetwork || VpnState.tsStatusText) + (VpnState.tsIp ? " — " + VpnState.tsIp : "")
                    : VpnState.tsStatusText
            }

            StyledPopupValueRow {
                Layout.fillWidth: true
                visible: VpnState.tsConnected && VpnState.tsExitNode !== ""
                icon: "output"
                label: Translation.tr("Exit node")
                value: VpnState.tsExitNode
            }

            StyledPopupValueRow {
                Layout.fillWidth: true
                icon: VpnState.nbConnected ? "check_circle" : "cancel"
                label: "NetBird"
                value: VpnState.nbConnected
                    ? (VpnState.nbSelectedProfile || VpnState.nbStatusText) + (VpnState.nbIp ? " — " + VpnState.nbIp : "")
                    : VpnState.nbStatusText
            }

            StyledText {
                text: Translation.tr("Click to manage · right click to refresh")
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
        }
    }

    StyledPopup {
        id: vpnPopup
        hoverTarget: root
        hoverCue: false // the hover tooltip above has it
        hoverMargin: 10
        shown: panel.open
        openDelay: 0

        VpnControls {
            id: panelContent
            panelWidth: Math.round(460 * Math.max(1, Appearance.textScale))
        }
    }
}
