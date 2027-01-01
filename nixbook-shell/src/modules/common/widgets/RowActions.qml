import qs.modules.common
import QtQuick

// What a row's buttons stand on: its right end, covering what is there.
Rectangle {
    id: actions
    property bool shown: false
    default property alias buttons: actionsRow.data
    anchors.right: parent.right
    anchors.rightMargin: 6
    anchors.verticalCenter: parent.verticalCenter
    z: 1
    implicitWidth: actionsRow.implicitWidth + 4
    implicitHeight: actionsRow.implicitHeight + 4
    radius: Appearance.rounding.full
    color: Appearance.colors.colLayer1BaseHover
    opacity: actions.shown ? 1 : 0
    visible: opacity > 0
    Behavior on opacity {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }
    Row {
        id: actionsRow
        anchors.centerIn: parent
    }
}
