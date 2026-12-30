import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts

StyledPopup {
    id: root

    function formatKB(kb) {
        return (kb / (1024 * 1024)).toFixed(1) + " GB"
    }
    function formatBytes(bytes) {
        const mb = bytes / (1024 * 1024);
        return mb >= 1024 ? `${(mb / 1024).toFixed(1)} GB` : `${Math.round(mb)} MB`;
    }
    // The apps are only measured while the popup is there.
    onActiveChanged: BusyApps.watch(root, root.active)
    Component.onDestruction: BusyApps.watch(root, false)

    Column {
        spacing: 5

        Row {
            id: cards
            spacing: 5

            Column {
                spacing: 5

                ResourceCard {
                    label: "RAM"
                    iconText: "memory"
                    iconShape: MaterialShape.Shape.Clover4Leaf
                    value: ResourceUsage.memoryUsed / ResourceUsage.memoryTotal
                    sublabel: root.formatKB(ResourceUsage.memoryUsed) + " / " + root.formatKB(ResourceUsage.memoryTotal)
                }

                ResourceCard {
                    label: "CPU"
                    iconText: "planner_review"
                    iconShape: MaterialShape.Shape.Gem
                    value: ResourceUsage.cpuUsage
                    sublabel: `${Math.round(ResourceUsage.cpuTemp)}°C`
                    sublabelColor: ResourceUsage.cpuTemp > 80 ? Appearance.colors.colError
                        : ResourceUsage.cpuTemp > 60 ? Appearance.m3colors.m3tertiary
                        : Appearance.colors.colOnLayer1
                }
            }

            Column {
                spacing: 5

                ResourceCard {
                    label: Translation.tr("Swap")
                    iconText: "swap_horiz"
                    iconShape: MaterialShape.Shape.Bun
                    value: ResourceUsage.swapUsedPercentage
                    sublabel: root.formatKB(ResourceUsage.swapUsed) + " / " + root.formatKB(ResourceUsage.swapTotal)
                }

                ResourceCard {
                    label: "Disk"
                    iconText: "hard_drive"
                    iconShape: MaterialShape.Shape.Circle
                    value: ResourceUsage.diskUsedPercentage
                    sublabel: root.formatKB(ResourceUsage.diskUsed) + " / " + root.formatKB(ResourceUsage.diskTotal)
                }
            }
        }

        // What uses the processor now, the busiest first. The button at a
        // row's end asks it to close (a second click confirms).
        Rectangle {
            width: cards.width
            height: busyList.implicitHeight + 20
            radius: 16
            color: Appearance.colors.colSurfaceContainerLow

            ColumnLayout {
                id: busyList
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10; leftMargin: 12 }
                spacing: 2

                Repeater {
                    // By place: the rows stay while the apps in them change.
                    model: 5
                    delegate: RowLayout {
                        id: busyRow
                        required property int index
                        readonly property var app: BusyApps.apps[index] ?? null
                        property bool confirming: false
                        // Another app in this place: not the one asked about.
                        property string confirmedName: ""
                        onAppChanged: if (busyRow.app?.name !== busyRow.confirmedName) busyRow.confirming = false
                        Layout.fillWidth: true
                        // Its height from the start: the popup doesn't grow
                        // once the first reading comes.
                        Layout.preferredHeight: 26
                        spacing: 8

                        StyledText {
                            Layout.fillWidth: true
                            text: busyRow.app?.name ?? (busyRow.index === 0 && !BusyApps.measured ? Translation.tr("Measuring…") : "")
                            elide: Text.ElideRight
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: busyRow.app ? Appearance.colors.colOnSurface : Appearance.colors.colSubtext
                        }
                        StyledText {
                            visible: busyRow.app !== null
                            text: root.formatBytes(busyRow.app?.memory ?? 0)
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            font.features: { "tnum": 1 }
                            color: Appearance.colors.colSubtext
                        }
                        StyledText {
                            visible: busyRow.app !== null
                            Layout.preferredWidth: 36
                            horizontalAlignment: Text.AlignRight
                            text: `${Math.round((busyRow.app?.cpu ?? 0) * 100)}%`
                            font.pixelSize: Appearance.font.pixelSize.small
                            font.weight: Font.Medium
                            font.features: { "tnum": 1 }
                            color: (busyRow.app?.cpu ?? 0) > 0.5 ? Appearance.colors.colError : Appearance.colors.colPrimary
                        }
                        RippleButton {
                            implicitWidth: 24
                            implicitHeight: 24
                            buttonRadius: Appearance.rounding.full
                            opacity: busyRow.app?.own ? 1 : 0
                            enabled: busyRow.app?.own ?? false
                            colBackground: busyRow.confirming ? Appearance.colors.colErrorContainer : "transparent"
                            releaseAction: () => {
                                if (busyRow.confirming) {
                                    BusyApps.end(busyRow.app);
                                    busyRow.confirming = false;
                                } else {
                                    busyRow.confirmedName = busyRow.app.name;
                                    busyRow.confirming = true;
                                    confirmTimer.restart();
                                }
                            }
                            contentItem: MaterialSymbol {
                                anchors.centerIn: parent
                                horizontalAlignment: Text.AlignHCenter
                                text: busyRow.confirming ? "check" : "close"
                                iconSize: Appearance.font.pixelSize.normal
                                color: busyRow.confirming ? Appearance.colors.colOnErrorContainer : Appearance.colors.colSubtext
                            }
                            Timer {
                                id: confirmTimer
                                interval: 3000
                                onTriggered: busyRow.confirming = false
                            }
                        }
                    }
                }
            }
        }
    }
}
