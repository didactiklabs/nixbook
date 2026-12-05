import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.common.widgets.widgetCanvas
import qs.modules.ii.background.widgets

// SparkyFitness's food diary on the desktop (services/SparkyFitness.qml):
// today's calories against the day's goal (a ring, what is left, what
// training burned), protein, carbs, fat and water against theirs, and the
// last 12 weeks as a heatmap of the calories eaten against the goal: the
// days on target (within 10 %) full, under it lighter, over it in the
// error colour (hover a day for its numbers).
AbstractBackgroundWidget {
    id: root
    configEntryName: "nutrition"
    hoverEnabled: true

    implicitWidth: 330
    implicitHeight: Math.max(250, content.implicitHeight + 32)

    readonly property var nutrition: SparkyFitness.data?.nutrition ?? null
    readonly property var days: (SparkyFitness.data?.days ?? []).slice(-84)
    readonly property bool known: SparkyFitness.ready && root.nutrition !== null
    readonly property var calories: root.nutrition?.calories ?? ({ eaten: 0, goal: 0, burned: 0, remaining: 0 })
    readonly property bool over: root.calories.goal > 0 && root.calories.remaining < 0

    onDesktopVisibleChanged: SparkyFitness.watch(root, root.desktopVisible)
    Component.onCompleted: SparkyFitness.watch(root, root.desktopVisible)
    Component.onDestruction: SparkyFitness.watch(root, false)

    // A day's cell: eaten / goal.
    function dayColor(day, empty) {
        if (day.eaten <= 0) return empty;
        if (day.goal <= 0) return ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colLayer1, 0.5);
        const ratio = day.eaten / day.goal;
        if (ratio > 1.1) return ColorUtils.mix(Appearance.colors.colError, Appearance.colors.colLayer1, Math.min(1, 0.55 + (ratio - 1.1) * 1.5));
        if (ratio >= 0.9) return Appearance.colors.colPrimary;
        return ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colLayer1, 0.2 + 0.5 * ratio);
    }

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
        radius: Appearance.rounding?.verylarge ?? 30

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
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
            spacing: 10

            FitnessHeader {
                Layout.fillWidth: true
                symbol: "nutrition"
                title: Translation.tr("Nutrition")
            }

            // Calories: the ring, then protein, carbs, fat and water.
            RowLayout {
                Layout.fillWidth: true
                visible: root.known
                spacing: 14

                Item {
                    implicitWidth: 104
                    implicitHeight: 104
                    ClippedOutlineCircularProgress {
                        anchors.fill: parent
                        implicitSize: 104
                        lineWidth: 9
                        gapAngle: 0
                        enableAnimation: false
                        value: root.calories.goal > 0 ? Math.min(1, root.calories.eaten / root.calories.goal) : 0
                        colPrimary: root.over ? Appearance.colors.colError : Appearance.colors.colPrimary
                        colSecondary: ColorUtils.transparentize(Appearance.colors.colOnLayer1, 0.85)
                    }
                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: -2
                        StyledText {
                            Layout.alignment: Qt.AlignHCenter
                            text: String(Math.abs(root.calories.remaining))
                            font.pixelSize: 26
                            font.weight: Font.Medium
                            color: root.over ? Appearance.colors.colError : Appearance.colors.colOnPrimaryContainer
                        }
                        StyledText {
                            Layout.alignment: Qt.AlignHCenter
                            text: root.over ? Translation.tr("kcal over") : Translation.tr("kcal left")
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    MacroBar { Layout.fillWidth: true; label: Translation.tr("Protein"); macro: root.nutrition?.protein; unit: "g"; tone: Appearance.colors.colPrimary }
                    MacroBar { Layout.fillWidth: true; label: Translation.tr("Carbs"); macro: root.nutrition?.carbs; unit: "g"; tone: Appearance.colors.colTertiary }
                    MacroBar { Layout.fillWidth: true; label: Translation.tr("Fat"); macro: root.nutrition?.fat; unit: "g"; tone: Appearance.colors.colSecondary }
                    MacroBar {
                        Layout.fillWidth: true
                        visible: (root.nutrition?.water.goal ?? 0) > 0 || (root.nutrition?.water.ml ?? 0) > 0
                        label: Translation.tr("Water")
                        macro: root.nutrition ? { eaten: root.nutrition.water.ml, goal: root.nutrition.water.goal } : null
                        unit: "ml"
                        tone: "#4a90e2"
                    }
                }
            }

            StyledText {
                Layout.fillWidth: true
                visible: root.known
                wrapMode: Text.Wrap
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
                text: Translation.tr("%1 of %2 kcal eaten · %3 burned").arg(root.calories.eaten).arg(root.calories.goal).arg(root.calories.burned)
            }

            // The last 12 weeks against the goal.
            RowLayout {
                Layout.fillWidth: true
                visible: root.known
                spacing: 12
                FitnessHeatmap {
                    id: heatmap
                    days: root.days
                    colorFor: day => root.dayColor(day, heatmap.emptyColor)
                    describe: day => `${Qt.formatDate(new Date(day.date + "T12:00:00"), "ddd d MMM")} · `
                        + (day.eaten > 0 ? (day.goal > 0 ? `${day.eaten} / ${day.goal} kcal` : `${day.eaten} kcal`) : "—")
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    spacing: 2
                    RowLayout {
                        spacing: 4
                        MaterialSymbol {
                            text: "check_circle"
                            fill: 1
                            iconSize: Appearance.font.pixelSize.larger
                            color: Appearance.colors.colPrimary
                        }
                        StyledText {
                            text: Translation.tr("%1 days on target").arg(SparkyFitness.data?.onTargetDays ?? 0)
                            font.weight: Font.Medium
                            color: Appearance.colors.colOnPrimaryContainer
                        }
                    }
                    StyledText {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                        text: Translation.tr("%1 days logged in 12 weeks").arg(SparkyFitness.data?.loggedDays ?? 0)
                    }
                    StyledText {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colOnPrimaryContainer
                        text: heatmap.hovered
                    }
                }
            }

            FitnessPlaceholder {
                Layout.fillWidth: true
                visible: !root.known
            }
        }
    }

    // A nutrient against its goal: name, grams, a bar (past the goal: the
    // error colour).
    component MacroBar: ColumnLayout {
        id: bar
        property string label: ""
        property var macro: null
        property string unit: ""
        property color tone: Appearance.colors.colPrimary
        readonly property int eaten: bar.macro?.eaten ?? 0
        readonly property int goal: bar.macro?.goal ?? 0
        readonly property bool over: bar.goal > 0 && bar.eaten > bar.goal * 1.1
        spacing: 2
        RowLayout {
            Layout.fillWidth: true
            spacing: 4
            StyledText {
                Layout.fillWidth: true
                text: bar.label
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colOnPrimaryContainer
            }
            StyledText {
                text: bar.goal > 0 ? `${bar.eaten} / ${bar.goal} ${bar.unit}` : `${bar.eaten} ${bar.unit}`
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: bar.over ? Appearance.colors.colError : Appearance.colors.colSubtext
            }
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 6
            radius: 3
            color: ColorUtils.transparentize(Appearance.colors.colOnLayer1, 0.85)
            Rectangle {
                height: parent.height
                radius: parent.radius
                width: parent.width * (bar.goal > 0 ? Math.min(1, bar.eaten / bar.goal) : (bar.eaten > 0 ? 1 : 0))
                color: bar.over ? Appearance.colors.colError : bar.tone
            }
        }
    }
}
