pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.tasks
import "../../common/functions/calendar_layout.js" as Cal
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The Calendar window's left side: New, a small month to go to a day, and
// every calendar with its colour, turned on or off with a click.
Item {
    id: root
    property var day: new Date()
    property var now: new Date()
    signal dayPicked(var day)
    signal createRequested()

    property var month: new Date(root.day.getFullYear(), root.day.getMonth(), 1)
    onDayChanged: root.month = new Date(root.day.getFullYear(), root.day.getMonth(), 1)
    readonly property var days: {
        const first = Cal.weekStart(root.month, Qt.locale().firstDayOfWeek)
        return Array.from({ length: 42 }, (_, i) => Cal.addDays(first, i))
    }
    function turn(delta) {
        root.month = new Date(root.month.getFullYear(), root.month.getMonth() + delta, 1)
        CalendarEvents.ensureMonth(root.month)
    }

    ColumnLayout {
        anchors { fill: parent; margins: 12 }
        spacing: 10

        PanelButton {
            Layout.fillWidth: true
            filled: true
            icon: "add"
            text: Translation.tr("New event")
            onClicked: root.createRequested()
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 4
            spacing: 0
            StyledText {
                Layout.fillWidth: true
                Layout.leftMargin: 6
                text: Translation.locale.toString(root.month, "MMMM yyyy")
                font.weight: Font.Medium
                elide: Text.ElideRight
                color: Appearance.colors.colOnLayer1
            }
            CalendarButton {
                implicitWidth: 28
                implicitHeight: 28
                icon: "chevron_left"
                onClicked: root.turn(-1)
            }
            CalendarButton {
                implicitWidth: 28
                implicitHeight: 28
                icon: "chevron_right"
                onClicked: root.turn(1)
            }
        }
        Grid {
            id: mini
            Layout.fillWidth: true
            columns: 7
            readonly property real cell: width / 7
            Repeater {
                model: root.days.slice(0, 7)
                delegate: StyledText {
                    required property var modelData
                    width: mini.cell
                    horizontalAlignment: Text.AlignHCenter
                    text: Translation.locale.dayName(modelData.getDay(), Locale.NarrowFormat)
                    font.pixelSize: Appearance.font.pixelSize.smallest
                    color: Appearance.colors.colSubtext
                }
            }
            Repeater {
                model: root.days
                delegate: MouseArea {
                    id: small
                    required property var modelData
                    readonly property string dayKey: CalendarEvents.dayKey(modelData)
                    readonly property bool today: dayKey === CalendarEvents.dayKey(root.now)
                    readonly property bool selected: dayKey === CalendarEvents.dayKey(root.day)
                    width: mini.cell
                    height: 30
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.dayPicked(small.modelData)
                    Rectangle {
                        anchors.centerIn: parent
                        width: 27
                        height: 27
                        radius: Appearance.rounding.full
                        color: small.today ? Appearance.colors.colPrimary : small.selected ? Appearance.colors.colSecondaryContainer
                            : small.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
                        StyledText {
                            anchors.centerIn: parent
                            text: small.modelData.getDate()
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            opacity: small.modelData.getMonth() === root.month.getMonth() ? 1 : 0.45
                            color: small.today ? Appearance.colors.colOnPrimary : small.selected ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
                        }
                    }
                    Rectangle {
                        visible: !small.today && (CalendarEvents.eventsByDay[small.dayKey] ?? []).length > 0
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 3 }
                        width: 4
                        height: 4
                        radius: 2
                        color: Appearance.colors.colPrimary
                    }
                }
            }
        }

        StyledListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: 4
            clip: true
            spacing: 0
            popin: false
            animateAppearance: false
            // Each account's name, then its calendars.
            model: {
                const rows = []
                for (const c of CalendarEvents.calendars) {
                    if (rows.length === 0 || rows[rows.length - 1].account !== c.account)
                        rows.push({ header: Accounts.nameOf(c.account) || c.account, account: c.account })
                    rows.push(c)
                }
                return rows
            }
            delegate: Rectangle {
                id: row
                required property var modelData
                readonly property bool header: modelData.header !== undefined
                readonly property bool on: !modelData.hidden
                width: list.width
                implicitHeight: row.header ? 34 : 32
                radius: Appearance.rounding.small
                color: !row.header && rowMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
                StyledText {
                    visible: row.header
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 6; bottomMargin: 5 }
                    text: row.modelData.header ?? ""
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colSubtext
                    elide: Text.ElideRight
                }
                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    visible: !row.header
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: CalendarEvents.setShown(row.modelData.id, row.modelData.hidden)
                }
                RowLayout {
                    visible: !row.header
                    anchors { fill: parent; leftMargin: 6; rightMargin: 6 }
                    spacing: 10
                    Rectangle {
                        readonly property color tone: row.modelData.color || Appearance.colors.colPrimary
                        implicitWidth: 18
                        implicitHeight: 18
                        radius: 6
                        color: row.on ? tone : "transparent"
                        border.width: 2
                        border.color: tone
                        MaterialSymbol {
                            anchors.centerIn: parent
                            visible: row.on
                            text: "check"
                            iconSize: 14
                            // Black or white, whichever reads on the colour.
                            color: parent.tone.r * 0.299 + parent.tone.g * 0.587 + parent.tone.b * 0.114 > 0.6 ? "#202020" : "white"
                        }
                    }
                    StyledText {
                        Layout.fillWidth: true
                        text: row.modelData.name ?? ""
                        elide: Text.ElideRight
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: row.on ? Appearance.colors.colOnLayer1 : Appearance.colors.colSubtext
                    }
                    MaterialSymbol {
                        visible: row.modelData.readOnly ?? false
                        text: "lock"
                        iconSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colSubtext
                    }
                }
            }
        }
        PanelButton {
            Layout.fillWidth: true
            compact: true
            icon: "manage_accounts"
            text: Translation.tr("Accounts")
            onClicked: Accounts.openWindow()
        }
    }
}
