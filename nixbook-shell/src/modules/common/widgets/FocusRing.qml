import QtQuick
import qs.modules.common

// Where the keyboard is: an outline around a control reached with Tab (never
// after a click). `shown` is the control's visualFocus.
Rectangle {
    id: root
    property bool shown: false
    // The control's own corners.
    property real around: Appearance.rounding.small
    anchors.fill: parent
    anchors.margins: -3
    z: 100
    visible: root.shown
    radius: Math.min(height / 2, root.around + 3)
    color: "transparent"
    border.width: 2
    border.color: Appearance.colors.colPrimary
}
