import QtQuick
import qs.modules.common

/**
 * Ghibli theme background for a tall panel (the sidebars): a wash of the
 * theme's colour and the variant's spirit, small, in the bottom corner. Drawn
 * under the panel's content; hidden unless the theme and its spirits are on.
 */
Item {
    id: root
    visible: Ghibli.spirits
    clip: true

    // The theme's colour rising from the bottom of the panel.
    Rectangle {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: Math.min(260, parent.height * 0.3)
        gradient: Gradient {
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 1; color: Qt.alpha(Appearance.colors.colPrimary, 0.08) }
        }
    }

    GhibliSpirit {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 18
        anchors.bottomMargin: 12
        width: 56
        height: width
        opacity: 0.85
        // Under the content: no hover wobble (the content gets the pointer).
        wobbleOnHover: false
        // Still: the sidebars stay mapped while closed (faded out), so an
        // endless animation here repainted them every frame. It moves when
        // clicked.
        idle: false
    }
}
