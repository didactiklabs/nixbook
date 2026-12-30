import QtQuick
import qs.modules.common

// The press of a button felt: in the button's `transform`, it sinks by a few
// pixels while `down` and springs back. In pixels, not a share: a wide row
// moves its edges as little as an icon button does.
Scale {
    id: root
    required property Item item
    property bool down: false
    property real depth: 3
    property real t: 0
    origin.x: root.item.width / 2
    origin.y: root.item.height / 2
    xScale: root.item.width > 0 ? 1 - Math.min(0.08, root.depth * 2 / root.item.width) * root.t : 1
    yScale: root.item.height > 0 ? 1 - Math.min(0.08, root.depth * 2 / Math.max(root.item.width, root.item.height)) * root.t : 1
    onDownChanged: {
        if (Appearance.still) return;
        spring.stop();
        spring.duration = root.down ? 70 : 260;
        spring.to = root.down ? 1 : 0;
        spring.start();
    }
    property NumberAnimation spring: NumberAnimation {
        target: root
        property: "t"
        easing.type: root.down ? Easing.OutCubic : Easing.OutBack
        easing.overshoot: 2
    }
}
