import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import QtQuick

// An event as the views draw it: its calendar's colour as a bar and a tint
// under readable text, whatever that colour is. One line when it is low,
// the title then the time when there is room.
Rectangle {
    id: root
    property var event: null
    property bool selected: false
    property bool hovered: false
    property bool past: false
    // Its place while it is dragged elsewhere.
    property bool dragged: false
    // The times shown (a drag shows where it would land).
    property var start: root.event?.start ?? new Date()
    property var end: root.event?.end ?? new Date()
    readonly property color tone: root.event?.color || Appearance.colors.colPrimary
    readonly property bool roomy: root.height >= 34
    readonly property string timeText: {
        if (!root.event || root.event.allDay) return ""
        return root.roomy ? CalendarEvents.timesText(root.start, root.end) : CalendarEvents.timeText(root.start)
    }

    radius: Math.min(Appearance.rounding.verysmall, height / 2)
    clip: true
    color: ColorUtils.mix(root.tone, Appearance.colors.colLayer1Base, root.selected ? 0.6 : root.hovered ? 0.48 : 0.38)
    opacity: root.dragged ? 0.3 : root.past && !root.selected ? 0.68 : 1
    border.width: root.selected ? 1 : 0
    border.color: root.tone
    Behavior on color { ColorAnimation { duration: 120 } }

    Rectangle {
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
        width: 3
        color: root.tone
    }
    StyledText {
        id: title
        anchors { left: parent.left; right: parent.right; leftMargin: 9; rightMargin: 5 }
        y: root.roomy ? 4 : (root.height - height) / 2
        text: root.roomy || root.timeText === "" ? (root.event?.summary ?? "") : `${root.event?.summary ?? ""}, ${root.timeText}`
        // From an invitation anyone may send: never as markup.
        textFormat: Text.PlainText
        elide: Text.ElideRight
        wrapMode: root.height >= 66 ? Text.Wrap : Text.NoWrap
        maximumLineCount: root.height >= 66 ? 2 : 1
        font.pixelSize: Appearance.font.pixelSize.smaller
        font.weight: Font.Medium
        color: Appearance.colors.colOnLayer1
    }
    StyledText {
        visible: root.roomy
        anchors { left: title.left; right: title.right; top: title.bottom }
        text: [root.timeText, root.height >= 60 ? root.event?.location : ""].filter(s => !!s).join(" · ")
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font.pixelSize: Appearance.font.pixelSize.smallest
        color: Appearance.colors.colOnLayer1
        opacity: 0.75
    }
}
