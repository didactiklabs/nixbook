pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import "../../common/functions/calendar_layout.js" as Cal
import QtQuick
import QtQuick.Layouts

// The month: each day's events, as many as fit then "+N more". An event is
// dragged to another day; a day's click selects it, a double click adds an
// event there.
Item {
    id: root
    property var month: new Date()
    // `YYYY-MM-DD` -> that day's events.
    property var eventsByDay: ({})
    property var now: new Date()
    property var selectedDay: new Date()
    property string selectedKey: ""
    signal daySelected(var day)
    signal createRequested(var day)
    signal eventClicked(var event, var day)
    signal eventChanged(var event, var start, var end)
    signal scrolled(int delta)

    // The weeks the month is in (weeks start on the locale's day).
    readonly property var days: {
        const first = Cal.weekStart(root.month, Qt.locale().firstDayOfWeek)
        const next = new Date(root.month.getFullYear(), root.month.getMonth() + 1, 1)
        const count = Math.ceil(Cal.daysBetween(first, next) / 7) * 7
        return Array.from({ length: count }, (_, i) => Cal.addDays(first, i))
    }
    // An event being dragged: {event, from (its cell's index), to}.
    property var drag: null
    // The events read again meanwhile: the block dragged is gone, and with it
    // the release that would end the drag.
    onEventsByDayChanged: root.drag = null
    property point dragAt

    WheelHandler {
        // A notch is a month; a touchpad's small steps add up.
        property real turned: 0
        onWheel: event => {
            turned += event.angleDelta.y
            if (Math.abs(turned) < 120) return
            root.scrolled(turned > 0 ? -1 : 1)
            turned = 0
        }
    }

    Row {
        id: names
        width: parent.width
        height: 28
        Repeater {
            model: root.days.slice(0, 7)
            delegate: StyledText {
                required property var modelData
                width: names.width / 7
                horizontalAlignment: Text.AlignHCenter
                text: Translation.locale.toString(modelData, "ddd")
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
        }
    }

    Item {
        id: grid
        anchors { left: parent.left; right: parent.right; top: names.bottom; bottom: parent.bottom }
        readonly property int weeks: Math.max(1, root.days.length / 7)
        readonly property real cellWidth: width / 7
        readonly property real cellHeight: height / weeks
        function indexAt(x, y) {
            return Math.max(0, Math.min(6, Math.floor(x / cellWidth))) + 7 * Math.max(0, Math.min(weeks - 1, Math.floor(y / cellHeight)))
        }

        Repeater {
            model: root.days
            delegate: Rectangle {
                id: cell
                required property var modelData
                required property int index
                readonly property string dayKey: CalendarEvents.dayKey(modelData)
                readonly property bool inMonth: modelData.getMonth() === root.month.getMonth()
                readonly property bool today: dayKey === CalendarEvents.dayKey(root.now)
                readonly property bool selected: dayKey === CalendarEvents.dayKey(root.selectedDay)
                readonly property bool target: root.drag !== null && root.drag.to === index
                readonly property var events: root.eventsByDay[dayKey] ?? []
                // As many events as fit, then "+N more".
                readonly property int fits: Math.max(0, Math.floor((height - 38) / 23))
                x: (index % 7) * grid.cellWidth + 2
                y: Math.floor(index / 7) * grid.cellHeight + 2
                width: grid.cellWidth - 4
                height: grid.cellHeight - 4
                radius: Appearance.rounding.small
                color: cell.target ? Appearance.colors.colPrimaryContainer
                    : cellMouse.containsMouse ? Appearance.colors.colLayer1BaseHover : Appearance.colors.colLayer1Base
                border.width: cell.selected ? 1.5 : 1
                border.color: cell.selected ? Appearance.colors.colPrimary : ColorUtils.transparentize(Appearance.colors.colOutlineVariant, 0.6)
                opacity: cell.inMonth ? 1 : 0.5
                Behavior on color { ColorAnimation { duration: 120 } }

                MouseArea {
                    id: cellMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.daySelected(cell.modelData)
                    onDoubleClicked: root.createRequested(cell.modelData)
                }
                Rectangle {
                    x: 5
                    y: 5
                    width: 26
                    height: 26
                    radius: 13
                    color: cell.today ? Appearance.colors.colPrimary : "transparent"
                    StyledText {
                        anchors.centerIn: parent
                        text: cell.modelData.getDate()
                        font.pixelSize: Appearance.font.pixelSize.small
                        font.weight: cell.today ? Font.DemiBold : Font.Normal
                        color: cell.today ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                    }
                }
                Column {
                    x: 5
                    y: 35
                    width: parent.width - 10
                    spacing: 2
                    Repeater {
                        model: cell.events.length > cell.fits ? cell.events.slice(0, Math.max(0, cell.fits - 1)) : cell.events
                        delegate: EventBlock {
                            id: chip
                            required property var modelData
                            width: parent?.width ?? 0 // (none while it is dropped)
                            height: 21
                            event: modelData
                            hovered: chipMouse.containsMouse
                            selected: root.selectedKey === Cal.key(modelData)
                            past: modelData.end <= root.now
                            dragged: root.drag?.event === modelData
                            MouseArea {
                                id: chipMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: root.drag ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                                property point origin
                                onPressed: mouse => chipMouse.origin = chipMouse.mapToItem(grid, mouse.x, mouse.y)
                                onPositionChanged: mouse => {
                                    if (!chipMouse.pressed || chip.modelData.readOnly) return
                                    const p = chipMouse.mapToItem(grid, mouse.x, mouse.y)
                                    if (!root.drag && Math.abs(p.x - chipMouse.origin.x) < 8 && Math.abs(p.y - chipMouse.origin.y) < 8) return
                                    root.dragAt = p
                                    const to = grid.indexAt(p.x, p.y)
                                    if (root.drag?.to !== to) root.drag = { event: chip.modelData, from: cell.index, to: to }
                                }
                                onReleased: {
                                    const d = root.drag
                                    root.drag = null
                                    if (!d) {
                                        root.eventClicked(chip.modelData, cell.modelData)
                                    } else if (d.to !== d.from) {
                                        const m = Cal.moved(d.event, d.to - d.from, 0)
                                        root.eventChanged(d.event, m.start, m.end)
                                    }
                                }
                                onCanceled: root.drag = null
                            }
                        }
                    }
                    StyledText {
                        visible: cell.events.length > cell.fits && cell.fits > 0
                        leftPadding: 4
                        text: Translation.tr("+%1 more").arg(cell.events.length - Math.max(0, cell.fits - 1))
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        color: Appearance.colors.colSubtext
                    }
                }
                // Too low for events: dots.
                Row {
                    visible: cell.fits === 0 && cell.events.length > 0
                    anchors { right: parent.right; rightMargin: 8 }
                    y: 14
                    spacing: 3
                    Repeater {
                        model: cell.events.slice(0, 3)
                        delegate: Rectangle {
                            required property var modelData
                            width: 6
                            height: 6
                            radius: 3
                            color: modelData.color || Appearance.colors.colPrimary
                        }
                    }
                }
            }
        }
        EventBlock {
            visible: root.drag !== null
            event: root.drag?.event ?? null
            start: root.drag?.event.start ?? new Date()
            end: root.drag?.event.end ?? new Date()
            selected: true
            width: Math.min(180, grid.cellWidth - 12)
            height: 24
            x: root.dragAt.x + 6
            y: root.dragAt.y + 6
        }
    }
}
