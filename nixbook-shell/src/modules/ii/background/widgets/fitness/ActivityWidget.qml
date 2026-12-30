import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.common.widgets.widgetCanvas
import qs.modules.ii.background.widgets

// SparkyFitness's activity on the desktop (services/SparkyFitness.qml), as
// logged there (a watch's sync, the app): today's time trained and calories
// burned, the week, the streak, today's sessions, and the last 12 weeks as a
// heatmap of the minutes trained (hover a day for its numbers). On the
// desktop's grid: 2 columns wide (its corner drags it to 3 or 4, a column
// at a time), 2 rows tall, or what its content needs when more.
AbstractBackgroundWidget {
    id: root
    configEntryName: "activity"
    hoverEnabled: true

    readonly property int columns: root.screenValue("columns", 2)
    property int columnsDragged: 0
    readonly property int shownColumns: root.columnsDragged || root.columns
    implicitWidth: DesktopWidgets.spanWidth(root.shownColumns)
    implicitHeight: DesktopWidgets.cardHeight(content.implicitHeight + 32, root.known ? 2 : 1)

    readonly property var activity: SparkyFitness.data?.activity ?? null
    readonly property var days: (SparkyFitness.data?.days ?? []).slice(-84)
    readonly property int busiest: Math.max(60, ...root.days.map(d => d.minutes))
    readonly property bool known: SparkyFitness.ready && root.activity !== null

    onDesktopVisibleChanged: SparkyFitness.watch(root, root.desktopVisible)
    Component.onCompleted: SparkyFitness.watch(root, root.desktopVisible)
    Component.onDestruction: SparkyFitness.watch(root, false)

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

            FitnessHeader {
                Layout.fillWidth: true
                symbol: "fitness_center"
                title: Translation.tr("Activity")
            }

            RowLayout {
                Layout.fillWidth: true
                visible: root.known
                spacing: 4
                FitnessStat { Layout.fillWidth: true; Layout.preferredWidth: 1; value: root.activity?.today.minutes ?? 0; label: Translation.tr("min today"); tone: Appearance.colors.colPrimary }
                FitnessStat { Layout.fillWidth: true; Layout.preferredWidth: 1; value: root.activity?.today.calories ?? 0; label: Translation.tr("kcal burned"); tone: Appearance.colors.colTertiary }
                FitnessStat { Layout.fillWidth: true; Layout.preferredWidth: 1; value: root.activity?.week.minutes ?? 0; label: Translation.tr("min in 7 days"); tone: Appearance.colors.colSecondary }
            }

            // Today's sessions (three at most).
            ColumnLayout {
                Layout.fillWidth: true
                visible: root.known
                spacing: 2
                Repeater {
                    model: (root.activity?.today.sessions ?? []).slice(0, 2)
                    delegate: RowLayout {
                        id: sessionRow
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 6
                        MaterialSymbol {
                            text: sessionRow.modelData.kind === "workout" ? "exercise" : "directions_run"
                            iconSize: Appearance.font.pixelSize.normal
                            color: Appearance.colors.colPrimary
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: sessionRow.modelData.name
                            elide: Text.ElideRight
                            color: Appearance.colors.colOnPrimaryContainer
                        }
                        StyledText {
                            text: [sessionRow.modelData.minutes > 0 ? Translation.tr("%1 min").arg(sessionRow.modelData.minutes) : "",
                                sessionRow.modelData.calories > 0 ? `${sessionRow.modelData.calories} kcal` : ""].filter(s => s).join(" · ")
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                        }
                    }
                }
                StyledText {
                    visible: (root.activity?.today.sessions ?? []).length === 0
                    text: Translation.tr("No workout yet today")
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                }
            }

            // The last block at the bottom when the card is taller than its content.
            Item {
                Layout.fillHeight: true
            }

            // The last 12 weeks, the streak and the week.
            RowLayout {
                Layout.fillWidth: true
                visible: root.known
                spacing: 12
                FitnessHeatmap {
                    id: heatmap
                    cell: 8
                    days: root.days
                    colorFor: day => day.minutes > 0 || day.sessions > 0
                        ? ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colLayer1, 0.35 + 0.65 * Math.min(1, day.minutes / root.busiest))
                        : heatmap.emptyColor
                    describe: day => `${Qt.formatDate(new Date(day.date + "T12:00:00"), "ddd d MMM")} · `
                        + (day.sessions > 0 ? `${Translation.tr("%1 min").arg(day.minutes)} · ${day.calories} kcal` : "—")
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    spacing: 2
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        MaterialSymbol {
                            text: "local_fire_department"
                            fill: 1
                            iconSize: Appearance.font.pixelSize.larger
                            color: (root.activity?.streak ?? 0) > 0 ? "#ff9800" : Appearance.colors.colSubtext
                        }
                        StyledText {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            text: Translation.tr("%1-day streak").arg(root.activity?.streak ?? 0)
                            font.weight: Font.Medium
                            color: Appearance.colors.colOnPrimaryContainer
                        }
                    }
                    StyledText {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                        text: Translation.tr("%1 of the last 7 days").arg(root.activity?.week.days ?? 0)
                    }
                    StyledText {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colOnPrimaryContainer
                        // The day hovered, else today: the line is always
                        // there (the card doesn't grow on hover).
                        text: heatmap.hovered || (root.days.length > 0 ? heatmap.describe(root.days[root.days.length - 1]) : "")
                    }
                }
            }

            FitnessPlaceholder {
                Layout.fillWidth: true
                visible: !root.known
            }
        }
    }

    ColumnResizer {
        widget: root
    }
}
