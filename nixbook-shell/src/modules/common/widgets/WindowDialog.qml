import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

Rectangle {
    id: root

    property bool show: false
    default property alias data: contentColumn.data
    property real backgroundHeight: dialogBackground.implicitHeight
    property real backgroundWidth: 350
    // Where it grows from, in this item's coordinates: what was clicked.
    property point origin: Qt.point(root.width / 2, root.height / 2)
    // 0 closed, 1 open.
    property real t: root.show ? 1 : 0
    Behavior on t {
        NumberAnimation {
            duration: root.show ? 260 : 130
            easing.type: Easing.BezierSpline
            easing.bezierCurve: root.show ? Appearance.animationCurves.emphasizedDecel : Appearance.animationCurves.exit
        }
    }

    signal dismiss()
    Keys.onPressed: (event) => {
        if (event.key === Qt.Key_Escape) {
            root.dismiss();
            event.accepted = true;
        }
    }

    color: root.show ? Appearance.colors.colScrim : ColorUtils.transparentize(Appearance.colors.colScrim)
    Behavior on color {
        animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
    }
    visible: root.show || root.t > 0

    radius: Appearance.rounding.screenRounding - Appearance.sizes.gapsOut + 1

    MouseArea { // Clicking outside the dialog should dismiss
        cursorShape: Qt.PointingHandCursor
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        onPressed: root.dismiss()
    }

    Rectangle {
        id: dialogBackground
        anchors.horizontalCenter: parent.horizontalCenter
        radius: Appearance.rounding.large
        color: Appearance.m3colors.m3surfaceContainerHigh // Use opaque version of layer3
        
        y: (root.height - height) / 2
        // Never wider than what it opens in (the right panel).
        implicitWidth: Math.min(root.backgroundWidth, root.width - 24)
        // The dialog's own height, or its content's.
        height: root.backgroundHeight
        implicitHeight: contentColumn.implicitHeight + dialogBackground.radius * 2
        opacity: Math.min(1, root.t * 1.8)
        transform: Scale {
            origin.x: root.origin.x - dialogBackground.x
            origin.y: root.origin.y - dialogBackground.y
            xScale: Appearance.still ? 1 : 0.35 + 0.65 * root.t
            yScale: xScale
        }
        // A content that grows (the list of networks arriving) glides.
        Behavior on height {
            enabled: root.t === 1
            NumberAnimation {
                duration: 180
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
            }
        }

        MouseArea { // So clicking inside the dialog won't dismiss
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            hoverEnabled: true
        }

        ColumnLayout {
            id: contentColumn
            anchors {
                fill: parent
                margins: dialogBackground.radius
            }
            spacing: 16

        }
    }
}
