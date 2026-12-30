import QtQuick
import qs.modules.common

// Content that changes in place (another day, note, task, contact) settles
// in instead of jumping: put in the item's `transform`, it fades `item` in
// and slides it from (dx, dy) each time `key` changes. Only the new content
// moves, so nothing waits: what is clicked shows at once.
Translate {
    id: root
    required property Item item
    property var key
    property real dx: 0
    property real dy: 10
    // (After the page's own handler of the change, which may set dx and dy.)
    onKeyChanged: if (root.item?.visible) Qt.callLater(root.play)
    function play() {
        motion.stop();
        // Not from nothing: a heavy page takes a frame or two to build, and
        // an empty window for that long is a flash.
        root.item.opacity = 0.4;
        root.x = Appearance.still ? 0 : root.dx;
        root.y = Appearance.still ? 0 : root.dy;
        motion.start();
    }
    property ParallelAnimation motion: ParallelAnimation {
        id: motion
        NumberAnimation {
            target: root.item
            property: "opacity"
            to: 1
            duration: 140
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: root
            properties: "x,y"
            to: 0
            duration: 240
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
        }
    }
}
