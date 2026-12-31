pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.ii.sidebarLeft.aiChat
import QtQuick
import QtQuick.Layouts
import Quickshell

/**
 * One message of the conversation in DAI's bubble (AgentSpeech.qml): the
 * user's words in a pill on the right; DAI's as the side panel draws them
 * (links, lists, code, tables, pictures; selectable), without what it
 * thought and did.
 */
ColumnLayout {
    id: root
    required property var message
    property color fg
    property color accent
    property string fontFamily
    property bool square: false

    readonly property bool mine: root.message?.role === "user"
    // Split again at most once per turn of the event loop while it streams.
    property string shownContent: ""
    function sync() {
        root.shownContent = root.message?.content ?? "";
    }
    onMessageChanged: root.sync()
    Component.onCompleted: root.sync()
    Connections {
        target: root.message ?? null
        function onContentChanged() { Qt.callLater(root.sync) }
    }
    readonly property list<var> blocks: root.mine ? []
        : StringUtils.splitMarkdownBlocks(root.shownContent).filter(b => b.type !== "think")

    visible: root.mine || root.blocks.length > 0
    spacing: 4

    Item {
        visible: root.mine
        Layout.fillWidth: true
        implicitHeight: mineColumn.implicitHeight + 10
        Rectangle {
            anchors.right: parent.right
            height: parent.height
            width: Math.min(parent.width * 0.85, mineColumn.implicitWidth + 20)
            radius: root.square ? 0 : 12
            color: Qt.alpha(root.accent, 0.22)
            ColumnLayout {
                id: mineColumn
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 2
                // The file it went with, by name.
                StyledText {
                    visible: text.length > 0
                    Layout.fillWidth: true
                    elide: Text.ElideMiddle
                    textFormat: Text.PlainText
                    text: root.mine ? FileUtils.fileNameForPath(root.message?.localFilePath ?? "") : ""
                    font.family: root.fontFamily
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: root.fg
                    opacity: 0.7
                }
                StyledText {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    maximumLineCount: 6
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    text: root.mine ? root.shownContent : ""
                    font.family: root.fontFamily
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: root.fg
                }
            }
        }
    }

    Repeater {
        model: ScriptModel {
            values: root.blocks.map((block, i) => `${i}:${block.type}`)
        }
        delegate: Loader {
            id: blockLoader
            required property int index
            readonly property var block: root.blocks[index] ?? ({ type: "text", content: "" })
            Layout.fillWidth: true
            sourceComponent: block.type === "code" ? codeBlock : block.type === "image" ? imageBlock : textBlock
            Component {
                id: textBlock
                MessageTextBlock {
                    enableMouseSelection: true
                    segmentContent: blockLoader.block.content
                    messageData: root.message
                    done: root.message?.done ?? true
                    forceDisableChunkSplitting: true
                    textColor: root.fg
                    fontFamily: root.fontFamily
                    fontSize: Appearance.font.pixelSize.normal
                    sideMargin: 0
                    linkColor: String(root.accent)
                }
            }
            Component {
                id: codeBlock
                MessageCodeBlock {
                    enableMouseSelection: true
                    segmentContent: blockLoader.block.content
                    segmentLang: blockLoader.block.lang ?? ""
                    messageData: root.message
                }
            }
            Component {
                id: imageBlock
                MessageImageBlock {
                    path: blockLoader.block.path ?? ""
                    alt: blockLoader.block.alt ?? ""
                }
            }
        }
    }
}
