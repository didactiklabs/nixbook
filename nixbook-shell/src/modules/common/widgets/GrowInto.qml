import QtQuick
import qs.modules.common

// What was clicked growing into what it opens: a plate in its colour goes from
// the one's place to the other's as it fades, over the content (which is there
// at once, nothing waits for this). `play(from, to, color)`, rects in the
// parent's coordinates. Nothing is drawn at rest.
Rectangle {
    id: root
    property rect from
    property rect to
    property real t: 1
    visible: root.t < 1
    enabled: false
    x: root.from.x + (root.to.x - root.from.x) * root.t
    y: root.from.y + (root.to.y - root.from.y) * root.t
    width: root.from.width + (root.to.width - root.from.width) * root.t
    height: root.from.height + (root.to.height - root.from.height) * root.t
    radius: Appearance.rounding.small + (Appearance.rounding.large - Appearance.rounding.small) * root.t
    opacity: 0.7 * (1 - root.t)
    function play(from, to, color) {
        if (Appearance.still) return;
        grow.stop();
        root.from = from;
        root.to = to;
        root.color = color;
        root.t = 0;
        grow.start();
    }
    NumberAnimation {
        id: grow
        target: root
        property: "t"
        to: 1
        duration: 300
        easing.type: Easing.BezierSpline
        easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
    }
}
