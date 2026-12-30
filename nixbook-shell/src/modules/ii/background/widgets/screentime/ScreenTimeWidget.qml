import QtQuick
import QtQuick.Layouts
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.common.widgets.widgetCanvas
import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.fitness

// Time on this computer (services/ScreenTime.qml): today's total against the
// other days, the week as bars (a click shows that day's apps) and the apps
// it went to. On the desktop's grid, as the Activity widget.
AbstractBackgroundWidget {
    id: root
    configEntryName: "screenTime"
    hoverEnabled: true

    readonly property int columns: root.screenValue("columns", 2)
    property int columnsDragged: 0
    readonly property int shownColumns: root.columnsDragged || root.columns
    implicitWidth: DesktopWidgets.spanWidth(root.shownColumns)
    implicitHeight: DesktopWidgets.cardHeight(content.implicitHeight + 32)

    readonly property var days: ScreenTime.days
    // The day shown: the one picked, by date (the list moves on at midnight),
    // else today.
    property string picked: ""
    readonly property var day: root.days.find(d => d.date === root.picked) ?? root.days[root.days.length - 1] ?? null
    readonly property bool today: root.day?.date === root.days[root.days.length - 1]?.date
    readonly property real longest: Math.max(3600, ...root.days.map(d => d.seconds))
    // The average of the other days with some use.
    readonly property real average: {
        const others = root.days.filter(d => d.date !== root.day?.date && d.seconds > 600);
        return others.length > 0 ? others.reduce((sum, d) => sum + d.seconds, 0) / others.length : 0;
    }
    readonly property var apps: (root.day?.apps ?? []).slice(0, 4)

    onDesktopVisibleChanged: ScreenTime.watch(root, root.desktopVisible)
    Component.onCompleted: ScreenTime.watch(root, root.desktopVisible)
    Component.onDestruction: ScreenTime.watch(root, false)

    WidgetShadow {
        target: card
        visible: Config.options.background.widgets.shadow
    }
    WidgetOutline {
        target: card
    }

    Rectangle {
        id: card
        anchors.fill: parent
        color: Appearance.colors.colWidgetCard
        radius: DesktopWidgets.radius(Appearance.rounding?.verylarge ?? 30)

        FastBlurred {
            anchors.fill: parent
            blurSource: root.wallpaperItem
            cardRadius: card.radius
            tint: Appearance.colors.colLayer1
            tintOpacity: 0.55
            trackX: root.x
            trackY: root.y
            visible: Config.options.background.widgets.blurWidgets
        }

        ColumnLayout {
            id: content
            anchors { fill: parent; margins: 16 }
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                MaterialSymbol {
                    text: "hourglass_bottom"
                    iconSize: Appearance.font.pixelSize.larger
                    color: Appearance.colors.colPrimary
                }
                StyledText {
                    Layout.fillWidth: true
                    text: Translation.tr("Screen time")
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.large
                    font.weight: Font.Medium
                    color: Appearance.colors.colOnPrimaryContainer
                }
                StyledText {
                    visible: ScreenTime.enabled && root.day !== null
                    text: root.today ? Translation.tr("Today")
                        : new Date(`${root.day?.date}T12:00:00`).toLocaleDateString(Translation.locale, "ddd d MMM")
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                }
            }

            RowLayout {
                Layout.fillWidth: true
                visible: ScreenTime.enabled
                spacing: 8
                StyledText {
                    text: ScreenTime.text(root.day?.seconds ?? 0)
                    font.pixelSize: 28
                    font.weight: Font.Medium
                    font.features: { "tnum": 1 }
                    color: Appearance.colors.colPrimary
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: root.average > 0
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideRight
                    text: Translation.tr("%1 a day").arg(ScreenTime.text(root.average))
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                }
            }

            // The week: a bar a day, the one shown in the accent colour.
            RowLayout {
                Layout.fillWidth: true
                visible: ScreenTime.enabled
                spacing: 6
                Repeater {
                    model: root.days
                    delegate: MouseArea {
                        id: dayBar
                        required property var modelData
                        readonly property bool shown: root.day?.date === dayBar.modelData.date
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        implicitHeight: 58
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.picked = dayBar.modelData.date
                        Rectangle {
                            anchors { left: parent.left; right: parent.right; bottom: dayLabel.top; bottomMargin: 3 }
                            height: Math.max(4, 40 * dayBar.modelData.seconds / root.longest)
                            radius: Math.min(5, height / 2)
                            color: dayBar.shown ? Appearance.colors.colPrimary
                                : ColorUtils.transparentize(Appearance.colors.colPrimary, dayBar.containsMouse ? 0.45 : 0.68)
                        }
                        StyledText {
                            id: dayLabel
                            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
                            text: Translation.locale.dayName(new Date(`${dayBar.modelData.date}T12:00:00`).getDay(), Locale.NarrowFormat)
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            color: dayBar.shown ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                visible: ScreenTime.enabled
                spacing: 6
                Repeater {
                    model: root.apps
                    delegate: RowLayout {
                        id: appRow
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 8
                        Image {
                            Layout.preferredWidth: 20
                            Layout.preferredHeight: 20
                            sourceSize: Qt.size(40, 40)
                            asynchronous: true
                            source: Quickshell.iconPath(AppSearch.guessIcon(appRow.modelData.id), "application-x-executable")
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: appRow.modelData.name
                            elide: Text.ElideRight
                            color: Appearance.colors.colOnPrimaryContainer
                        }
                        StyledText {
                            text: ScreenTime.text(appRow.modelData.seconds)
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            font.features: { "tnum": 1 }
                            color: Appearance.colors.colSubtext
                        }
                    }
                }
                StyledText {
                    visible: root.apps.length === 0
                    text: Translation.tr("Nothing recorded")
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                }
            }

            // Not recorded: said, and turned on from here.
            StyledText {
                Layout.fillWidth: true
                visible: ScreenTime.data !== null && !ScreenTime.enabled
                wrapMode: Text.Wrap
                text: Translation.tr("The time per app isn't recorded. Turned on, it stays on this computer: app names and times only.")
                color: Appearance.colors.colOnPrimaryContainer
            }
            FitnessButton {
                Layout.fillWidth: true
                visible: ScreenTime.data !== null && !ScreenTime.enabled
                symbol: "play_arrow"
                label: Translation.tr("Record it")
                onActivated: ScreenTime.enable()
            }
            Item {
                Layout.fillHeight: true
            }
        }
    }

    ColumnResizer {
        widget: root
    }
}
