import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

/**
 * The chat's tabs (Ai.chats), each a conversation answering on its own: a
 * spinner while it works, a dot when it answered unseen. Ctrl+T opens one, Ctrl+W closes it (its conversation stays
 * in the history), Ctrl+Tab and Ctrl+Shift+Tab go through them; middle
 * click closes one.
 */
RowLayout {
    id: root
    spacing: 4
    property bool historyOpen: false
    signal historyRequested()
    signal freshRequested()

    ListView {
        id: tabList
        Layout.fillWidth: true
        implicitHeight: 32
        orientation: ListView.Horizontal
        spacing: 4
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: Ai.chats
        currentIndex: Ai.currentIndex
        onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)

        delegate: RippleButton {
            id: tab
            required property var modelData
            required property int index
            readonly property bool current: index === Ai.currentIndex
            implicitHeight: 32
            implicitWidth: Math.min(170, tabRow.implicitWidth + 20)
            buttonRadius: Appearance.rounding.full
            toggled: current
            colBackground: Appearance.colors.colLayer2
            colBackgroundHover: Appearance.colors.colLayer2Hover
            colBackgroundToggled: Appearance.colors.colSecondaryContainer
            colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
            colRippleToggled: Appearance.colors.colSecondaryContainerActive
            onClicked: Ai.currentIndex = index
            middleClickAction: () => Ai.closeChat(index)
            readonly property color fg: current ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer2

            contentItem: RowLayout {
                id: tabRow
                anchors {
                    left: parent.left
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                    leftMargin: 10
                    rightMargin: 4
                }
                spacing: 4

                MaterialLoadingIndicator {
                    visible: tab.modelData.responding
                    implicitSize: 16
                    loading: visible
                }
                // A background job runs in it.
                MaterialSymbol {
                    visible: tab.modelData.jobs.length > 0 && !tab.modelData.responding
                    text: "hourglass_top"
                    iconSize: Appearance.font.pixelSize.normal
                    color: Appearance.colors.colSubtext
                }
                Rectangle {
                    visible: tab.modelData.unread && !tab.modelData.responding
                    implicitWidth: 7
                    implicitHeight: 7
                    radius: 4
                    color: Appearance.colors.colPrimary
                }
                StyledText {
                    Layout.fillWidth: true
                    Layout.maximumWidth: 110
                    text: tab.modelData.title
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: tab.fg
                }
                RippleButton {
                    visible: Ai.chats.length > 1 && (tab.current || tab.hovered)
                    implicitWidth: 22
                    implicitHeight: 22
                    buttonRadius: Appearance.rounding.full
                    colBackground: "transparent"
                    colBackgroundHover: Appearance.colors.colLayer2Active
                    onClicked: Ai.closeChat(tab.index)
                    contentItem: MaterialSymbol {
                        anchors.centerIn: parent
                        horizontalAlignment: Text.AlignHCenter
                        text: "close"
                        iconSize: Appearance.font.pixelSize.normal
                        color: tab.fg
                    }
                    StyledToolTip {
                        text: Translation.tr("Close (Ctrl+W): it stays in the history")
                    }
                }
            }

            StyledToolTip {
                text: tab.modelData.title
            }
        }
    }

    component BarButton: RippleButton {
        id: barButton
        colBackgroundToggled: Appearance.colors.colSecondaryContainer
        colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
        property string symbol
        property string hint
        implicitWidth: 32
        implicitHeight: 32
        buttonRadius: Appearance.rounding.full
        colBackground: "transparent"
        colBackgroundHover: Appearance.colors.colLayer2Hover
        contentItem: MaterialSymbol {
            anchors.centerIn: parent
            horizontalAlignment: Text.AlignHCenter
            text: barButton.symbol
            iconSize: Appearance.font.pixelSize.larger
            color: barButton.enabled ? Appearance.colors.colOnLayer1 : Appearance.colors.colOnLayer2Disabled
        }
        StyledToolTip {
            text: barButton.hint
        }
    }
    BarButton {
        symbol: "history"
        hint: Translation.tr("Conversations (Ctrl+H)")
        toggled: root.historyOpen
        onClicked: root.historyRequested()
    }
    BarButton {
        visible: Ai.messageIDs.length > 0
        symbol: "edit_square"
        hint: Translation.tr("New conversation (Ctrl+Shift+O): the current one stays in the history")
        onClicked: root.freshRequested()
    }
    BarButton {
        enabled: Ai.chats.length < Ai.maxChats
        symbol: "add"
        hint: Translation.tr("New tab (Ctrl+T): chats run side by side")
        onClicked: Ai.newChat()
    }
}
