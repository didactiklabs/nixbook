import QtQuick
import qs
import qs.modules.common
import qs.modules.common.widgets

// A big number and what it counts.
Item {
    id: root
    property int value: 0
    property string label: ""
    property color tone: Appearance.colors.colPrimary
    implicitHeight: valueText.implicitHeight + labelText.implicitHeight
    implicitWidth: Math.max(valueText.implicitWidth, labelText.implicitWidth)

    StyledText {
        id: valueText
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: labelText.top
        text: String(root.value)
        font.pixelSize: 30
        font.weight: Font.Medium
        color: root.value > 0 ? root.tone : Appearance.colors.colSubtext
    }
    StyledText {
        id: labelText
        width: Math.min(implicitWidth, root.width)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        text: root.label
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colSubtext
    }
}
