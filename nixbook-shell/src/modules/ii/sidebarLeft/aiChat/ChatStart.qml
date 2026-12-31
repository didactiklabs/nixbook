pragma ComponentBehavior: Bound

import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

/**
 * An empty tab: things to ask in one click, and the last conversations to go
 * on with. With the config assistant chosen, the questions it answers, and a
 * way to DAI.
 */
Item {
    id: root
    property bool configAssistant: false
    signal ask(string text)

    readonly property bool daiThere: Ai.models["claude"] !== undefined && (Config.options?.policies?.ai ?? 1) === 1
    readonly property var starters: root.configAssistant ? [
        { icon: "keyboard", text: Translation.tr("shortcut for the launcher"), say: Translation.trSaid("shortcut for the launcher") },
        { icon: "list", text: Translation.tr("all shortcuts"), say: Translation.trSaid("all shortcuts") },
        { icon: "vpn_key", text: Translation.tr("is tailscale enabled?"), say: Translation.trSaid("is tailscale enabled?") },
    ] : [
        { icon: "visibility", text: Translation.tr("What's on my screen?"), say: Translation.trSaid("What's on my screen?") },
        { icon: "today", text: Translation.tr("What's on today?"), say: Translation.trSaid("What's on today?") },
        { icon: "notifications", text: Translation.tr("What did I miss?"), say: Translation.trSaid("What did I miss?") },
        { icon: "monitor_heart", text: Translation.tr("How is this computer doing?"), say: Translation.trSaid("How is this computer doing?") },
    ]
    readonly property var recent: Ai.history.filter(c => !Ai.chats.some(chat => chat.chatId === c.id)).slice(0, 3)

    component StartButton: RippleButton {
        id: startButton
        property string symbol
        property string label
        property string aside: ""
        Layout.fillWidth: true
        implicitHeight: Translation.roomFor(38, startLabel.implicitHeight + 16)
        buttonRadius: Appearance.rounding.small
        colBackground: Appearance.colors.colLayer2
        colBackgroundHover: Appearance.colors.colLayer2Hover
        contentItem: RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: 10
            MaterialSymbol {
                text: startButton.symbol
                iconSize: Appearance.font.pixelSize.larger
                color: Appearance.colors.colPrimary
            }
            StyledText {
                id: startLabel
                Layout.fillWidth: true
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: startButton.label
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colOnLayer2
            }
            StyledText {
                visible: startButton.aside.length > 0
                text: startButton.aside
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
        }
    }
    component Heading: StyledText {
        Layout.topMargin: 10
        Layout.leftMargin: 4
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colSubtext
    }

    ColumnLayout {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 6
        spacing: 4

        StyledText {
            Layout.leftMargin: 4
            Layout.bottomMargin: 6
            text: root.configAssistant ? Translation.tr("Config assistant") : Translation.tr("What can I do for you?")
            font.family: Appearance.font.family.title
            font.pixelSize: Appearance.font.pixelSize.huge
            font.variableAxes: Appearance.font.variableAxes.title
            color: Appearance.colors.colOnLayer1
        }
        StyledText {
            visible: root.configAssistant
            Layout.fillWidth: true
            Layout.leftMargin: 4
            Layout.bottomMargin: 6
            wrapMode: Text.Wrap
            text: Translation.tr("Your machine's config: shortcuts, modules, packages, settings. No AI. One question at a time, naming the thing.\n\nEnglish · Français · Deutsch · Tiếng Việt")
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colSubtext
        }
        Repeater {
            model: root.starters
            StartButton {
                required property var modelData
                symbol: modelData.icon
                label: modelData.text
                onClicked: root.ask(modelData.say) // your language's, even while learning Japanese
            }
        }
        StartButton {
            visible: root.configAssistant && root.daiThere
            symbol: "smart_toy"
            label: Translation.tr("Talk with DAI instead")
            onClicked: Ai.setModel("claude", false)
        }
        Heading {
            visible: root.recent.length > 0
            text: Translation.tr("Go on with")
        }
        Repeater {
            model: root.recent
            StartButton {
                required property var modelData
                symbol: "history"
                label: modelData.title
                aside: Translation.locale.toString(new Date(modelData.updated ?? 0),
                    new Date(modelData.updated ?? 0).toDateString() === new Date().toDateString() ? (Config.options?.time?.format ?? "hh:mm") : "d MMM")
                onClicked: Ai.openChat(modelData.id)
            }
        }
    }
}
