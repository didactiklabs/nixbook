pragma ComponentBehavior: Bound

import qs.modules.common
import qs.services
import QtQuick
import QtQuick.Layouts
import Quickshell

/**
 * What you wrote to DAI while it answers (AiChatSession.queue): each goes
 * once the answer is done. Send now stops the answer for it, a click on the
 * text takes it back into the field, the cross drops it. In the side panel
 * and in DAI's bubble, each in its own colours.
 */
ColumnLayout {
    id: root
    property var chat: null
    property color fg: Appearance.colors.colOnLayer2
    property color accent: Appearance.colors.colPrimary
    property string fontFamily: Appearance.font.family.main
    // Taken back, for the field: its text and file.
    signal edit(string text, string file)

    visible: (root.chat?.queue ?? []).length > 0
    spacing: 2

    component QueueButton: MaterialSymbol {
        id: queueButton
        signal clicked()
        property string tip: ""
        iconSize: Appearance.font.pixelSize.larger
        color: root.fg
        opacity: queueMouse.containsMouse ? 1 : 0.65
        MouseArea {
            id: queueMouse
            anchors.fill: parent
            anchors.margins: -4
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: queueButton.clicked()
        }
        StyledToolTip {
            text: queueButton.tip
            extraVisibleCondition: queueMouse.containsMouse
        }
    }

    Repeater {
        model: ScriptModel {
            values: root.chat?.queue ?? []
            objectProp: "id"
        }
        RowLayout {
            id: row
            required property var modelData
            Layout.fillWidth: true
            Layout.leftMargin: 4
            Layout.rightMargin: 4
            spacing: 8
            MaterialSymbol {
                text: row.modelData.file.length > 0 ? "attach_file" : "schedule_send"
                iconSize: Appearance.font.pixelSize.normal
                color: root.accent
            }
            StyledText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                maximumLineCount: 1
                textFormat: Text.PlainText
                text: row.modelData.text.replace(/\s+/g, " ")
                font.family: root.fontFamily
                font.pixelSize: Appearance.font.pixelSize.small
                color: root.fg
                opacity: 0.85
                MouseArea {
                    id: textMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const item = root.chat?.unqueue(row.modelData.id);
                        if (item) root.edit(item.text, item.file);
                    }
                }
                StyledToolTip {
                    text: Translation.tr("Sent once DAI is done. Click to edit")
                    extraVisibleCondition: textMouse.containsMouse
                }
            }
            QueueButton {
                text: "bolt"
                tip: Translation.tr("Send now: what DAI is doing stops")
                onClicked: root.chat?.sendQueuedNow(row.modelData.id)
            }
            QueueButton {
                text: "close"
                tip: Translation.tr("Don't send it")
                onClicked: root.chat?.unqueue(row.modelData.id)
            }
        }
    }
}
