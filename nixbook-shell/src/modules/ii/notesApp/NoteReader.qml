pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.widgets
import "../../common/functions/note_blocks.js" as NoteBlocks
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// A note as it reads: its title, headings, lists, bold and links, with items
// to tick. A tick is written in the note's text; a double click edits it.
Flickable {
    id: root
    property string text: ""
    signal ticked(int line)
    signal editRequested()

    contentHeight: column.implicitHeight + 60
    boundsBehavior: Flickable.StopAtBounds
    clip: true
    ScrollBar.vertical: StyledScrollBar {}

    // Inline Markdown only: no HTML, no picture fetched from the web.
    function inline(text) {
        return text.replace(/</g, "&lt;").replace(/!\[/g, "[")
            .replace(/(^|[\s(])(https?:\/\/[^\s)]+)/g, "$1[$2]($2)").replace(/\n/g, "  \n")
    }

    MouseArea {
        width: root.width
        height: Math.max(root.height, root.contentHeight)
        onDoubleClicked: root.editRequested()
    }
    ColumnLayout {
        id: column
        // As the editor's text: a comfortable width, centred.
        readonly property real side: Math.max(16, (root.width - 760) / 2)
        x: side
        y: 12
        width: root.width - 2 * side
        spacing: 4

        Repeater {
            // By place: a tick doesn't rebuild the note.
            model: NoteBlocks.blocks(root.text).length
            delegate: RowLayout {
                id: row
                required property int index
                readonly property var block: NoteBlocks.blocks(root.text)[index] ?? { kind: "gap", text: "" }
                readonly property bool heading: block.kind === "title" || block.kind === "heading"
                Layout.fillWidth: true
                Layout.leftMargin: (block.indent ?? 0) * 24
                Layout.topMargin: block.kind === "heading" ? 10 : 0
                Layout.bottomMargin: block.kind === "title" ? 8 : 0
                Layout.preferredHeight: block.kind === "gap" ? 10 : -1
                spacing: 10

                Rectangle {
                    visible: row.block.kind === "check"
                    Layout.alignment: Qt.AlignTop
                    Layout.topMargin: 3
                    implicitWidth: 20
                    implicitHeight: 20
                    radius: 7
                    color: row.block.done ? Appearance.colors.colPrimary : tick.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
                    border.width: row.block.done ? 0 : 2
                    border.color: Appearance.colors.colOutline
                    Behavior on color { ColorAnimation { duration: 120 } }
                    MaterialSymbol {
                        anchors.centerIn: parent
                        visible: row.block.done
                        text: "check"
                        iconSize: 16
                        color: Appearance.colors.colOnPrimary
                    }
                    MouseArea {
                        id: tick
                        anchors { fill: parent; margins: -5 }
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.ticked(row.block.line)
                    }
                }
                StyledText {
                    visible: row.block.kind === "item"
                    Layout.alignment: Qt.AlignTop
                    text: row.block.mark ?? ""
                    font.pixelSize: Appearance.font.pixelSize.large
                    color: Appearance.colors.colPrimary
                }
                Rectangle {
                    visible: row.block.kind === "rule"
                    Layout.fillWidth: true
                    Layout.topMargin: 8
                    Layout.bottomMargin: 8
                    implicitHeight: 1
                    color: Appearance.colors.colOutlineVariant
                }
                StyledText {
                    visible: row.block.kind !== "gap" && row.block.kind !== "rule"
                    Layout.fillWidth: true
                    text: root.inline(row.block.text)
                    textFormat: Text.MarkdownText
                    wrapMode: Text.Wrap
                    font.pixelSize: row.block.kind === "title" ? Appearance.font.pixelSize.hugeass
                        : row.heading ? Appearance.font.pixelSize.huge - Math.min(3, (row.block.level ?? 1) - 1) : Appearance.font.pixelSize.large
                    font.weight: row.heading ? Font.DemiBold : Font.Normal
                    font.strikeout: row.block.done ?? false
                    color: row.block.kind === "heading" ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer0
                    linkColor: Appearance.colors.colPrimary
                    opacity: row.block.done ? 0.55 : 1
                    onLinkActivated: link => { if (/^https?:\/\//i.test(link)) Qt.openUrlExternally(link) }
                    HoverHandler {
                        cursorShape: parent.hoveredLink !== "" ? Qt.PointingHandCursor : Qt.ArrowCursor
                    }
                }
            }
        }
    }
}
