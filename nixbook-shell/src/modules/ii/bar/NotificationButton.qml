import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// The bell: opens the right panel on its notifications (again: closes it;
// a pinned panel just shows them), right click: the Do not disturb menu
// under it (for how long, or off). The unread count on it (bar.indicators.notifications.showUnreadCount).
RippleButton {
    id: root
    property bool vertical: Config.options.bar.vertical
    property bool isMaterial: Config.options.bar.cornerStyle === 3
    readonly property bool onNotifications: (Persistent.states.sidebar?.tab ?? "") === "notifications"

    implicitWidth: 32
    implicitHeight: 32

    buttonRadius: Appearance.rounding.full
    colBackground: isMaterial ? Appearance.colors.colPrimaryContainer : "transparent"
    colBackgroundHover: isMaterial ? Appearance.colors.colPrimaryContainerHover : Appearance.colors.colLayer1Hover
    colRipple: Appearance.colors.colLayer1Active
    colBackgroundToggled: Appearance.colors.colSecondaryContainer
    colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
    colRippleToggled: Appearance.colors.colSecondaryContainerActive
    toggled: GlobalStates.sidebarRightOpen

    // For the hover card (StyledPopup reads containsMouse).
    HoverHandler { id: hover }
    readonly property bool containsMouse: hover.hovered

    onClicked: {
        // Already on the notifications: closes the panel (a pinned one stays).
        if (GlobalStates.sidebarRightOpen && root.onNotifications && GlobalStates.sidebarRightDialogShown === "") {
            if (!GlobalStates.sidebarRightPinned) GlobalStates.sidebarRightOpen = false;
            return;
        }
        Persistent.states.sidebar.tab = "notifications";
        if (GlobalStates.sidebarRightDialogShown !== "") GlobalStates.sidebarRightDialog = "none";
        GlobalStates.sidebarRightOpen = true;
    }
    altAction: () => {
        root.dndMenuOpen = !root.dndMenuOpen;
    }

    // The Do not disturb menu: stays while the pointer is on the bell or on
    // it, closes a moment after it left, or once a choice was made.
    property bool dndMenuOpen: false
    readonly property bool cursorNear: root.containsMouse || dndMenu.hovered
    onCursorNearChanged: {
        if (cursorNear) dndMenuCloseTimer.stop();
        else if (dndMenuOpen) dndMenuCloseTimer.restart();
    }
    Timer {
        id: dndMenuCloseTimer
        interval: 700
        onTriggered: if (!root.cursorNear) root.dndMenuOpen = false
    }

    StyledPopup {
        id: dndMenu
        hoverTarget: root
        hoverMargin: 10
        hoverCue: false
        active: root.dndMenuOpen
        ColumnLayout {
            spacing: 8
            StyledText {
                text: Translation.tr("Do not disturb")
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnSurface
            }
            StyledText {
                Layout.fillWidth: true
                Layout.preferredWidth: 250
                text: Notifications.dndStatusText()
                wrapMode: Text.Wrap
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
            DndChoices {
                Layout.fillWidth: true
                onChosen: root.dndMenuOpen = false
            }
            RippleButtonWithIcon {
                Layout.fillWidth: true
                visible: Notifications.silent
                materialIcon: "notifications_active"
                mainText: Translation.tr("Turn off")
                onClicked: {
                    Notifications.silent = false;
                    root.dndMenuOpen = false;
                }
            }
        }
    }

    NotificationUnreadCount {
        anchors.centerIn: parent
    }

    // Its texts are filled only while it shows (SystemIcons' IconHint).
    StyledPopup {
        id: bellHint
        hoverTarget: root
        active: root.containsMouse && !root.dndMenuOpen && Config.options.bar.tooltips.enable
        ColumnLayout {
            spacing: 2
            StyledText {
                text: !bellHint.active ? "" : Notifications.silent
                    ? (Notifications.silentUntil > 0 ? Translation.tr("Do not disturb until %1").arg(Notifications.silentEndText())
                        : Translation.tr("Do not disturb"))
                    : Notifications.unread > 0 ? Translation.tr("%1 unread notification(s)").arg(Notifications.unread)
                    : Translation.tr("Notifications")
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnSurface
            }
            StyledText {
                text: Notifications.silent
                    ? Translation.tr("Click: the right panel · right click: Do not disturb off or for…")
                    : Translation.tr("Click: the right panel · right click: Do not disturb for…")
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.italic: true
                color: Appearance.colors.colSubtext
            }
        }
    }
}
