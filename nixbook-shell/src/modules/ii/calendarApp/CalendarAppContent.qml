pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.tasks
import qs.modules.ii.accounts
import "../../common/functions/calendar_layout.js" as Cal
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell

// The Calendar window's content: the calendars and a small month on the
// left, the day, week, month or agenda in the middle, and on the right,
// when asked for, a day's events, an event or its editor. Events are moved
// by dragging them (with Undo) and made by dragging over the hours.
// Keys: D W M A the views, T today, arrows a day or a week, Page Up/Down
// (or J K) a period, N new, E edit, Del delete, / search, F5 sync, Escape
// back. Narrow: the left side slides over the view, the right one replaces
// it. Before an account is added: the accounts (AccountsContent).
Rectangle {
    id: root
    color: "transparent" // the window's (colWindow)
    clip: true

    readonly property var views: [
        { key: "day", name: Translation.tr("Day"), icon: "calendar_view_day", hint: "D" },
        { key: "week", name: Translation.tr("Week"), icon: "calendar_view_week", hint: "W" },
        { key: "month", name: Translation.tr("Month"), icon: "calendar_view_month", hint: "M" },
        { key: "agenda", name: Translation.tr("Agenda"), icon: "view_agenda", hint: "A" },
    ]
    // The view last used, kept.
    readonly property string view: root.views.some(v => v.key === Persistent.states.calendar.view) ? Persistent.states.calendar.view : "week"
    property var selectedDay: Cal.midnight(new Date())
    // What the right side shows: "" (closed), "day", "event" or "edit".
    property string side: ""
    property var event: null
    property bool creating: false
    property var newStart: null
    property var newEnd: null
    readonly property string selectedKey: root.event && root.side !== "day" && root.side !== "" ? Cal.key(root.event) : ""

    readonly property bool narrow: root.width < 820
    readonly property bool sidebarFits: root.width >= (root.side !== "" ? 1120 : 900)
    readonly property bool sidebarShown: root.sidebarFits ? Persistent.states.calendar.sidebar : root.drawer
    // Too narrow for it: opened over the view.
    property bool drawer: false
    onSidebarFitsChanged: root.drawer = false

    readonly property bool ready: Accounts.connected
    // Ticks so "today" and the line at now follow the clock.
    property var now: new Date()
    Timer {
        interval: 60000
        // The window stays loaded once opened: tick only while it's shown.
        running: GlobalStates.calendarAppOpen
        triggeredOnStart: true
        repeat: true
        onTriggered: root.now = new Date()
    }

    // Changes on their way to the account: the event's key -> its new
    // times, shown at once instead of jumping back until it answers.
    property var pending: ({})
    readonly property bool changing: Object.keys(root.pending).length > 0
    readonly property var events: !root.changing ? CalendarEvents.events : CalendarEvents.events.map(e => {
        const p = root.pending[Cal.key(e)]
        return p ? Object.assign({}, e, { start: p.start, end: p.end }) : e
    })
    readonly property var eventsByDay: root.changing ? CalendarEvents.index(root.events) : CalendarEvents.eventsByDay

    // The days of the day and week views (a narrow week: three days).
    readonly property var days: {
        if (root.view === "day") return [root.selectedDay]
        if (root.width < 620) return [0, 1, 2].map(i => Cal.addDays(root.selectedDay, i))
        const first = Cal.weekStart(root.selectedDay, Qt.locale().firstDayOfWeek)
        return [0, 1, 2, 3, 4, 5, 6].map(i => Cal.addDays(first, i))
    }
    readonly property string title: {
        const text = (d, f) => Translation.locale.toString(d, f)
        if (root.view === "day") return text(root.selectedDay, root.narrow ? "ddd d MMM" : "dddd d MMMM yyyy")
        if (root.width < 620) return text(root.selectedDay, "MMM")
        if (root.view !== "week") return text(root.selectedDay, "MMMM yyyy")
        const a = root.days[0], b = root.days[root.days.length - 1]
        if (a.getMonth() === b.getMonth()) return text(a, "MMMM yyyy")
        return `${text(a, "MMM")} – ${text(b, "MMM yyyy")}`
    }

    function opened(date, mode) {
        root.closeSearch()
        root.selectDay(date ?? new Date())
        root.side = date && !mode && root.view !== "day" ? "day" : ""
        if (mode === "new") root.newEvent(date)
        else if (mode === "event" && GlobalStates.calendarAppEvent) {
            root.event = GlobalStates.calendarAppEvent
            root.creating = false
            root.side = "event"
        }
        grid.reveal()
        root.forceActiveFocus()
    }
    function setView(key) {
        root.closeSearch()
        Persistent.states.calendar.view = key
        if (root.side === "day" && key !== "month") root.side = ""
        if (key === "day" || key === "week") grid.reveal()
    }
    function selectDay(day) {
        root.selectedDay = Cal.midnight(day)
        CalendarEvents.ensureMonth(root.selectedDay)
    }
    // The next or previous day, week or month.
    function move(delta) {
        const d = root.selectedDay
        if (root.view === "day") root.selectDay(Cal.addDays(d, delta))
        else if (root.view === "week") root.selectDay(Cal.addDays(d, delta * root.days.length))
        else {
            // The same day, or the month's last one.
            const last = new Date(d.getFullYear(), d.getMonth() + delta + 1, 0).getDate()
            root.selectDay(new Date(d.getFullYear(), d.getMonth() + delta, Math.min(d.getDate(), last)))
        }
    }
    HoverHandler { id: pointer }
    function openEvent(event) {
        // The event clicked grows into its details.
        if (pointer.hovered && root.side !== "event") {
            const at = pointer.point.position
            const width = root.narrow ? root.width : sidePanel.width
            grow.play(Qt.rect(at.x - 60, at.y - 14, 120, 28), Qt.rect(root.width - width, 0, width, root.height),
                event.color || Appearance.colors.colPrimary)
        }
        root.event = event
        root.creating = false
        root.side = "event"
    }
    function closeSide() {
        root.side = ""
        root.event = null
        root.creating = false
        root.forceActiveFocus()
    }

    // A new event from `start` (to `end`, else an hour): a date without a
    // time gets 9:00, or the next half hour today.
    function newEvent(start, end) {
        let from = start ? new Date(start) : new Date(root.selectedDay)
        if (!end && (!start || (from.getHours() === 0 && from.getMinutes() === 0))) {
            const now = new Date()
            if (CalendarEvents.dayKey(from) === CalendarEvents.dayKey(now))
                from = new Date(now.getFullYear(), now.getMonth(), now.getDate(), now.getHours(), now.getMinutes() < 30 ? 30 : 60)
            else
                from.setHours(9, 0, 0, 0)
        }
        root.event = null
        root.creating = false
        root.newEnd = end ?? null
        root.newStart = from
        root.creating = true
        root.side = "edit"
    }

    // An event dragged: shown there at once, sent, and undone on demand. An
    // occurrence of a series moves alone.
    function change(event, start, end, undoing) {
        const key = Cal.key(event)
        root.pending = Object.assign({}, root.pending, { [key]: { start: start, end: end } })
        const iso = d => event.allDay ? CalendarEvents.dayKey(d) : CalendarEvents.localIso(d)
        const op = { op: "update", id: event.id, start: iso(start), end: iso(end), allDay: event.allDay }
        if (event.recurring && event.occurrence) op.occurrence = event.occurrence
        CalendarEvents.apply(op, results => {
            const settle = () => {
                const rest = Object.assign({}, root.pending)
                delete rest[key]
                root.pending = rest
            }
            if (!results[0].ok) {
                settle()
                return
            }
            // Until the calendar is read again with the change.
            root._settling = root._settling.concat([settle])
            if (root.side === "event" && root.event && Cal.key(root.event) === key) root.closeSide()
            if (undoing) {
                snack.hide()
                return
            }
            const day = Translation.locale.toString(start, "ddd d MMM")
            const when = event.allDay ? day : `${day}, ${CalendarEvents.timesText(start, end)}`
            snack.show(Translation.tr("Moved to %1").arg(when), () => root.change(event, event.start, event.end, true))
        })
    }
    property var _settling: []
    Connections {
        target: CalendarEvents
        function onRefreshed() {
            const done = root._settling
            root._settling = []
            done.forEach(settle => settle())
        }
    }
    function remove(event, all) {
        const op = { op: "delete", id: event.id }
        if (event.recurring && !all && event.occurrence) op.occurrence = event.occurrence
        root.closeSide()
        CalendarEvents.apply(op)
    }

    // Searching: the field in place of the title, what is found as an agenda.
    property bool searching: false
    property var found: []
    function openSearch() {
        root.searching = true
        searchField.forceActiveFocus()
    }
    function closeSearch() {
        root.searching = false
        searchField.text = ""
        root.found = []
    }
    Timer {
        id: searchTimer
        interval: 250
        onTriggered: CalendarEvents.search(searchField.text, events => root.found = root.searching ? events : [])
    }

    Keys.onPressed: event => {
        if (!root.ready || root.side === "edit") return
        const ctrl = event.modifiers & Qt.ControlModifier
        const key = event.key
        if (ctrl && key === Qt.Key_N) root.newEvent(null)
        else if (ctrl && key === Qt.Key_F) root.openSearch()
        else if (ctrl) return
        else if (key === Qt.Key_F5) CalendarEvents.sync()
        else if (key === Qt.Key_PageUp || key === Qt.Key_K) root.move(-1)
        else if (key === Qt.Key_PageDown || key === Qt.Key_J) root.move(1)
        else if (key === Qt.Key_Left) root.selectDay(Cal.addDays(root.selectedDay, -1))
        else if (key === Qt.Key_Right) root.selectDay(Cal.addDays(root.selectedDay, 1))
        else if (key === Qt.Key_Up && root.view === "month") root.selectDay(Cal.addDays(root.selectedDay, -7))
        else if (key === Qt.Key_Down && root.view === "month") root.selectDay(Cal.addDays(root.selectedDay, 7))
        else if (key === Qt.Key_T) root.today()
        else if (key === Qt.Key_N) root.newEvent(null)
        else if (key === Qt.Key_Slash) root.openSearch()
        else if (key === Qt.Key_E && root.side === "event" && !root.event.readOnly) root.side = "edit"
        else if (key === Qt.Key_Delete && root.side === "event" && !root.event.readOnly) details.confirming = true
        else if (key === Qt.Key_Return && root.view === "month") root.side = "day"
        else if (key === Qt.Key_Escape && root.side !== "") root.closeSide()
        else if (key === Qt.Key_Escape && root.searching) root.closeSearch()
        else if (key === Qt.Key_Escape && root.drawer) root.drawer = false
        else {
            const v = root.views.find(v => v.hint === event.text.toUpperCase())
            if (!v) return
            root.setView(v.key)
        }
        event.accepted = true
    }
    function today() {
        root.selectDay(new Date())
        if (root.view === "day" || root.view === "week") grid.reveal()
    }

    AccountsContent {
        anchors.fill: parent
        visible: Accounts.statusKnown && !root.ready
    }

    Item {
        id: app
        anchors.fill: parent
        visible: root.ready

        // The middle, over the left side (which slides under it).
        ColumnLayout {
            id: main
            visible: !root.narrow || root.side === ""
            anchors {
                fill: parent
                leftMargin: root.sidebarFits && root.sidebarShown ? sidebar.width : 0
                rightMargin: root.side !== "" && !root.narrow ? sidePanel.width : 0
            }
            Behavior on anchors.leftMargin { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            Behavior on anchors.rightMargin { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            spacing: 6

            RowLayout {
                Layout.fillWidth: true
                Layout.margins: 12
                Layout.bottomMargin: 2
                spacing: 6
                CalendarButton {
                    icon: "menu"
                    tip: Translation.tr("Calendars and accounts")
                    toggled: root.drawer
                    onClicked: {
                        if (root.sidebarFits) Persistent.states.calendar.sidebar = !Persistent.states.calendar.sidebar
                        else root.drawer = !root.drawer
                    }
                }
                PanelButton {
                    visible: !root.searching
                    compact: true
                    text: Translation.tr("Today")
                    onClicked: root.today()
                }
                CalendarButton {
                    visible: !root.searching
                    icon: "chevron_left"
                    tip: Translation.tr("Before (Page Up)")
                    onClicked: root.move(-1)
                }
                CalendarButton {
                    visible: !root.searching
                    icon: "chevron_right"
                    tip: Translation.tr("After (Page Down)")
                    onClicked: root.move(1)
                }
                StyledText {
                    visible: !root.searching
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    text: root.title
                    font.pixelSize: Appearance.font.pixelSize.title
                    font.weight: Font.Medium
                    color: Appearance.colors.colOnLayer0
                    elide: Text.ElideRight
                }
                Rectangle {
                    visible: root.searching
                    Layout.fillWidth: true
                    implicitHeight: 40
                    radius: Appearance.rounding.full
                    color: Appearance.colors.colLayer1Base
                    border.width: 1
                    border.color: searchField.activeFocus ? Appearance.colors.colPrimary : Appearance.colors.colOutlineVariant
                    MaterialSymbol {
                        id: searchIcon
                        anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                        text: "search"
                        iconSize: Appearance.font.pixelSize.larger
                        color: Appearance.colors.colSubtext
                    }
                    TextInput {
                        id: searchField
                        anchors { left: searchIcon.right; right: parent.right; leftMargin: 8; rightMargin: 12; verticalCenter: parent.verticalCenter }
                        clip: true
                        color: Appearance.colors.colOnLayer1
                        selectionColor: Appearance.colors.colSecondaryContainer
                        selectedTextColor: Appearance.colors.colOnSecondaryContainer
                        font.family: Appearance.font.family.main
                        font.pixelSize: Appearance.font.pixelSize.small
                        onTextChanged: searchTimer.restart()
                        Keys.onEscapePressed: {
                            root.closeSearch()
                            root.forceActiveFocus()
                        }
                        StyledText {
                            visible: searchField.text === ""
                            text: Translation.tr("Search events")
                            color: Appearance.colors.colSubtext
                        }
                    }
                }
                CalendarButton {
                    icon: root.searching ? "close" : "search"
                    tip: root.searching ? Translation.tr("Close (Escape)") : Translation.tr("Search events (/)")
                    onClicked: root.searching ? root.closeSearch() : root.openSearch()
                }
                CalendarButton {
                    visible: !root.narrow
                    icon: CalendarEvents.syncing ? "hourglass_top" : "sync"
                    tip: Translation.tr("Sync now (F5)")
                    onClicked: CalendarEvents.sync()
                }
                // The views
                Rectangle {
                    implicitHeight: 40
                    implicitWidth: tabs.implicitWidth + 6
                    radius: Appearance.rounding.full
                    color: Appearance.colors.colLayer1Base
                    Row {
                        id: tabs
                        x: 3
                        y: 3
                        Repeater {
                            model: root.views
                            delegate: Rectangle {
                                id: tab
                                required property var modelData
                                readonly property bool current: root.view === modelData.key && !root.searching
                                readonly property bool named: main.width >= 760
                                height: 34
                                width: tab.named ? tabText.implicitWidth + 28 : 38
                                radius: Appearance.rounding.full
                                color: tab.current ? Appearance.colors.colSecondaryContainer
                                    : tabMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
                                Behavior on color { ColorAnimation { duration: 140 } }
                                StyledText {
                                    id: tabText
                                    visible: tab.named
                                    anchors.centerIn: parent
                                    text: tab.modelData.name
                                    font.pixelSize: Appearance.font.pixelSize.smallie
                                    font.weight: tab.current ? Font.Medium : Font.Normal
                                    color: tab.current ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
                                }
                                MaterialSymbol {
                                    visible: !tab.named
                                    anchors.centerIn: parent
                                    text: tab.modelData.icon
                                    iconSize: Appearance.font.pixelSize.larger
                                    color: tab.current ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
                                }
                                MouseArea {
                                    id: tabMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.setView(tab.modelData.key)
                                }
                                PopupToolTip {
                                    text: `${tab.modelData.name} (${tab.modelData.hint})`
                                    extraVisibleCondition: tabMouse.containsMouse
                                }
                            }
                        }
                    }
                }
            }

            // A failed change, or the last sync's failure.
            Rectangle {
                Layout.fillWidth: true
                Layout.leftMargin: 12
                Layout.rightMargin: 12
                visible: messageText.text !== ""
                implicitHeight: messageRow.implicitHeight + 12
                radius: Appearance.rounding.normal
                color: Appearance.colors.colErrorContainer
                RowLayout {
                    id: messageRow
                    anchors { fill: parent; margins: 6; leftMargin: 14 }
                    StyledText {
                        id: messageText
                        Layout.fillWidth: true
                        text: CalendarEvents.lastError?.message ?? CalendarEvents.error
                        wrapMode: Text.Wrap
                        color: Appearance.colors.colOnErrorContainer
                    }
                    CalendarButton {
                        icon: "close"
                        tip: Translation.tr("Dismiss")
                        onClicked: {
                            CalendarEvents.lastError = null
                            CalendarEvents.error = ""
                        }
                    }
                }
            }

            Item {
                id: viewArea
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: 12
                Layout.topMargin: 0
                clip: true
                // Another day, week or month comes from the side it is on;
                // another view rises.
                transform: SwapMotion {
                    id: viewMotion
                    item: viewArea
                    property string shown: root.view + (root.searching ? "s" : "")
                    property real at: root.view === "agenda" || root.searching ? 0
                        : root.view === "month" ? root.selectedDay.getFullYear() * 12 + root.selectedDay.getMonth()
                        : (root.days[0]?.getTime() ?? 0)
                    property string lastShown: ""
                    property real lastAt: 0
                    key: `${shown}|${at}`
                    onKeyChanged: {
                        dx = lastShown === shown ? (at > lastAt ? 36 : -36) : 0
                        dy = lastShown === shown ? 0 : 10
                        lastShown = shown
                        lastAt = at
                    }
                }

                TimeGrid {
                    id: grid
                    anchors.fill: parent
                    visible: !root.searching && (root.view === "day" || root.view === "week")
                    days: visible ? root.days : []
                    events: visible ? root.events : []
                    now: root.now
                    selectedDay: root.selectedDay
                    selectedKey: root.selectedKey
                    onEventClicked: event => root.openEvent(event)
                    onEventChanged: (event, start, end) => root.change(event, start, end, false)
                    onCreateRequested: (start, end) => root.newEvent(start, end)
                    onDaySelected: day => {
                        root.selectDay(day)
                        if (root.side === "event") root.closeSide()
                        root.forceActiveFocus()
                    }
                    onDayOpened: day => {
                        root.selectDay(day)
                        root.setView("day")
                    }
                }
                MonthView {
                    anchors.fill: parent
                    visible: !root.searching && root.view === "month"
                    month: new Date(root.selectedDay.getFullYear(), root.selectedDay.getMonth(), 1)
                    eventsByDay: visible ? root.eventsByDay : ({})
                    now: root.now
                    selectedDay: root.selectedDay
                    selectedKey: root.selectedKey
                    onScrolled: delta => root.move(delta)
                    onDaySelected: day => {
                        root.selectDay(day)
                        root.event = null
                        root.creating = false
                        root.side = "day"
                        root.forceActiveFocus()
                    }
                    onCreateRequested: day => {
                        root.selectDay(day)
                        root.newEvent(day)
                    }
                    onEventClicked: (event, day) => root.openEvent(event)
                    onEventChanged: (event, start, end) => root.change(event, start, end, false)
                }
                AgendaView {
                    anchors.fill: parent
                    visible: root.searching || root.view === "agenda"
                    from: root.selectedDay
                    now: root.now
                    searching: root.searching
                    found: root.found
                    selectedKey: root.selectedKey
                    onEventClicked: event => root.openEvent(event)
                    onCreateRequested: root.newEvent(null)
                }
            }
        }

        // The left side
        Rectangle {
            anchors.fill: parent
            visible: root.drawer
            color: "#50000000"
            MouseArea {
                anchors.fill: parent
                onClicked: root.drawer = false
            }
        }
        Rectangle {
            id: sidebar
            width: 244
            height: parent.height
            x: root.sidebarShown ? 0 : -width
            visible: x > -width
            Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            color: Appearance.colors.colLayer1Base
            CalendarSidebar {
                anchors.fill: parent
                day: root.selectedDay
                now: root.now
                onDayPicked: day => {
                    root.drawer = false
                    root.closeSearch()
                    root.selectDay(day)
                }
                onCreateRequested: {
                    root.drawer = false
                    root.newEvent(null)
                }
            }
        }

        // The right side: a day, an event, its editor
        Rectangle {
            id: sidePanel
            width: root.narrow ? parent.width : 372
            height: parent.height
            x: parent.width - (root.side !== "" ? width : 0)
            visible: x < parent.width
            Behavior on x {
                enabled: !root.narrow
                NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
            }
            color: Appearance.colors.colLayer1Base

            ColumnLayout {
                anchors { fill: parent; margins: 14 }
                visible: root.side === "day"
                spacing: 8
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    CalendarButton {
                        visible: root.narrow
                        icon: "arrow_back"
                        tip: Translation.tr("Back")
                        onClicked: root.closeSide()
                    }
                    StyledText {
                        Layout.fillWidth: true
                        Layout.leftMargin: 6
                        text: Translation.locale.toString(root.selectedDay, "dddd d MMMM")
                        font.pixelSize: Appearance.font.pixelSize.larger
                        font.weight: Font.Medium
                        color: Appearance.colors.colOnLayer1
                        elide: Text.ElideRight
                    }
                    CalendarButton {
                        icon: "add"
                        tip: Translation.tr("New event this day")
                        onClicked: root.newEvent(root.selectedDay)
                    }
                    CalendarButton {
                        visible: !root.narrow
                        icon: "close"
                        tip: Translation.tr("Close (Escape)")
                        onClicked: root.closeSide()
                    }
                }
                StyledListView {
                    id: dayList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 6
                    model: root.eventsByDay[CalendarEvents.dayKey(root.selectedDay)] ?? []
                    delegate: EventCard {
                        required property var modelData
                        width: dayList.width
                        event: modelData
                        day: root.selectedDay
                        past: modelData.end <= root.now
                        onClicked: root.openEvent(modelData)
                    }
                }
                ColumnLayout {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.bottomMargin: parent.height / 3
                    visible: dayList.count === 0
                    spacing: 8
                    MaterialSymbol {
                        Layout.alignment: Qt.AlignHCenter
                        text: "event_available"
                        iconSize: 48
                        color: Appearance.colors.colSubtext
                    }
                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: CalendarEvents.loading ? Translation.tr("Loading…") : Translation.tr("Nothing this day")
                        color: Appearance.colors.colSubtext
                    }
                }
            }
            EventDetails {
                id: details
                anchors.fill: parent
                visible: root.side === "event"
                event: root.event
                now: root.now
                narrow: root.narrow
                onClosed: root.closeSide()
                onEditRequested: root.side = "edit"
                onRemoved: (event, all) => root.remove(event, all)
            }
            EventEditor {
                anchors.fill: parent
                visible: root.side === "edit"
                event: root.side === "edit" ? root.event : null
                creating: root.creating
                newStart: root.newStart
                newEnd: root.newEnd
                narrow: root.narrow
                onClosed: root.closeSide()
            }
        }

        GrowInto { id: grow }

        // What a drag did, with Undo.
        Rectangle {
            id: snack
            property string text: ""
            property var undo: null
            property bool shown: false
            function show(text, undo) {
                snack.text = text
                snack.undo = undo
                snack.shown = true
                snackTimer.restart()
            }
            function hide() { snack.shown = false }
            Timer {
                id: snackTimer
                interval: 6000
                onTriggered: snack.hide()
            }
            anchors.horizontalCenter: main.horizontalCenter
            y: parent.height - (snack.shown ? height + 22 : 0)
            opacity: snack.shown ? 1 : 0
            visible: opacity > 0
            Behavior on y { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 160 } }
            width: snackRow.implicitWidth + 28
            height: 46
            radius: Appearance.rounding.full
            color: Appearance.m3colors.m3inverseSurface
            RowLayout {
                id: snackRow
                anchors.centerIn: parent
                spacing: 14
                StyledText {
                    text: snack.text
                    color: Appearance.m3colors.m3inverseOnSurface
                }
                StyledText {
                    text: Translation.tr("Undo")
                    font.weight: Font.DemiBold
                    color: Appearance.m3colors.m3inversePrimary
                    MouseArea {
                        anchors { fill: parent; margins: -10 }
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            snack.hide()
                            snack.undo?.()
                        }
                    }
                }
            }
        }
    }
}
