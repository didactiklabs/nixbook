pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.tasks
import "../../common/functions/calendar_layout.js" as Cal
import QtQuick
import QtQuick.Layouts

// The agenda: the days with something on, one after the other, from the day
// chosen; or, while searching, every event found (a year back and ahead).
Item {
    id: root
    property var from: new Date()
    property var now: new Date()
    property string selectedKey: ""
    property bool searching: false
    // The events found (CalendarEvents.search), by start.
    property var found: []
    signal eventClicked(var event)
    signal createRequested()

    // One row an event; the first of a day carries its date.
    readonly property var rows: {
        const out = []
        const add = (day, events) => events.forEach((e, i) => out.push({ day: day, first: i === 0, event: e }))
        if (root.searching) {
            let last = ""
            for (const e of root.found) {
                const key = CalendarEvents.dayKey(e.start)
                out.push({ day: Cal.midnight(e.start), first: key !== last, event: e })
                last = key
            }
            return out
        }
        const byDay = CalendarEvents.eventsByDay
        const start = Cal.midnight(root.from)
        for (let i = 0; i < 70; i++) {
            const day = Cal.addDays(start, i)
            if (day >= CalendarEvents.rangeEnd) break
            add(day, byDay[CalendarEvents.dayKey(day)] ?? [])
        }
        return out
    }

    StyledListView {
        id: list
        anchors.fill: parent
        clip: true
        spacing: 0
        // Rows are rebuilt on each change: no entrance animation for them.
        popin: false
        animateAppearance: false
        model: root.rows
        delegate: Item {
            id: row
            required property var modelData
            required property int index
            readonly property var event: modelData.event
            readonly property bool today: CalendarEvents.dayKey(modelData.day) === CalendarEvents.dayKey(root.now)
            readonly property bool newMonth: modelData.first && (index === 0 || root.rows[index - 1].day.getMonth() !== modelData.day.getMonth())
            readonly property bool past: row.event.end <= root.now
            width: list.width
            implicitHeight: (row.newMonth ? monthLabel.implicitHeight + 6 : modelData.first ? 12 : 0) + card.implicitHeight + 6

            StyledText {
                id: monthLabel
                visible: row.newMonth
                x: 6
                topPadding: 10
                text: Translation.locale.toString(row.modelData.day, "MMMM yyyy")
                font.pixelSize: Appearance.font.pixelSize.normal
                font.weight: Font.DemiBold
                color: Appearance.colors.colPrimary
            }
            Column {
                visible: row.modelData.first
                x: 0
                width: 58
                anchors.top: card.top
                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Translation.locale.toString(row.modelData.day, "ddd")
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: row.today ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 32
                    height: 32
                    radius: Appearance.rounding.full
                    color: row.today ? Appearance.colors.colPrimary : "transparent"
                    StyledText {
                        anchors.centerIn: parent
                        text: row.modelData.day.getDate()
                        font.pixelSize: Appearance.font.pixelSize.larger
                        color: row.today ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0
                    }
                }
            }
            EventCard {
                id: card
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 66; rightMargin: 8; bottomMargin: 6 }
                event: row.event
                day: root.searching ? null : row.modelData.day
                past: row.past
                selected: root.selectedKey === Cal.key(row.event)
                onClicked: root.eventClicked(row.event)
            }
        }
    }

    ColumnLayout {
        anchors.centerIn: parent
        visible: list.count === 0
        spacing: 8
        MaterialSymbol {
            Layout.alignment: Qt.AlignHCenter
            text: root.searching ? "search_off" : "event_available"
            iconSize: 48
            color: Appearance.colors.colSubtext
        }
        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: root.searching ? Translation.tr("No event found") : Translation.tr("Nothing planned")
            color: Appearance.colors.colSubtext
        }
        PanelButton {
            Layout.alignment: Qt.AlignHCenter
            visible: !root.searching
            icon: "add"
            text: Translation.tr("New event")
            onClicked: root.createRequested()
        }
    }
}
