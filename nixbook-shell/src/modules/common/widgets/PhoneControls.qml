pragma ComponentBehavior: Bound
import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell

/**
 * The phones of KDE Connect: each one's battery, signal and actions, pairing
 * requests. In the bar's popup and in the right panel's dialog.
 */
ColumnLayout {
    id: root
    spacing: 10
    // A file is being chosen: what holds this gets out of the way.
    signal leaving()
    // In the right panel.
    readonly property bool narrow: root.width < 320
    // The popup's width (0: as wide as what it is in). A zero-height row sets
    // it: a ColumnLayout works out its own implicitWidth.
    property real panelWidth: 0
    // Its name on top; a dialog has its own title.
    property bool heading: true
    Item {
        Layout.minimumWidth: root.panelWidth
        implicitHeight: 0
    }

    component ActionButton: RippleButtonWithIcon {
        Layout.fillWidth: true
        Layout.preferredWidth: 1 // equal halves
        buttonRadius: Appearance.rounding.normal
        horizontalPadding: root.narrow ? 6 : 10
    }

    RowLayout {
        Layout.fillWidth: true
        visible: root.heading
        spacing: 6
        MaterialSymbol {
            text: "devices"
            iconSize: Appearance.font.pixelSize.large
            color: Appearance.colors.colOnLayer1
        }
        StyledText {
            Layout.fillWidth: true
            text: Translation.tr("Phone Connect")
            font.weight: Font.DemiBold
            color: Appearance.colors.colOnLayer1
        }
        StyledText {
            visible: KdeConnect.selfName !== ""
            text: KdeConnect.selfName
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colOnLayer2
        }
    }

    StyledText {
        Layout.fillWidth: true
        visible: !KdeConnect.available || (KdeConnect.loaded && KdeConnect.devices.length === 0)
        wrapMode: Text.Wrap
        text: !KdeConnect.available
            ? Translation.tr("KDE Connect is not running (kdeconnectd).")
            : Translation.tr("No devices. Install KDE Connect on your phone and pair it on the same network.")
        color: Appearance.colors.colOnLayer2
    }

    // Incoming pairing requests
    Repeater {
        model: KdeConnect.pairRequests
        delegate: Rectangle {
            id: req
            required property var modelData
            Layout.fillWidth: true
            implicitHeight: reqCol.implicitHeight + 20
            radius: Appearance.rounding.normal
            color: Appearance.colors.colSecondaryContainer
            ColumnLayout {
                id: reqCol
                anchors.fill: parent
                anchors.margins: 10
                spacing: 6
                StyledText {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: Translation.tr("%1 wants to pair").arg(req.modelData.name)
                    color: Appearance.colors.colOnSecondaryContainer
                }
                StyledText {
                    visible: req.modelData.verificationKey !== ""
                    text: Translation.tr("Verification key: %1").arg(req.modelData.verificationKey)
                    font.family: Appearance.font.family.monospace
                    color: Appearance.colors.colOnSecondaryContainer
                }
                RowLayout {
                    Layout.fillWidth: true
                    ActionButton { materialIcon: "check"; mainText: Translation.tr("Accept"); onClicked: KdeConnect.acceptPairing(req.modelData.id) }
                    ActionButton { materialIcon: "close"; mainText: Translation.tr("Reject"); onClicked: KdeConnect.rejectPairing(req.modelData.id) }
                }
            }
        }
    }

    // Devices
    Repeater {
        model: KdeConnect.devices.filter(d => d.paired || (d.reachable && !d.pairRequested))
        delegate: Rectangle {
            id: card
            required property var modelData
            readonly property bool online: modelData.reachable && modelData.paired
            Layout.fillWidth: true
            implicitHeight: cardCol.implicitHeight + (root.narrow ? 16 : 24)
            radius: Appearance.rounding.normal
            color: Appearance.colors.colLayer2

            ColumnLayout {
                id: cardCol
                anchors.fill: parent
                anchors.margins: root.narrow ? 8 : 12
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    MaterialShapeWrappedMaterialSymbol {
                        text: KdeConnect.deviceIcon(card.modelData)
                        iconSize: Appearance.font.pixelSize.huge
                        wrappedShape: MaterialShape.Shape.Cookie7Sided
                        color: card.online ? Appearance.colors.colPrimaryContainer : Appearance.colors.colLayer3
                        colSymbol: card.online ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnLayer3
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: card.modelData.name
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colOnLayer2
                        }
                        StyledText {
                            text: !card.modelData.paired ? Translation.tr("Not paired")
                                : card.modelData.reachable ? Translation.tr("Connected") : Translation.tr("Disconnected")
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: card.online ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                        }
                    }
                    // Battery + signal
                    ColumnLayout {
                        visible: card.online
                        spacing: 2
                        RowLayout {
                            Layout.alignment: Qt.AlignRight
                            visible: card.modelData.battery >= 0
                            spacing: 2
                            MaterialSymbol {
                                text: KdeConnect.batteryIcon(card.modelData)
                                iconSize: Appearance.font.pixelSize.normal
                                color: Appearance.colors.colOnLayer2
                            }
                            StyledText {
                                text: card.modelData.battery + "%"
                                color: Appearance.colors.colOnLayer2
                            }
                        }
                        RowLayout {
                            Layout.alignment: Qt.AlignRight
                            visible: card.modelData.signal >= 0
                            spacing: 2
                            MaterialSymbol {
                                text: KdeConnect.signalIcon(card.modelData)
                                iconSize: Appearance.font.pixelSize.normal
                                color: Appearance.colors.colOnLayer2
                            }
                            StyledText {
                                text: card.modelData.network
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: Appearance.colors.colOnLayer2
                            }
                        }
                    }
                }

                GridLayout {
                    Layout.fillWidth: true
                    visible: card.online
                    columns: 2
                    rowSpacing: 6
                    columnSpacing: 6
                    ActionButton {
                        visible: KdeConnect.hasPlugin(card.modelData, "findmyphone")
                        materialIcon: "ring_volume"
                        mainText: Translation.tr("Find")
                        onClicked: KdeConnect.ring(card.modelData.id)
                    }
                    ActionButton {
                        visible: KdeConnect.hasPlugin(card.modelData, "ping")
                        materialIcon: "notifications_active"
                        mainText: Translation.tr("Ping")
                        onClicked: KdeConnect.ping(card.modelData.id)
                    }
                    ActionButton {
                        visible: KdeConnect.hasPlugin(card.modelData, "clipboard")
                        materialIcon: "content_paste_go"
                        mainText: Translation.tr("Clipboard")
                        onClicked: KdeConnect.sendClipboard(card.modelData.id)
                    }
                    ActionButton {
                        visible: KdeConnect.hasPlugin(card.modelData, "share")
                        materialIcon: "upload_file"
                        mainText: Translation.tr("Send file")
                        onClicked: {
                            root.leaving();
                            KdeConnect.pickAndShareFile(card.modelData.id);
                        }
                    }
                    ActionButton {
                        visible: KdeConnect.hasPlugin(card.modelData, "sftp")
                        materialIcon: "folder_open"
                        mainText: Translation.tr("Browse")
                        onClicked: KdeConnect.browse(card.modelData.id)
                    }
                    ActionButton {
                        visible: KdeConnect.hasPlugin(card.modelData, "sms")
                        materialIcon: "sms"
                        mainText: Translation.tr("Messages")
                        onClicked: KdeConnect.openSms(card.modelData.id)
                    }
                    ActionButton {
                        visible: KdeConnect.hasPlugin(card.modelData, "photo")
                        materialIcon: "photo_camera"
                        mainText: Translation.tr("Photo")
                        onClicked: KdeConnect.requestPhoto(card.modelData.id)
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    ActionButton {
                        visible: !card.modelData.paired && card.modelData.reachable
                        materialIcon: "link"
                        mainText: Translation.tr("Pair")
                        onClicked: KdeConnect.requestPairing(card.modelData.id)
                    }
                    ActionButton {
                        visible: card.modelData.paired
                        materialIcon: "link_off"
                        mainText: Translation.tr("Unpair")
                        onClicked: KdeConnect.unpair(card.modelData.id)
                    }
                }
            }
        }
    }

    StyledText {
        Layout.fillWidth: true
        visible: KdeConnect.lastError !== ""
        wrapMode: Text.Wrap
        text: KdeConnect.lastError
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.m3colors.m3error
    }
}
