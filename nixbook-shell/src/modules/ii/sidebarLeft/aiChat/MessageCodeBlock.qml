pragma ComponentBehavior: Bound

import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import org.kde.syntaxhighlighting

ColumnLayout {
    id: root
    // These are needed on the parent loader
    property bool editing: false
    property bool renderMarkdown: true
    property bool enableMouseSelection: false
    property var segmentContent: ({})
    property var segmentLang: "txt"
    property var messageData: {}
    property bool isCommandRequest: segmentLang === "command"
    property var displayLang: (isCommandRequest ? "bash" : segmentLang)

    property real codeBlockBackgroundRounding: Appearance.rounding.small
    property real codeBlockHeaderPadding: 3
    property real codeBlockComponentSpacing: 2

    spacing: codeBlockComponentSpacing

    Rectangle { // Code background
        Layout.fillWidth: true
        topLeftRadius: codeBlockBackgroundRounding
        topRightRadius: codeBlockBackgroundRounding
        bottomLeftRadius: Appearance.rounding.unsharpen
        bottomRightRadius: Appearance.rounding.unsharpen
        color: Appearance.colors.colSurfaceContainerHighest
        implicitHeight: codeBlockTitleBarRowLayout.implicitHeight + codeBlockHeaderPadding * 2

        RowLayout { // Language and buttons
            id: codeBlockTitleBarRowLayout
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: codeBlockHeaderPadding
            anchors.rightMargin: codeBlockHeaderPadding
            spacing: 5

            StyledText {
                id: codeBlockLanguage
                Layout.alignment: Qt.AlignLeft
                Layout.fillWidth: false
                Layout.topMargin: 7
                Layout.bottomMargin: 7
                Layout.leftMargin: 10
                font.pixelSize: Appearance.font.pixelSize.small
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer2
                text: root.displayLang ? Repository.definitionForName(root.displayLang).name : "plain"
            }

            Item { Layout.fillWidth: true }

            ButtonGroup {
                AiMessageControlButton {
                    id: copyCodeButton
                    buttonIcon: activated ? "inventory" : "content_copy"

                    onClicked: {
                        Clipboard.copy(segmentContent)
                        copyCodeButton.activated = true
                        copyIconTimer.restart()
                    }

                    Timer {
                        id: copyIconTimer
                        interval: 1500
                        repeat: false
                        onTriggered: {
                            copyCodeButton.activated = false
                        }
                    }
                    StyledToolTip {
                        text: Translation.tr("Copy code")
                    }
                }
                AiMessageControlButton {
                    id: saveCodeButton
                    buttonIcon: activated ? "check" : "save"

                    onClicked: {
                        // The language comes from the AI's answer: only a
                        // plain extension, and both passed as arguments.
                        const ext = /^[A-Za-z0-9_+-]{1,16}$/.test(segmentLang ?? "") ? segmentLang : "txt"
                        // A free name: one saved before is kept.
                        Quickshell.execDetached(["bash", "-c",
                            't="$2/code.$3"; i=1; while [ -e "$t" ]; do t="$2/code-$i.$3"; i=$((i+1)); done; '
                            + 'printf "%s\\n" "$1" > "$t" && notify-send "$4" "${5/\\%1/"$t"}" -a Shell',
                            "_", String(segmentContent), FileUtils.trimFileProtocol(Directories.downloads), ext,
                            Translation.tr("Code saved to file"), Translation.tr("Saved to %1")])
                        saveCodeButton.activated = true
                        saveIconTimer.restart()
                    }

                    Timer {
                        id: saveIconTimer
                        interval: 1500
                        repeat: false
                        onTriggered: {
                            saveCodeButton.activated = false
                        }
                    }
                    StyledToolTip {
                        text: Translation.tr("Save to Downloads")
                    }
                }
            }
        }
    }

    RowLayout { // Line numbers and code
        // Follows the message's width: without it the row kept the width it
        // first got, so widening the sidebar left the code at its old width.
        Layout.fillWidth: true
        spacing: codeBlockComponentSpacing

        Rectangle { // Line numbers
            implicitWidth: 40
            implicitHeight: lineNumberColumnLayout.implicitHeight
            Layout.fillHeight: true
            Layout.fillWidth: false
            topLeftRadius: Appearance.rounding.unsharpen
            bottomLeftRadius: codeBlockBackgroundRounding
            topRightRadius: Appearance.rounding.unsharpen
            bottomRightRadius: Appearance.rounding.unsharpen
            color: Appearance.colors.colLayer2

            ColumnLayout {
                id: lineNumberColumnLayout
                anchors {
                    left: parent.left
                    right: parent.right
                    rightMargin: 5
                    top: parent.top
                    topMargin: 6
                }
                spacing: 0
                
                Repeater {
                    // lineCount (no wrapping here): the text was split on every
                    // streamed token just to count lines.
                    model: codeTextArea.lineCount
                    Text {
                        required property int index
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignRight
                        font.family: Appearance.font.family.monospace
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colSubtext
                        horizontalAlignment: Text.AlignRight
                        text: index + 1
                    }
                }
            }
        }

        Rectangle { // Code background
            Layout.fillWidth: true
            topLeftRadius: Appearance.rounding.unsharpen
            bottomLeftRadius: Appearance.rounding.unsharpen
            topRightRadius: Appearance.rounding.unsharpen
            bottomRightRadius: codeBlockBackgroundRounding
            color: Appearance.colors.colLayer2
            implicitHeight: codeColumnLayout.implicitHeight

            ColumnLayout {
                id: codeColumnLayout
                anchors.fill: parent
                spacing: 0
                ScrollView {
                    id: codeScrollView
                    Layout.fillWidth: true
                    // Layout.fillHeight: true
                    // Sized by the layout. `parent.width` here fed the block's
                    // width back into itself, so it never grew; the code's own
                    // width would push the message wider than the panel.
                    implicitWidth: 0
                    implicitHeight: codeTextArea.implicitHeight + 1
                    contentWidth: codeTextArea.width - 1
                    // contentHeight: codeTextArea.contentHeight
                    clip: true
                    // ScrollView takes every wheel event over it (wheelEnabled),
                    // so the chat stopped scrolling under the pointer. The wheel
                    // goes to the chat; codeWheelArea below scrolls sideways.
                    wheelEnabled: false
                    ScrollBar.vertical.policy: ScrollBar.AlwaysOff
                    
                    ScrollBar.horizontal: ScrollBar {
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        anchors.right: parent.right
                        padding: 5
                        policy: ScrollBar.AsNeeded
                        opacity: visualSize == 1 ? 0 : 1
                        visible: opacity > 0

                        Behavior on opacity {
                            NumberAnimation {
                                duration: Appearance.animation.elementMoveFast.duration
                                easing.type: Appearance.animation.elementMoveFast.type
                                easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
                            }
                        }
                        
                        contentItem: Rectangle {
                            implicitHeight: 6
                            radius: Appearance.rounding.small
                            color: Appearance.colors.colLayer2Active
                        }
                    }

                    TextArea { // Code
                        id: codeTextArea
                        Layout.fillWidth: true
                        readOnly: !editing
                        selectByMouse: enableMouseSelection || editing
                        renderType: Text.NativeRendering
                        font.family: Appearance.font.family.monospace
                        font.hintingPreference: Font.PreferNoHinting // Prevent weird bold text
                        font.pixelSize: Appearance.font.pixelSize.small
                        selectedTextColor: Appearance.m3colors.m3onSecondaryContainer
                        selectionColor: Appearance.colors.colSecondaryContainer
                        // wrapMode: TextEdit.Wrap
                        color: messageData.thinking ? Appearance.colors.colSubtext : Appearance.colors.colOnLayer1

                        text: segmentContent
                        // Only while editing: writing it back otherwise breaks the
                        // incoming binding, and a block updated in place (streaming)
                        // would stop following the answer.
                        onTextChanged: {
                            if (root.editing) segmentContent = text
                        }

                        Keys.onPressed: (event) => {
                            if (event.key === Qt.Key_Tab) {
                                // Insert 4 spaces at cursor
                                const cursor = codeTextArea.cursorPosition;
                                codeTextArea.insert(cursor, "    ");
                                codeTextArea.cursorPosition = cursor + 4;
                                event.accepted = true;
                            } else if ((event.key === Qt.Key_C) && event.modifiers == Qt.ControlModifier) {
                                codeTextArea.copy();
                                event.accepted = true;
                            }
                        }

                        SyntaxHighlighter {
                            id: highlighter
                            textEdit: codeTextArea
                            repository: Repository
                            definition: Repository.definitionForName(root.displayLang || "plaintext")
                            theme: Appearance.syntaxHighlightingTheme
                        }
                    }
                }
            }

            // A TextEdit in a Flickable only draws the part of its text inside
            // the viewport, and redraws when the view scrolls but not when it
            // grows: widening the panel (Ctrl+O) left the code cut at its old
            // width. Nudging the scroll position redraws what is now visible
            // (and keeps it within the new limit).
            Connections {
                target: codeScrollView.contentItem
                function onWidthChanged() {
                    const flick = codeScrollView.contentItem;
                    const x = Math.min(flick.contentX, Math.max(0, flick.contentWidth - flick.width));
                    flick.contentX = x + 1;
                    flick.contentX = x;
                }
            }

            // Wheel over the code: sideways (a horizontal swipe or Shift+wheel)
            // scrolls the code when it overflows; anything else goes on to the
            // chat list. No buttons: selection and the scroll bar work as before.
            MouseArea {
                id: codeWheelArea
                anchors.fill: parent
                acceptedButtons: Qt.NoButton
                onWheel: (event) => {
                    const flick = codeScrollView.contentItem;
                    const maxX = flick.contentWidth - flick.width;
                    const ad = event.angleDelta;
                    const pd = event.pixelDelta;
                    const sideways = Math.abs(ad.x) > Math.abs(ad.y);
                    const shifted = (event.modifiers & Qt.ShiftModifier) && ad.y !== 0;
                    if (maxX <= 0 || !(sideways || shifted)) {
                        event.accepted = false;
                        return;
                    }
                    const pixels = sideways ? pd.x : pd.y;
                    const step = pixels !== 0 ? pixels : (sideways ? ad.x : ad.y) / 120 * 60;
                    flick.contentX = Math.max(0, Math.min(maxX, flick.contentX - step));
                    event.accepted = true;
                }
            }
        }
    }
}