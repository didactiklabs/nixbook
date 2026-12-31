pragma ComponentBehavior: Bound

import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell

ColumnLayout {
    id: root
    // These are needed on the parent loader
    property bool editing: false
    property bool renderMarkdown: true
    property bool enableMouseSelection: false
    property var segmentContent: ({})
    property var messageData: {}
    property bool done: true
    property bool forceDisableChunkSplitting: false
    // The message's own look (the panel's), or its host's (DAI's bubble).
    property color textColor: root.messageData?.thinking ? Appearance.colors.colSubtext
        : Persona.shapes ? "white" : Appearance.colors.colOnLayer1
    property string fontFamily: Appearance.font.family.reading
    property real fontSize: Appearance.font.pixelSize.small
    property real sideMargin: 10
    // The links', "" for the application's.
    property string linkColor: String(Appearance.colors.colPrimary)
    function shown(markdown) {
        const safe = StringUtils.withoutRemoteImages(markdown);
        return root.linkColor.length > 0 ? StringUtils.colorLinks(safe, root.linkColor) : safe;
    }

    property string shownText: ""
    property bool fadeChunkSplitting: !forceDisableChunkSplitting && !editing && !/\n\|/.test(shownText) && Config.options.sidebar.ai.textFadeIn

    Layout.fillWidth: true

    onEditingChanged: if (root.editing) root.shownText = root.segmentContent
    onSegmentContentChanged: if (root.segmentContent) root.shownText = root.segmentContent

    spacing: 0
    // The shown text in chunks (paragraphs / list items while fading in,
    // else one). Delegates are keyed by position, so while an answer streams
    // the growing last chunk updates its TextArea in place: keying them by
    // the chunk strings (the old ScriptModel of strings) recreated that
    // TextArea on every update — a flicker, and a full markdown re-layout of
    // long answers each time. A new chunk fades in once when it appears.
    readonly property list<string> chunks: root.fadeChunkSplitting
        ? root.shownText.split(/\n\n(?= {0,2})|\n(?= {0,2}[-\*])/g).filter(line => line.trim() !== "")
        : [root.shownText]
    Repeater {
        id: textLinesRepeater
        model: ScriptModel {
            values: root.chunks.map((_, i) => i)
        }
        delegate: TextArea {
            id: textArea
            required property int index
            readonly property string chunk: root.chunks[index] ?? ""

            // Fade in a chunk that appears while the answer streams: start
            // hidden without animating, then animate in.
            property bool revealed: true
            property bool animateOpacity: false
            opacity: revealed ? 1 : 0
            Component.onCompleted: {
                if (root.fadeChunkSplitting && !(root.messageData?.done ?? true)) {
                    revealed = false;
                    animateOpacity = true;
                    Qt.callLater(() => textArea.revealed = true);
                }
            }
            Behavior on opacity {
                enabled: textArea.animateOpacity
                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
            }

            Layout.fillWidth: true
            readOnly: !editing
            selectByMouse: enableMouseSelection || editing
            renderType: Text.NativeRendering
            font.family: root.fontFamily
            leftPadding: root.sideMargin
            rightPadding: root.sideMargin
            font.hintingPreference: Font.PreferNoHinting // Prevent weird bold text
            font.pixelSize: root.fontSize
            selectedTextColor: Appearance.m3colors.m3onSecondaryContainer
            selectionColor: Appearance.colors.colSecondaryContainer
            wrapMode: TextEdit.Wrap
            // Text straight on the message (a style's TextArea box showed as a
            // white field); the Persona chat is white semi-bold on black.
            background: null
            color: root.textColor
            font.weight: Persona.shapes ? Font.DemiBold : Font.Normal
            textFormat: renderMarkdown ? TextEdit.MarkdownText : TextEdit.PlainText
            text: root.renderMarkdown && !root.editing ? root.shown(textArea.chunk) : textArea.chunk

            onTextChanged: {
                if (!root.editing) return
                segmentContent = text
            }

            onLinkActivated: (link) => {
                // Web and mail links only: the answer could point xdg-open at a local file.
                if (!/^(https?|mailto):/i.test(link)) return
                AppLaunch.openUrl(link)
                GlobalStates.sidebarLeftOpen = false
            }

            MouseArea { // Pointing hand for links
                anchors.fill: parent
                acceptedButtons: Qt.NoButton // Only for hover
                hoverEnabled: true
                cursorShape: parent.hoveredLink !== "" ? Qt.PointingHandCursor : 
                    (enableMouseSelection || editing) ? Qt.IBeamCursor : Qt.ArrowCursor
            }

            // Rectangle {
            //     anchors.fill: parent
            //     color: "#22786378"
            //     border.width: 1
            //     border.color: "#7E7E7E"
            // }
        }
    }
}
