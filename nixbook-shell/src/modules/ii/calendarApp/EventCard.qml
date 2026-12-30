import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.tasks
import QtQuick
import QtQuick.Layouts

// An event in a list (the day's panel, the agenda): its colour, time,
// title, place and calendar, Join for a meeting.
Rectangle {
    id: root
    property var event
    property bool past: false
    property bool selected: false
    signal clicked()

    implicitHeight: column.implicitHeight + 20
    radius: Appearance.rounding.normal
    color: root.selected ? Appearance.colors.colSecondaryContainer
        : mouse.containsMouse ? Appearance.colors.colLayer2Hover : Appearance.colors.colLayer2Base
    opacity: root.past && !root.selected ? 0.6 : 1
    Behavior on color { ColorAnimation { duration: 120 } }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
    Rectangle {
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom; margins: 8 }
        width: 4
        radius: 2
        color: root.event.color || Appearance.colors.colPrimary
    }
    RowLayout {
        id: column
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 22; rightMargin: 10 }
        spacing: 10
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            StyledText {
                Layout.fillWidth: true
                text: root.event.summary
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                font.weight: Font.Medium
                color: root.selected ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer2
            }
            StyledText {
                Layout.fillWidth: true
                readonly property string fmt: Config.options?.time.format ?? "hh:mm"
                text: [root.event.allDay ? Translation.tr("All day")
                        : `${Translation.locale.toString(root.event.start, fmt)} – ${Translation.locale.toString(root.event.end, fmt)}`,
                    root.event.location, root.event.calendarName].filter(s => !!s).join(" · ")
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
        }
        MaterialSymbol {
            visible: root.event.recurring
            text: "repeat"
            iconSize: Appearance.font.pixelSize.normal
            color: Appearance.colors.colSubtext
        }
        PanelButton {
            visible: root.event.meetingUrl !== "" && !root.past
            compact: true
            filled: true
            icon: "videocam"
            text: Translation.tr("Join")
            onClicked: Qt.openUrlExternally(root.event.meetingUrl)
        }
    }
}
