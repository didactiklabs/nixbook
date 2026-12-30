import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// A round icon button of the Calendar window, with its tooltip.
Rectangle {
    id: button
    property string icon
    property string tip
    property bool toggled: false
    signal clicked()
    implicitWidth: 38
    implicitHeight: 38
    radius: 19
    color: button.toggled ? Appearance.colors.colSecondaryContainer
        : buttonMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
    Behavior on color { ColorAnimation { duration: 120 } }
    MaterialSymbol {
        anchors.centerIn: parent
        text: button.icon
        iconSize: Appearance.font.pixelSize.larger
        color: button.toggled ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
    }
    MouseArea {
        id: buttonMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: button.clicked()
    }
    PopupToolTip {
        text: button.tip
        extraVisibleCondition: buttonMouse.containsMouse && button.tip !== ""
    }
}
