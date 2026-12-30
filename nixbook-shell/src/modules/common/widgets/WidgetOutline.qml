import QtQuick
import qs.modules.common
import qs.modules.common.functions

/**
 * Persona accents for desktop widget cards, drawn over a card, above its
 * content: no bold outline (it made every card loud), just a hairline edge,
 * and a short accent bar down the left side, in the variant's accent (Persona.stripeColor: P5 red, P3R cyan, P4
 * yellow). Pairs with WidgetShadow's short hard shadow; same placement as it
 * (a sibling of the card or a child of it). Rectangle targets only.
 */
Item {
    id: root
    required property Item target
    anchors.fill: target
    z: 10
    visible: Persona.shapes

    // Hairline edge.
    Rectangle {
        anchors.fill: parent
        radius: root.target.radius
        color: "transparent"
        border.width: 1
        border.color: ColorUtils.transparentize(Persona.frameBorderColor, 0.82)
    }

    // The accent, down the left edge (the Royal menus' tab).
    Rectangle {
        x: 5
        y: parent.height * 0.18
        width: 3
        height: Math.min(40, parent.height * 0.3)
        radius: 1.5
        color: Persona.stripeColor
    }
}
