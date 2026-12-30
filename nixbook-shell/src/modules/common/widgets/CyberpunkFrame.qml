import QtQuick
import QtQuick.Shapes
import qs.modules.common
import qs.modules.common.functions

/**
 * Cyberpunk 2077 panel frame, drawn *behind* content (Cyberpunk.frames),
 * after the in-world screens of the game's UI art: a chamfered body (top left
 * and bottom right cut), a hairline outline in the accent and one short accent
 * bar. The cuts and the neon line say it; the art's rulers, gauges and tags
 * were clutter around what is read.
 *
 * Static shapes (GPU, no per-frame work: the sidebars stay mapped).
 *
 *   CyberpunkFrame { anchors.fill: parent; z: -1; color: Appearance.colors.colLayer0 }
 */
Item {
    id: root
    property color color: Appearance.colors.colLayer0
    property color lineColor: Cyberpunk.line
    property real cut: 12
    property real lineOpacity: 0.4

    readonly property color hairline: ColorUtils.transparentize(root.lineColor, 1 - root.lineOpacity)
    readonly property real w: root.width
    readonly property real h: root.height

    // Body + outline.
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: root.color
            strokeColor: root.hairline
            strokeWidth: 1
            joinStyle: ShapePath.MiterJoin
            startX: root.cut; startY: 0.5
            PathLine { x: root.w - 0.5; y: 0.5 }
            PathLine { x: root.w - 0.5; y: root.h - root.cut }
            PathLine { x: root.w - root.cut; y: root.h - 0.5 }
            PathLine { x: 0.5; y: root.h - 0.5 }
            PathLine { x: 0.5; y: root.cut }
            PathLine { x: root.cut; y: 0.5 }
        }
    }

    // The accent: a short bar on the left, under the cut.
    Rectangle {
        x: 0
        y: root.cut + 10
        width: 2
        height: Math.min(28, root.h * 0.25)
        color: root.lineColor
    }
}
