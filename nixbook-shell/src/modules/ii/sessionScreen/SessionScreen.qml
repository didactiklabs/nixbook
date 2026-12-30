import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: root

    // WM.focusedMonitor is the niri backend's focused output (`NiriBackend` is
    // a component instantiated as WM.backend, not a singleton, so
    // `NiriBackend.focusedMonitor` would always be undefined).
    property string focusedScreenName: WM.focusedMonitor?.name ?? ""

    property var focusedScreen: Quickshell.screens.find(s => s.name === root.focusedScreenName)
        ?? Quickshell.screens[0]

    // The session menu is built once on first open and then only shown or
    // hidden - the layer surface still unmaps when hidden, so the compositor
    // behaviour (including its map animation and exclusive keyboard focus)
    // is unchanged, but reopening no longer rebuilds the whole menu.
    property bool sessionEverOpened: false
    Connections {
        target: GlobalStates
        function onSessionOpenChanged() {
            if (GlobalStates.sessionOpen) {
                root.sessionEverOpened = true;
                SessionWarnings.refresh();
            } else if (sessionLoader.item) {
                sessionLoader.item.subtitle = "";
            }
        }
        function onScreenLockedChanged() {
            if (GlobalStates.screenLocked) {
                GlobalStates.sessionOpen = false;
            }
        }
    }

    Loader {
        id: sessionLoader
        active: root.sessionEverOpened || Preloader.session

        sourceComponent: PanelWindow { // Session menu
            id: sessionRoot
            // Stays mapped once built: hiding a Wayland window destroys its
            // surface and Qt rebuilt the GL context on every open. Closed, it
            // collapses to a transparent 1 px surface with no input region and
            // no keyboard focus; the screen follows focus only when opened.
            readonly property bool shown: GlobalStates.sessionOpen
            visible: true
            Component.onCompleted: sessionRoot.screen = root.focusedScreen
            onShownChanged: if (shown && sessionRoot.screen !== root.focusedScreen) sessionRoot.screen = root.focusedScreen
            mask: shown ? null : noInput
            Region { id: noInput }
            property string subtitle

            function hide() {
                GlobalStates.sessionOpen = false;
            }

            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell:session"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            color: "transparent"
            Rectangle {
                anchors.fill: parent
                color: ColorUtils.transparentize(Appearance.m3colors.m3background, Appearance.m3colors.darkmode ? 0.05 : 0.12)
                opacity: sessionRoot.reveal
            }
            // Opening: the screen dims as the buttons settle; closed at once.
            property real reveal: shown ? 1 : 0
            Behavior on reveal {
                enabled: sessionRoot.shown
                NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
            }

            anchors {
                top: shown
                left: shown
                right: shown
            }

            implicitWidth: shown ? (sessionRoot.screen?.width ?? 1) : 1
            implicitHeight: shown ? (sessionRoot.screen?.height ?? 1) : 1

            MouseArea {
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                id: sessionMouseArea
                anchors.fill: parent
                onClicked: {
                    sessionRoot.hide();
                }
            }

            ColumnLayout { // Content column
                id: contentColumn
                opacity: sessionRoot.shown ? sessionRoot.reveal : (Preloader.prerender ? 0.004 : 0)
                scale: 0.94 + 0.06 * sessionRoot.reveal
                anchors.centerIn: parent
                spacing: 15

                // Each action has a letter: a tap selects its button,
                // holding it (holdTime) runs the action; let go before and
                // nothing happens. Lock and the task manager undo nothing,
                // so their letter runs them at once (instant).
                readonly property int holdTime: 600
                property var holding: null
                property real holdProgress: 0
                readonly property var shortcuts: ({
                    [Qt.Key_L]: sessionLock,
                    [Qt.Key_S]: sessionSleep,
                    [Qt.Key_X]: sessionLogout,
                    [Qt.Key_T]: sessionTaskManager,
                    [Qt.Key_P]: sessionShutdown,
                    [Qt.Key_R]: sessionReboot,
                    [Qt.Key_F]: sessionFirmwareReboot
                })
                readonly property var instant: [sessionLock, sessionTaskManager]
                function stopHold() {
                    holdAnim.stop();
                    contentColumn.holding = null;
                    contentColumn.holdProgress = 0;
                }
                NumberAnimation {
                    id: holdAnim
                    target: contentColumn
                    property: "holdProgress"
                    from: 0
                    to: 1
                    duration: contentColumn.holdTime
                    onFinished: {
                        const b = contentColumn.holding;
                        contentColumn.stopHold();
                        if (b && sessionRoot.shown) b.clicked();
                    }
                }
                Connections {
                    target: sessionRoot
                    function onShownChanged() { contentColumn.stopHold(); }
                }

                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Escape) {
                        sessionRoot.hide();
                        return;
                    }
                    const b = contentColumn.shortcuts[event.key];
                    if (!b || (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) return;
                    event.accepted = true;
                    if (event.isAutoRepeat || contentColumn.holding === b) return;
                    if (contentColumn.instant.indexOf(b) >= 0) {
                        contentColumn.stopHold();
                        b.clicked();
                        return;
                    }
                    b.forceActiveFocus();
                    contentColumn.holding = b;
                    holdAnim.restart();
                }
                Keys.onReleased: event => {
                    if (event.isAutoRepeat || !contentColumn.shortcuts[event.key]) return;
                    event.accepted = true;
                    if (contentColumn.holding === contentColumn.shortcuts[event.key]) contentColumn.stopHold();
                }

                ColumnLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 0
                    StyledText {
                        // Title
                        Layout.alignment: Qt.AlignHCenter
                        horizontalAlignment: Text.AlignHCenter
                        font {
                            family: Appearance.font.family.title
                            pixelSize: Appearance.font.pixelSize.title
                            variableAxes: Appearance.font.variableAxes.title
                        }
                        text: Translation.tr("Session")
                    }

                    StyledText {
                        // Small instruction
                        Layout.alignment: Qt.AlignHCenter
                        horizontalAlignment: Text.AlignHCenter
                        font.pixelSize: Appearance.font.pixelSize.normal
                        text: Translation.tr("Hold a letter, or arrow keys and Enter\nEsc or click anywhere to cancel")
                    }
                }

                GridLayout {
                    columns: 4
                    columnSpacing: 15
                    rowSpacing: 15

                    SessionActionButton {
                        id: sessionLock
                        shortcut: "L"
                        holdProgress: contentColumn.holding === sessionLock ? contentColumn.holdProgress : 0
                        focus: sessionRoot.shown
                        buttonIcon: "lock"
                        buttonText: Translation.tr("Lock")
                        onClicked: {
                            Session.lock();
                            sessionRoot.hide();
                        }
                        onFocusChanged: {
                            if (focus)
                                sessionRoot.subtitle = buttonText;
                        }
                        KeyNavigation.right: sessionSleep
                        KeyNavigation.down: sessionShutdown
                    }
                    SessionActionButton {
                        id: sessionSleep
                        shortcut: "S"
                        holdProgress: contentColumn.holding === sessionSleep ? contentColumn.holdProgress : 0
                        buttonIcon: "dark_mode"
                        buttonText: Translation.tr("Sleep")
                        onClicked: {
                            Session.suspend();
                            sessionRoot.hide();
                        }
                        onFocusChanged: {
                            if (focus)
                                sessionRoot.subtitle = buttonText;
                        }
                        KeyNavigation.left: sessionLock
                        KeyNavigation.right: sessionLogout
                        KeyNavigation.down: sessionReboot
                    }
                    SessionActionButton {
                        id: sessionLogout
                        shortcut: "X"
                        holdProgress: contentColumn.holding === sessionLogout ? contentColumn.holdProgress : 0
                        buttonIcon: "logout"
                        buttonText: Translation.tr("Logout")
                        onClicked: {
                            Session.logout();
                            sessionRoot.hide();
                        }
                        onFocusChanged: {
                            if (focus)
                                sessionRoot.subtitle = buttonText;
                        }
                        KeyNavigation.left: sessionSleep
                        KeyNavigation.right: sessionTaskManager
                        KeyNavigation.down: sessionFirmwareReboot
                    }
                    SessionActionButton {
                        id: sessionTaskManager
                        shortcut: "T"
                        holdProgress: contentColumn.holding === sessionTaskManager ? contentColumn.holdProgress : 0
                        buttonIcon: "browse_activity"
                        buttonText: Translation.tr("Task Manager")
                        onClicked: {
                            Session.launchTaskManager();
                            sessionRoot.hide();
                        }
                        onFocusChanged: {
                            if (focus)
                                sessionRoot.subtitle = buttonText;
                        }
                        KeyNavigation.left: sessionLogout
                        KeyNavigation.down: sessionFirmwareReboot
                    }

                    SessionActionButton {
                        id: sessionShutdown
                        shortcut: "P"
                        holdProgress: contentColumn.holding === sessionShutdown ? contentColumn.holdProgress : 0
                        buttonIcon: "power_settings_new"
                        buttonText: Translation.tr("Shutdown")
                        onClicked: {
                            Session.poweroff();
                            sessionRoot.hide();
                        }
                        onFocusChanged: {
                            if (focus)
                                sessionRoot.subtitle = buttonText;
                        }
                        KeyNavigation.right: sessionReboot
                        KeyNavigation.up: sessionLock
                    }
                    SessionActionButton {
                        id: sessionReboot
                        shortcut: "R"
                        holdProgress: contentColumn.holding === sessionReboot ? contentColumn.holdProgress : 0
                        buttonIcon: "restart_alt"
                        buttonText: Translation.tr("Reboot")
                        onClicked: {
                            Session.reboot();
                            sessionRoot.hide();
                        }
                        onFocusChanged: {
                            if (focus)
                                sessionRoot.subtitle = buttonText;
                        }
                        KeyNavigation.left: sessionShutdown
                        KeyNavigation.right: sessionFirmwareReboot
                        KeyNavigation.up: sessionSleep
                    }
                    SessionActionButton {
                        id: sessionFirmwareReboot
                        shortcut: "F"
                        holdProgress: contentColumn.holding === sessionFirmwareReboot ? contentColumn.holdProgress : 0
                        buttonIcon: "settings_applications"
                        buttonText: Translation.tr("Reboot to firmware settings")
                        onClicked: {
                            Session.rebootToFirmware();
                            sessionRoot.hide();
                        }
                        onFocusChanged: {
                            if (focus)
                                sessionRoot.subtitle = buttonText;
                        }
                        KeyNavigation.up: sessionLogout
                        KeyNavigation.left: sessionReboot
                    }
                }

                DescriptionLabel {
                    Layout.alignment: Qt.AlignHCenter
                    text: sessionRoot.subtitle
                }
            }

            ColumnLayout {
                anchors {
                    top: contentColumn.bottom
                    topMargin: 10
                    horizontalCenter: contentColumn.horizontalCenter
                }
                spacing: 10

                Loader {
                    Layout.alignment: Qt.AlignHCenter
                    active: SessionWarnings.downloadRunning
                    visible: active
                    sourceComponent: DescriptionLabel {
                        text: Translation.tr("There might be a download in progress. Check your Downloads folder.")
                        textColor: Appearance.m3colors.m3onErrorContainer
                        color: Appearance.m3colors.m3errorContainer
                    }
                }

                Loader {
                    Layout.alignment: Qt.AlignHCenter
                    active: SessionWarnings.packageManagerRunning
                    visible: active
                    sourceComponent: DescriptionLabel {
                        text: Translation.tr("Your package manager is running")
                        textColor: Appearance.m3colors.m3onErrorContainer
                        color: Appearance.m3colors.m3errorContainer
                    }
                }
            }
        }
    }

    component DescriptionLabel: Rectangle {
        id: descriptionLabel
        property string text
        property color textColor: Appearance.colors.colOnTooltip
        color: Appearance.colors.colTooltip
        clip: true
        radius: Appearance.rounding.normal
        implicitHeight: descriptionLabelText.implicitHeight + 10 * 2
        implicitWidth: descriptionLabelText.implicitWidth + 15 * 2

        Behavior on implicitWidth {
            animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
        }

        StyledText {
            id: descriptionLabelText
            anchors.centerIn: parent
            color: descriptionLabel.textColor
            text: descriptionLabel.text
        }
    }

    IpcHandler {
        target: "session"

        function toggle(): void {
            GlobalStates.sessionOpen = !GlobalStates.sessionOpen;
        }

        function close(): void {
            GlobalStates.sessionOpen = false;
        }

        function open(): void {
            GlobalStates.sessionOpen = true;
        }
    }
}
