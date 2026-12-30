import QtQuick
import QtQuick.Controls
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
// training burned), protein, carbs, fat and water against theirs, and water
// to add (+250 ml, +500 ml or an amount typed in; SparkyFitness's own
// log_water, added to the day's total). On the desktop's grid: 2 columns
// wide (its corner drags it to 3 or 4, a column at a time), 2 rows tall,
// or what its content needs when more.
AbstractBackgroundWidget {
    id: root
    configEntryName: "nutrition"
    hoverEnabled: true

    readonly property int columns: root.screenValue("columns", 2)
    property int columnsDragged: 0
    readonly property int shownColumns: root.columnsDragged || root.columns
    implicitWidth: DesktopWidgets.spanWidth(root.shownColumns)
    implicitHeight: DesktopWidgets.cardHeight(content.implicitHeight + 32, root.known ? 2 : 1)

    readonly property var nutrition: SparkyFitness.data?.nutrition ?? null
    readonly property bool known: SparkyFitness.ready && root.nutrition !== null
    readonly property var calories: root.nutrition?.calories ?? ({ eaten: 0, goal: 0, burned: 0, remaining: 0 })
    readonly property bool over: root.calories.goal > 0 && root.calories.remaining < 0
    property string message: ""

    function addWater(ml) {
        const amount = Math.round(Number(ml));
        if (!(amount > 0 && amount <= 5000)) {
            root.say(Translation.tr("Water: 1 to 5000 ml"));
            return;
        }
        SparkyFitness.addWater(amount, (ok, error) => {
            if (ok) waterField.text = "";
            root.say(ok ? Translation.tr("Added %1 ml of water").arg(amount) : error);
        });
    }
    Timer {
        id: messageTimer
        interval: 5000
        onTriggered: root.message = ""
    }
    function say(text) {
        root.message = text;
        messageTimer.restart();
    }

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

            // The last block at the bottom when the card is taller than its content.
            Item {
                Layout.fillHeight: true
            }

            // Water drunk: added to today's total.
            RowLayout {
                Layout.fillWidth: true
                visible: root.known
                spacing: 6
                MaterialSymbol {
                    text: "water_drop"
                    fill: 1
                    iconSize: Appearance.font.pixelSize.larger
                    color: "#4a90e2"
                }
                Repeater {
                    model: [250, 500]
                    delegate: RippleButton {
                        id: quick
                        required property int modelData
                        implicitHeight: 30
                        implicitWidth: quickText.implicitWidth + 20
                        buttonRadius: Appearance.rounding.full
                        enabled: !SparkyFitness.addingWater
                        colBackground: Appearance.colors.colLayer2
                        colBackgroundHover: Appearance.colors.colLayer2Hover
                        colRipple: Appearance.colors.colLayer2Active
                        releaseAction: () => root.addWater(quick.modelData)
                        contentItem: StyledText {
                            id: quickText
                            anchors.centerIn: parent
                            // "ml" only where there is room (3 columns and more).
                            text: root.shownColumns > 2 ? `+${quick.modelData} ml` : `+${quick.modelData}`
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colOnLayer2
                        }
                    }
                }
                // Another amount, in ml (Enter or ✓ adds it).
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 30
                    radius: Appearance.rounding.full
                    color: Appearance.colors.colLayer2
                    TextField {
                        id: waterField
                        anchors { fill: parent; leftMargin: 10; rightMargin: 4 }
                        placeholderText: Translation.tr("ml")
                        placeholderTextColor: Appearance.colors.colSubtext
                        inputMethodHints: Qt.ImhDigitsOnly
                        validator: IntValidator { bottom: 1; top: 5000 }
                        color: Appearance.colors.colOnLayer0
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        verticalAlignment: TextInput.AlignVCenter
                        background: null
                        enabled: !SparkyFitness.addingWater
                        onAccepted: if (text.length > 0) root.addWater(text)
                    }
                }
                RippleButton {
                    id: waterAdd
                    implicitWidth: 30
                    implicitHeight: 30
                    buttonRadius: Appearance.rounding.full
                    readonly property bool ready: waterField.text.length > 0 && !SparkyFitness.addingWater
                    enabled: ready
                    colBackground: ready ? Appearance.colors.colPrimary : Appearance.colors.colLayer2
                    colBackgroundHover: ready ? Appearance.colors.colPrimaryHover : Appearance.colors.colLayer2Hover
                    colRipple: Appearance.colors.colPrimaryActive
                    releaseAction: () => root.addWater(waterField.text)
                    contentItem: MaterialSymbol {
                        anchors.centerIn: parent
                        text: SparkyFitness.addingWater ? "hourglass_empty" : "add"
                        iconSize: Appearance.font.pixelSize.normal
                        color: waterAdd.ready ? Appearance.colors.colOnPrimary : Appearance.colors.colSubtext
                    }
                    StyledToolTip {
                        text: Translation.tr("Add water")
                    }
                }
            }

            StyledText {
                Layout.fillWidth: true
                visible: root.message.length > 0
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
                text: root.message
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

    ColumnResizer {
        widget: root
    }
}
