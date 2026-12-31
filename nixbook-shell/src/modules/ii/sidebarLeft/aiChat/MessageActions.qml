import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick

/**
 * What can be done with a message of the chat: over its corner while the
 * pointer is on it (AiMessage.qml), in its header in the Persona style.
 */
ButtonGroup {
    id: root
    // The message (AiMessage.qml).
    required property var host
    spacing: 2

    AiMessageControlButton {
        id: regenButton
        buttonIcon: "refresh"
        visible: root.host.messageData?.role === 'assistant'

        onClicked: {
            Ai.regenerate(root.host.messageIndex)
        }

        StyledToolTip {
            text: Translation.tr("Regenerate")
        }
    }

    AiMessageControlButton {
        id: copyButton
        buttonIcon: activated ? "inventory" : "content_copy"

        onClicked: {
            // The words alone, not what it thought and did.
            Clipboard.copy((root.host.messageData?.content ?? "").replace(/<think>[\s\S]*?(<\/think>|$)/g, "").trim())
            copyButton.activated = true
            copyIconTimer.restart()
        }

        Timer {
            id: copyIconTimer
            interval: 1500
            repeat: false
            onTriggered: {
                copyButton.activated = false
            }
        }

        StyledToolTip {
            text: Translation.tr("Copy")
        }
    }
    AiMessageControlButton {
        id: editButton
        activated: root.host.editing
        enabled: root.host.messageData?.done ?? false
        buttonIcon: "edit"
        onClicked: {
            if (root.host.editing) root.host.saveMessage() // ends the editing
            else root.host.editing = true
        }
        StyledToolTip {
            text: root.host.editing ? Translation.tr("Save") : Translation.tr("Edit")
        }
    }
    AiMessageControlButton {
        id: toggleMarkdownButton
        activated: !root.host.renderMarkdown
        buttonIcon: "code"
        onClicked: {
            root.host.renderMarkdown = !root.host.renderMarkdown
        }
        StyledToolTip {
            text: Translation.tr("View Markdown source")
        }
    }
    AiMessageControlButton {
        id: deleteButton
        buttonIcon: "close"
        onClicked: {
            Ai.removeMessage(root.host.messageIndex)
        }
        StyledToolTip {
            text: Translation.tr("Delete")
        }
    }
}
