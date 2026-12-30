import QtQuick
import qs.modules.common
import qs.modules.common.functions

// The shape of what is coming, while it loads: grey rows (a picture and two
// lines) or a grid of cards, breathing, in the place of the real ones. Only
// for a list that is empty: one that is being refreshed keeps what it has.
// Fades in after a moment, so a quick answer shows none; nothing is built or
// animated once `shown` is false.
Item {
    id: root
    property bool shown: false
    // Rows: the picture's size and the row's height. Grid: columns > 0, each
    // card `cardExtra` higher than wide.
    property real pictureWidth: 38
    property real pictureHeight: 38
    property real rowHeight: 48
    property int columns: 0
    property real cardExtra: 40
    property real spacing: 8
    clip: true

    Loader {
        anchors.fill: parent
        active: root.shown
        sourceComponent: Item {
            id: body
            readonly property real cell: root.columns > 0 ? (root.width - (root.columns - 1) * root.spacing) / root.columns : 0
            readonly property int count: root.columns > 0
                ? root.columns * Math.ceil(root.height / (cell + root.cardExtra + root.spacing))
                : Math.ceil(root.height / root.rowHeight)
            readonly property color tone: Qt.alpha(Appearance.colors.colOnLayer1, 0.1)
            opacity: 0
            SequentialAnimation {
                running: ObjectUtils.shown(root)
                PauseAnimation { duration: 150 }
                NumberAnimation { target: body; property: "opacity"; to: 1; duration: 200 }
                SequentialAnimation {
                    loops: Appearance.still ? 1 : Animation.Infinite
                    NumberAnimation { target: body; property: "opacity"; to: Appearance.still ? 1 : 0.45; duration: 700; easing.type: Easing.InOutSine }
                    NumberAnimation { target: body; property: "opacity"; to: 1; duration: 700; easing.type: Easing.InOutSine }
                }
            }
            Repeater {
                model: Math.max(0, Math.min(24, body.count))
                delegate: Item {
                    id: ghost
                    required property int index
                    readonly property bool card: root.columns > 0
                    x: card ? (index % root.columns) * (body.cell + root.spacing) : 0
                    y: card ? Math.floor(index / root.columns) * (body.cell + root.cardExtra + root.spacing) : index * root.rowHeight
                    width: card ? body.cell : root.width
                    height: card ? body.cell + root.cardExtra : root.rowHeight
                    Rectangle {
                        id: picture
                        x: ghost.card ? 0 : 6
                        y: ghost.card ? 0 : (parent.height - height) / 2
                        width: ghost.card ? parent.width : root.pictureWidth
                        height: ghost.card ? body.cell : root.pictureHeight
                        radius: Appearance.rounding.small
                        color: body.tone
                    }
                    Rectangle {
                        x: ghost.card ? 0 : picture.x + picture.width + 12
                        y: ghost.card ? picture.height + 8 : parent.height / 2 - 13
                        // Not all as long, as titles aren't.
                        width: (parent.width - x) * [0.72, 0.55, 0.83, 0.64][ghost.index % 4]
                        height: 11
                        radius: 5.5
                        color: body.tone
                    }
                    Rectangle {
                        x: ghost.card ? 0 : picture.x + picture.width + 12
                        y: ghost.card ? picture.height + 25 : parent.height / 2 + 5
                        width: (parent.width - x) * [0.4, 0.33, 0.46, 0.28][ghost.index % 4]
                        height: 8
                        radius: 4
                        color: body.tone
                    }
                }
            }
        }
    }
}
