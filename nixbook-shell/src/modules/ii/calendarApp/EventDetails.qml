pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.tasks
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// An event, read: when, where, its notes, calendar and reminders, with Join,
// Edit and Delete. Editing it (EventEditor) is a step further, so a look at
// an event can't change it.
Item {
    id: root
    property var event: null
    property var now: new Date()
    property bool narrow: false
    signal closed()
    signal editRequested()
    signal removed(var event, bool all)
    property bool confirming: false
    onEventChanged: root.confirming = false

    readonly property string whenDay: {
        const e = root.event
        if (!e) return ""
        const day = d => Translation.locale.toString(d, "dddd d MMMM")
        const last = e.allDay ? new Date(e.end - 1) : e.end
        return CalendarEvents.dayKey(e.start) === CalendarEvents.dayKey(last) ? day(e.start) : `${day(e.start)} – ${day(last)}`
    }
    readonly property string whenTime: {
        const e = root.event
        if (!e) return ""
        return e.allDay ? Translation.tr("All day") : CalendarEvents.timesText(e.start, e.end)
    }
    // "in 12 min", "Now · until 10:30": only for what is on or comes today.
    readonly property string soon: {
        const e = root.event
        if (!e || e.allDay || e.end <= root.now || e.start - root.now > 3600000) return ""
        return CalendarEvents.whenText(e, root.now)
    }
    function reminderText(m) {
        if (m === 0) return Translation.tr("At the start")
        if (m < 60) return Translation.tr("%1 min").arg(m)
        if (m < 1440) return Translation.tr("%1 h").arg(Math.round(m / 6) / 10)
        const days = Math.round(m / 144) / 10
        return (days === 1 ? Translation.tr("%1 day") : Translation.tr("%1 days")).arg(days)
    }

    component Line: RowLayout {
        id: line
        property string icon
        property string text
        property string sub: ""
        property color tone: Appearance.colors.colSubtext
        property bool link: false
        signal activated()
        Layout.fillWidth: true
        visible: line.text !== ""
        spacing: 14
        MaterialSymbol {
            Layout.alignment: Qt.AlignTop
            text: line.icon
            iconSize: Appearance.font.pixelSize.larger
            color: line.tone
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1
            StyledText {
                Layout.fillWidth: true
                text: line.text
                // From an invitation anyone may send: never as markup.
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                font.underline: line.link && lineMouse.containsMouse
                color: line.link ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
                MouseArea {
                    id: lineMouse
                    anchors.fill: parent
                    enabled: line.link
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: line.activated()
                }
            }
            StyledText {
                Layout.fillWidth: true
                visible: line.sub !== ""
                text: line.sub
                wrapMode: Text.Wrap
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
        }
    }

    ColumnLayout {
        anchors { fill: parent; margins: 14 }
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 2
            CalendarButton {
                visible: root.narrow
                icon: "arrow_back"
                tip: Translation.tr("Back")
                onClicked: root.closed()
            }
            Item { Layout.fillWidth: true }
            CalendarButton {
                visible: !root.event?.readOnly
                icon: "edit"
                tip: Translation.tr("Edit (E)")
                onClicked: root.editRequested()
            }
            CalendarButton {
                visible: !root.event?.readOnly
                icon: "delete"
                tip: Translation.tr("Delete (Del)")
                onClicked: root.confirming = !root.confirming
            }
            CalendarButton {
                visible: !root.narrow
                icon: "close"
                tip: Translation.tr("Close (Escape)")
                onClicked: root.closed()
            }
        }

        // Delete? For a series, this one or all of them.
        Rectangle {
            Layout.fillWidth: true
            visible: root.confirming
            implicitHeight: confirmColumn.implicitHeight + 24
            radius: Appearance.rounding.normal
            color: Appearance.colors.colErrorContainer
            ColumnLayout {
                id: confirmColumn
                anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 12 }
                spacing: 8
                StyledText {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    color: Appearance.colors.colOnErrorContainer
                    textFormat: Text.PlainText
                    text: Translation.tr("Delete \"%1\"?").arg(root.event?.summary ?? "")
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: 8
                    PanelButton {
                        compact: true
                        text: Translation.tr("Cancel")
                        onClicked: root.confirming = false
                    }
                    PanelButton {
                        compact: true
                        filled: true
                        icon: "delete"
                        text: root.event?.recurring ? Translation.tr("This event") : Translation.tr("Delete")
                        onClicked: root.removed(root.event, false)
                    }
                    PanelButton {
                        visible: !!root.event?.recurring
                        compact: true
                        filled: true
                        text: Translation.tr("All events")
                        onClicked: root.removed(root.event, true)
                    }
                }
            }
        }

        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentHeight: body.implicitHeight + 10
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            ScrollBar.vertical: StyledScrollBar {}
            ColumnLayout {
                id: body
                width: parent.width
                spacing: 16
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 14
                    Rectangle {
                        Layout.alignment: Qt.AlignTop
                        Layout.topMargin: 7
                        Layout.leftMargin: 2
                        implicitWidth: 16
                        implicitHeight: 16
                        radius: 5
                        color: root.event?.color || Appearance.colors.colPrimary
                    }
                    StyledText {
                        Layout.fillWidth: true
                        text: root.event?.summary ?? ""
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        font.pixelSize: Appearance.font.pixelSize.huge
                        font.weight: Font.Medium
                        color: Appearance.colors.colOnLayer1
                    }
                }
                Line {
                    icon: "schedule"
                    text: root.whenDay
                    sub: [root.whenTime, root.soon].filter(s => !!s).join(" · ")
                }
                Line {
                    visible: !!root.event?.recurring
                    icon: "repeat"
                    text: Translation.tr("Repeats")
                }
                PanelButton {
                    visible: (root.event?.meetingUrl ?? "") !== "" && root.event.end > root.now
                    Layout.leftMargin: 32
                    filled: true
                    icon: "videocam"
                    text: Translation.tr("Join")
                    onClicked: AppLaunch.openUrl(root.event.meetingUrl)
                }
                Line {
                    readonly property bool web: /^https?:\/\//i.test(root.event?.location ?? "")
                    icon: "location_on"
                    text: root.event?.location ?? ""
                    link: true
                    onActivated: AppLaunch.openUrl(web ? text : `https://www.google.com/maps/search/?api=1&query=${encodeURIComponent(text)}`)
                }
                Line {
                    icon: "notifications"
                    text: (root.event?.reminders ?? []).map(root.reminderText).join(", ")
                }
                Line {
                    icon: "calendar_month"
                    text: root.event?.calendarName ?? ""
                    sub: [Accounts.several ? Accounts.nameOf(root.event?.account ?? "") : "", root.event?.readOnly ? Translation.tr("Read-only") : ""].filter(s => !!s).join(" · ")
                }
                Line {
                    icon: "notes"
                    // Google's notes may be HTML: shown as text.
                    text: (root.event?.description ?? "").replace(/<br\s*\/?>|<\/p>|<\/li>/gi, "\n").replace(/<[^>]+>/g, "")
                        .replace(/&nbsp;/g, " ").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&amp;/g, "&").replace(/\n{3,}/g, "\n\n").trim()
                }
            }
        }
    }
}
