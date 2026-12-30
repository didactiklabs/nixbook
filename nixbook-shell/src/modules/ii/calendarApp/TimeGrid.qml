pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import "../../common/functions/calendar_layout.js" as Cal
import QtQuick
import QtQuick.Controls

// The day and week views: a column a day with its hours, the events where
// they are in time, a line at now, all-day events above. Dragging the empty
// grid makes an event of that length, dragging an event moves it (to
// another day too), dragging its lower edge changes its end.
Item {
    id: root
    property var days: []
    property var events: []
    property var now: new Date()
    property var selectedDay: new Date()
    property string selectedKey: ""

    signal eventClicked(var event)
    signal eventChanged(var event, var start, var end)
    signal createRequested(var start, var end)
    signal daySelected(var day)
    signal dayOpened(var day)

    readonly property real gutter: 56
    readonly property real hourHeight: 56
    readonly property real columnWidth: Math.max(1, (root.width - root.gutter) / Math.max(1, root.days.length))
    readonly property int step: 15
    // A timed event is drawn at least this long (its line of text).
    readonly property int least: 24
    readonly property var slots: Cal.timed(root.events, root.days, root.least)
    readonly property var bars: root.days.length > 0 ? Cal.topRow(root.events, root.days) : []
    readonly property int lanes: root.bars.reduce((most, bar) => Math.max(most, bar.lane + 1), 0)
    // Three lanes, then "+N" opens them all.
    property bool allLanes: false
    readonly property int shownLanes: root.allLanes ? root.lanes : Math.min(root.lanes, 3)
    function sameDay(a, b) { return CalendarEvents.dayKey(a) === CalendarEvents.dayKey(b) }

    // What is being dragged: {event (null: a new one), start, end}, or null.
    property var drag: null
    function dragTo(event, start, end) {
        if (!root.drag || +root.drag.start !== +start || +root.drag.end !== +end)
            root.drag = { event: event, start: start, end: end }
    }
    // The events read again while one is dragged: its block is gone, and with
    // it the release that would end the drag.
    onEventsChanged: if (root.drag?.event) root.drag = null

    // Brings the working hours in view: an hour before now today, else 7:00.
    function reveal() {
        const today = root.days.some(d => root.sameDay(d, root.now))
        const hour = today ? Math.max(0, root.now.getHours() - 2) : 7
        flick.contentY = Math.max(0, Math.min(hour * root.hourHeight, flick.contentHeight - flick.height))
    }
    property bool _revealed: false
    onHeightChanged: if (!root._revealed && flick.height > 50) {
        root._revealed = true
        root.reveal()
    }

    // The days
    Row {
        id: header
        x: root.gutter
        height: 62
        Repeater {
            model: root.days
            delegate: MouseArea {
                id: dayHead
                required property var modelData
                readonly property bool today: root.sameDay(modelData, root.now)
                readonly property bool selected: root.sameDay(modelData, root.selectedDay)
                width: root.columnWidth
                height: header.height
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.dayOpened(dayHead.modelData)
                Column {
                    anchors.centerIn: parent
                    spacing: 2
                    StyledText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Translation.locale.toString(dayHead.modelData, "ddd")
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: dayHead.today ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                    }
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 34
                        height: 34
                        radius: Appearance.rounding.full
                        color: dayHead.today ? Appearance.colors.colPrimary
                            : dayHead.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
                        border.width: dayHead.selected && !dayHead.today && root.days.length > 1 ? 1 : 0
                        border.color: Appearance.colors.colPrimary
                        StyledText {
                            anchors.centerIn: parent
                            text: dayHead.modelData.getDate()
                            font.pixelSize: Appearance.font.pixelSize.larger
                            font.weight: dayHead.today ? Font.DemiBold : Font.Normal
                            color: dayHead.today ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0
                        }
                    }
                }
            }
        }
    }

    // All-day events, a bar over their days
    Item {
        id: top
        anchors { left: parent.left; right: parent.right; top: header.bottom }
        height: root.lanes === 0 ? 0 : root.shownLanes * 24 + 6
        clip: true
        Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        CalendarButton {
            visible: root.lanes > 3
            x: root.gutter - width - 4
            width: 28
            height: 24
            icon: root.allLanes ? "expand_less" : "expand_more"
            tip: root.allLanes ? Translation.tr("Fewer") : Translation.tr("+%1 more").arg(root.bars.filter(b => b.lane >= 3).length)
            onClicked: root.allLanes = !root.allLanes
        }
        Repeater {
            model: root.bars.filter(b => b.lane < root.shownLanes)
            delegate: EventBlock {
                id: bar
                required property var modelData
                event: modelData.event
                hovered: barMouse.containsMouse
                selected: root.selectedKey === Cal.key(modelData.event)
                past: modelData.event.end <= root.now
                x: root.gutter + modelData.first * root.columnWidth + (modelData.before ? 0 : 2)
                y: modelData.lane * 24 + 2
                width: (modelData.last - modelData.first + 1) * root.columnWidth - (modelData.before ? 0 : 2) - (modelData.after ? 0 : 3)
                height: 21
                MouseArea {
                    id: barMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.eventClicked(bar.modelData.event)
                }
            }
        }
    }
    Rectangle {
        id: rule
        anchors { left: parent.left; right: parent.right; top: top.bottom }
        height: 1
        color: Appearance.colors.colOutlineVariant
    }

    // The hours
    Flickable {
        id: flick
        anchors { left: parent.left; right: parent.right; top: rule.bottom; bottom: parent.bottom }
        contentHeight: root.hourHeight * 24 + 8
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        interactive: root.drag === null
        ScrollBar.vertical: StyledScrollBar {}

        Item {
            id: grid
            width: flick.width
            height: root.hourHeight * 24

            Repeater {
                model: 24
                delegate: Item {
                    id: hourRow
                    required property int index
                    y: index * root.hourHeight
                    width: grid.width
                    StyledText {
                        visible: hourRow.index > 0
                        anchors { right: parent.left; rightMargin: 10 - root.gutter }
                        y: -height / 2
                        text: Translation.locale.toString(new Date(2000, 0, 1, hourRow.index), Config.options?.time.format ?? "hh:mm")
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        color: Appearance.colors.colSubtext
                    }
                    Rectangle {
                        visible: hourRow.index > 0
                        x: root.gutter - 4
                        width: parent.width - x
                        height: 1
                        color: Appearance.colors.colOutlineVariant
                        opacity: 0.45
                    }
                }
            }
            Repeater {
                model: root.days
                delegate: Rectangle {
                    id: column
                    required property var modelData
                    required property int index
                    readonly property bool weekend: modelData.getDay() === 0 || modelData.getDay() === 6
                    x: root.gutter + index * root.columnWidth
                    width: root.columnWidth
                    height: grid.height
                    color: column.weekend && root.days.length > 1 ? ColorUtils.transparentize(Appearance.colors.colLayer1Base, 0.45) : "transparent"
                    Rectangle {
                        visible: root.days.length > 1
                        width: 1
                        height: parent.height
                        color: Appearance.colors.colOutlineVariant
                        opacity: 0.45
                    }
                }
            }

            // Drag on the empty grid: a new event.
            MouseArea {
                id: canvas
                x: root.gutter
                width: parent.width - root.gutter
                height: parent.height
                preventStealing: true
                property int from: -1
                property int dayIndex: 0
                function minutesAt(y) { return Math.max(0, Math.min(1440, y / root.hourHeight * 60)) }
                function snap(m) { return Math.floor(m / root.step) * root.step }
                onPressed: mouse => {
                    canvas.dayIndex = Math.max(0, Math.min(root.days.length - 1, Math.floor(mouse.x / root.columnWidth)))
                    canvas.from = Math.min(1425, canvas.snap(canvas.minutesAt(mouse.y)))
                }
                onPositionChanged: mouse => {
                    if (canvas.from < 0) return
                    const at = canvas.minutesAt(mouse.y)
                    if (!root.drag && Math.abs(at - canvas.from) < root.step) return
                    const day = root.days[canvas.dayIndex]
                    const a = Math.min(canvas.from, canvas.snap(at))
                    const b = Math.max(canvas.from + root.step, Math.ceil(at / root.step) * root.step)
                    root.dragTo(null, Cal.at(day, a), Cal.at(day, Math.min(1440, b)))
                }
                onReleased: {
                    // After a double click: the event is made already.
                    if (canvas.from < 0) return
                    const d = root.drag
                    root.drag = null
                    canvas.from = -1
                    if (d) root.createRequested(d.start, d.end)
                    else root.daySelected(root.days[canvas.dayIndex])
                }
                onCanceled: {
                    root.drag = null
                    canvas.from = -1
                }
                onDoubleClicked: mouse => {
                    const day = root.days[Math.max(0, Math.min(root.days.length - 1, Math.floor(mouse.x / root.columnWidth)))]
                    const m = Math.min(1380, Math.floor(canvas.minutesAt(mouse.y) / 30) * 30)
                    canvas.from = -1
                    root.createRequested(Cal.at(day, m), Cal.at(day, m + 60))
                }
            }

            Repeater {
                model: root.days.length
                delegate: Item {
                    id: dayEvents
                    required property int index
                    x: root.gutter + index * root.columnWidth
                    Repeater {
                        model: root.slots[dayEvents.index] ?? []
                        delegate: EventBlock {
                            id: block
                            required property var modelData
                            readonly property real room: root.columnWidth - 8
                            readonly property bool movable: !modelData.event.readOnly
                            event: modelData.event
                            hovered: blockMouse.containsMouse
                            selected: root.selectedKey === Cal.key(modelData.event)
                            past: modelData.event.end <= root.now
                            dragged: root.drag?.event === modelData.event
                            x: 2 + modelData.column * room / modelData.columns
                            y: modelData.from / 60 * root.hourHeight + 1
                            width: room / modelData.columns - 2
                            height: Math.max(root.least, modelData.to - modelData.from) / 60 * root.hourHeight - 2

                            MouseArea {
                                id: blockMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                preventStealing: true
                                property point origin
                                property bool resizing: false
                                readonly property bool onEdge: block.movable && block.modelData.ends && block.height >= 26 && mouseY > height - 7
                                cursorShape: resizing || onEdge ? Qt.SizeVerCursor : root.drag ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                                onPressed: mouse => {
                                    blockMouse.origin = blockMouse.mapToItem(grid, mouse.x, mouse.y)
                                    blockMouse.resizing = blockMouse.onEdge
                                }
                                onPositionChanged: mouse => {
                                    if (!blockMouse.pressed || !block.movable) return
                                    const p = blockMouse.mapToItem(grid, mouse.x, mouse.y)
                                    const dy = p.y - blockMouse.origin.y, dx = p.x - blockMouse.origin.x
                                    if (!root.drag && Math.abs(dy) < 6 && Math.abs(dx) < 6) return
                                    const minutes = Math.round(dy / root.hourHeight * 60 / root.step) * root.step
                                    const e = block.modelData.event
                                    if (blockMouse.resizing) {
                                        const r = Cal.resized(e, minutes)
                                        root.dragTo(e, r.start, r.end)
                                        return
                                    }
                                    const day = Math.max(0, Math.min(root.days.length - 1, Math.floor((p.x - root.gutter) / root.columnWidth)))
                                    const m = Cal.moved(e, day - dayEvents.index, minutes)
                                    root.dragTo(e, m.start, m.end)
                                }
                                onReleased: {
                                    const d = root.drag
                                    root.drag = null
                                    blockMouse.resizing = false
                                    if (!d) root.eventClicked(block.modelData.event)
                                    else if (+d.start !== +d.event.start || +d.end !== +d.event.end) root.eventChanged(d.event, d.start, d.end)
                                }
                                onCanceled: {
                                    root.drag = null
                                    blockMouse.resizing = false
                                }
                            }
                        }
                    }
                }
            }

            // Where the drag would land, on each day it touches.
            Repeater {
                model: root.days
                delegate: EventBlock {
                    id: landing
                    required property var modelData
                    required property int index
                    readonly property var part: root.drag ? Cal.span(root.drag.start, root.drag.end, landing.modelData) : null
                    visible: landing.part !== null
                    event: root.drag?.event ?? { summary: Translation.tr("New event"), color: "", allDay: false }
                    start: root.drag?.start ?? new Date()
                    end: root.drag?.end ?? new Date()
                    selected: true
                    x: root.gutter + landing.index * root.columnWidth + 2
                    y: (landing.part?.from ?? 0) / 60 * root.hourHeight + 1
                    width: root.columnWidth - 8
                    height: Math.max(root.least, (landing.part?.to ?? 0) - (landing.part?.from ?? 0)) / 60 * root.hourHeight - 2
                }
            }

            // Now
            Item {
                readonly property int index: root.days.findIndex(d => root.sameDay(d, root.now))
                visible: index >= 0
                x: root.gutter + index * root.columnWidth
                y: Cal.minutesOf(root.now) / 60 * root.hourHeight
                width: root.columnWidth
                Rectangle {
                    width: parent.width
                    height: 2
                    y: -1
                    color: Appearance.colors.colError
                }
                Rectangle {
                    x: -4
                    y: -5
                    width: 10
                    height: 10
                    radius: 5
                    color: Appearance.colors.colError
                }
            }
        }
    }
}
