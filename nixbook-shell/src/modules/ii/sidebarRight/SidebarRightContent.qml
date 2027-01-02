import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import Quickshell.Services.Mpris
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Io
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Widgets

import qs.modules.ii.sidebarRight.quickToggles
import qs.modules.ii.sidebarRight.quickToggles.classicStyle
import qs.modules.ii.sidebarRight.bluetoothDevices
import qs.modules.ii.sidebarRight.nightLight
import qs.modules.ii.sidebarRight.notifications
import qs.modules.ii.sidebarRight.volumeMixer
import qs.modules.ii.sidebarRight.wifiNetworks
import qs.modules.ii.sidebarRight.iconPicker

Item {
    id: root
    property int sidebarWidth: Appearance.sizes.sidebarWidth
    property int sidebarPadding: 10
    property bool showAudioOutputDialog: false
    property bool showAudioInputDialog: false
    property bool showBluetoothDialog: false
    property bool showNightLightDialog: false
    property bool showDndDialog: false
    property bool showVpnDialog: false
    property bool showPhoneDialog: false
    property bool showUpdatesDialog: false
    property bool showWifiDialog: false
    property bool editMode: false
    property bool showIconPickerDialog: false

    readonly property bool sidebarOpen: GlobalStates.sidebarRightOpen
    // The toggles and the sliders are the first page's: the others have the
    // whole height, until the controls are called there (Ctrl+Down), for as
    // long as that page is shown.
    property bool controlsCalled: false
    readonly property bool controlsShown: tabs.onFirstPage || root.controlsCalled || root.editMode
    // On the first page, one row of toggles and no sliders.
    readonly property bool folded: Persistent.states.sidebar.controlsFolded && tabs.onFirstPage && !root.editMode
    function fold(on) {
        root.editMode = false;
        if (tabs.onFirstPage) Persistent.states.sidebar.controlsFolded = on;
        else root.controlsCalled = !on;
    }
    // The panel's keys (SidebarRight.qml). True: taken.
    function key(event): bool {
        const ctrl = (event.modifiers & ~(Qt.KeypadModifier | Qt.ShiftModifier)) === Qt.ControlModifier;
        if (event.key === Qt.Key_Escape && root.editMode) root.editMode = false;
        else if (ctrl && event.key === Qt.Key_Tab) tabs.cycle(1);
        else if (ctrl && event.key === Qt.Key_Backtab) tabs.cycle(-1);
        else if (ctrl && event.key === Qt.Key_Up) root.fold(true);
        else if (ctrl && event.key === Qt.Key_Down) root.fold(false);
        else return false;
        return true;
    }

    readonly property MprisPlayer activePlayer: MprisController.activePlayer
    Connections {
        target: GlobalStates
        function onRequestBluetoothDialog() {
            if (!BluetoothStatus.available) return;
            root.showBluetoothDialog = true;
            GlobalStates.sidebarRightOpen = true;
        }

        function onSidebarRightOpenChanged() {
            if (!GlobalStates.sidebarRightOpen) {
                root.showWifiDialog = false;
                root.showBluetoothDialog = false;
                root.showAudioOutputDialog = false;
                root.showAudioInputDialog = false;
                root.showDndDialog = false;
                root.showVpnDialog = false;
                root.showPhoneDialog = false;
                root.showUpdatesDialog = false;
                root.editMode = false;
            }
        }
        function onSidebarRightDialogChanged() { root.applyRequestedDialog() }
    }
    // A dialog asked for from outside (the bar's icons: GlobalStates.toggleSidebarRightDialog).
    // Where the next dialog grows from: what was clicked, a tile here (the
    // pointer) or an icon of the bar above.
    HoverHandler { id: pointer }
    property real dialogFrom: -1
    function dialogOrigin() {
        const from = root.dialogFrom;
        root.dialogFrom = -1;
        if (from >= 0) return Qt.point(Math.max(20, Math.min(root.width - 20, root.width - from)), 0);
        return pointer.hovered ? Qt.point(pointer.point.position.x, pointer.point.position.y) : Qt.point(root.width / 2, 0);
    }
    function applyRequestedDialog() {
        const name = GlobalStates.sidebarRightDialog;
        if (name === "") return;
        root.dialogFrom = GlobalStates.sidebarRightDialogFrom;
        GlobalStates.sidebarRightDialog = "";
        root.showWifiDialog = name === "wifi";
        root.showBluetoothDialog = name === "bluetooth" && BluetoothStatus.available;
        root.showAudioOutputDialog = name === "audioOutput";
        root.showAudioInputDialog = name === "audioInput";
        root.showDndDialog = name === "dnd";
        root.showVpnDialog = name === "vpn";
        root.showPhoneDialog = name === "phone";
        root.showUpdatesDialog = name === "updates";
    }
    Component.onCompleted: root.applyRequestedDialog()
    Binding {
        target: GlobalStates
        property: "sidebarRightDialogShown"
        value: root.showWifiDialog ? "wifi" : root.showBluetoothDialog ? "bluetooth"
            : root.showAudioOutputDialog ? "audioOutput" : root.showAudioInputDialog ? "audioInput"
            : root.showDndDialog ? "dnd" : root.showVpnDialog ? "vpn"
            : root.showPhoneDialog ? "phone" : root.showUpdatesDialog ? "updates" : ""
    }

    Process {
        id: fileChooser
        command: ["nixbook-pick-file", "--getopenfilename", Quickshell.env("HOME") + "/Pictures", "image/png image/jpg image/jpeg image/webp"]
        
        stdout: StdioCollector {
            id: fileChooserOutput
        }
        
        onExited: (code) => {
            if (code === 0) {
                const path = fileChooserOutput.text.trim()
                if (path !== "") {
                    Config.options.sidebar.bannerImage = path
                }
            }
        }
    }

    implicitHeight: sidebarRightBackground.implicitHeight
    implicitWidth: sidebarRightBackground.implicitWidth

    StyledRectangularShadow {
        target: sidebarRightBackground
        visible: !Persona.shapes && !Cyberpunk.frames // the theme frames draw their own
    }
    Rectangle {
        id: sidebarRightBackground

        anchors.fill: parent
        implicitHeight: parent.height - Appearance.sizes.gapsOut * 2
        implicitWidth: sidebarWidth - Appearance.sizes.gapsOut * 2
        // Persona style: the slanted comic-panel frame (same as the popups)
        // replaces the rounded body.
        color: Persona.shapes || Cyberpunk.frames ? "transparent" : Appearance.colors.colLayer0
        border.width: Persona.shapes || Cyberpunk.frames ? 0 : 1
        border.color: ColorUtils.transparentize(Appearance.colors.colLayer0Border, 0.8)
        radius: Appearance.rounding.screenRounding - Appearance.sizes.gapsOut + 5

        // Cyberpunk theme: the HUD frame (cut corners)
        CyberpunkFrame {
            visible: Cyberpunk.frames
            anchors.fill: parent
            z: -1
            color: Appearance.colors.colLayer0
        }

        PersonaFrame {
            visible: Persona.shapes
            anchors.fill: parent
            z: -1
            color: Appearance.colors.colLayer0
        }
        // Background art without the frame (shapes off, art on)
        PersonaTexture {
            visible: Persona.halftone && !Persona.shapes
            anchors.fill: parent
            anchors.margins: parent.border.width
        }
        // Chiikawa theme: a wash of its colour, the character in the corner
        ChiikawaDecor {
            anchors.fill: parent
            anchors.margins: parent.border.width
        }
        // Ghibli theme: a wash of its colour, the spirit in the corner
        GhibliDecor {
            anchors.fill: parent
            anchors.margins: parent.border.width
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: sidebarPadding
            spacing: sidebarPadding

            SidebarHeader {
                Layout.fillWidth: true
            }

            SidebarTabs {
                id: tabs
                Layout.fillWidth: true
                Layout.fillHeight: true
                onShownTypeChanged: root.controlsCalled = false

                // Under the tabs, which so never move from a page to another.
                between: [ColumnLayout {
                    Layout.fillWidth: true
                    spacing: root.sidebarPadding
                    visible: root.controlsShown

                    LoaderedQuickPanelImplementation {
                        styleName: "classic"
                        sourceComponent: ClassicQuickPanel {}
                    }

                    LoaderedQuickPanelImplementation {
                        styleName: "android"
                        sourceComponent: AndroidQuickPanel {
                            editMode: root.editMode
                            folded: root.folded
                        }
                    }

                    Loader {
                        id: slidersLoader
                        Layout.fillWidth: true
                        visible: active
                        active: {
                            if (root.folded) return false
                            const configQuickSliders = Config.options.sidebar.quickSliders
                            if (!configQuickSliders.enable) return false
                            if (!configQuickSliders.showMic && !configQuickSliders.showVolume && !configQuickSliders.showBrightness) return false;
                            return true;
                        }
                        sourceComponent: QuickSliders {}
                    }

                    // Folds and unfolds what is above it.
                    Item {
                        id: foldHandle
                        Layout.fillWidth: true
                        Layout.topMargin: -6
                        Layout.bottomMargin: -6
                        implicitHeight: 16
                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: root.folded ? "keyboard_arrow_down" : "keyboard_arrow_up"
                            iconSize: 20
                            color: foldMouse.containsMouse ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                        }
                        MouseArea {
                            id: foldMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.fold(!root.folded)
                        }
                        StyledToolTip {
                            text: root.folded ? Translation.tr("Show all the controls (Ctrl+Down)") : Translation.tr("More room for the page (Ctrl+Up)")
                            extraVisibleCondition: foldMouse.containsMouse
                        }
                    }
                },

                MediaSourceSelector {
                    Layout.fillWidth: true
                    visible: shouldShow && root.activePlayer !== null && Config.options.sidebar.mediaPlayer
                    // Still: a pulse kept the whole panel redrawing while music played.
                    pulse: false
                },

                Loader {
                    // Built on first open, then kept (its timers/visualizer idle
                    // while the sidebar is hidden) instead of rebuilt on every open.
                    property bool builtOnce: false
                    onActiveChanged: if (active) builtOnce = true
                    active: root.activePlayer !== null && Config.options.sidebar.mediaPlayer
                        && (GlobalStates.sidebarRightOpen || builtOnce)
                    visible: active
                    Layout.fillWidth: true
                    Layout.topMargin: -10
                    Layout.bottomMargin: -10
                    Layout.leftMargin: -10
                    Layout.rightMargin: -10
                    sourceComponent: Player {
                        id: sidebarPlayer
                        player: root.activePlayer
                        // No visualizer here: it kept cava running and the
                        // whole panel (tabs included) redrawing at 30 fps while
                        // music played. The media popup keeps it.
                        visualizer: false
                        // Low, so the tabs under it keep their room (it was
                        // 160); the lyrics view needs the taller card.
                        compact: true
                        implicitHeight: showLyrics ? 160 : 118
                        radius: Appearance.rounding.normal
                    }
                }]
            }
        }
    }

    ToggleDialog {
        shownPropertyString: "showAudioOutputDialog"
        dialog: VolumeDialog {
            isSink: true
        }
    }

    ToggleDialog {
        shownPropertyString: "showAudioInputDialog"
        dialog: VolumeDialog {
            isSink: false
        }
    }

    ToggleDialog {
        shownPropertyString: "showBluetoothDialog"
        dialog: BluetoothDialog {}
        onShownChanged: BluetoothStatus.discoveryWanted = shown
    }

    ToggleDialog {
        shownPropertyString: "showNightLightDialog"
        dialog: NightLightDialog {}
    }

    ToggleDialog {
        shownPropertyString: "showDndDialog"
        dialog: DndDialog {}
    }

    ToggleDialog {
        shownPropertyString: "showVpnDialog"
        dialog: ControlsDialog {
            title: Translation.tr("VPN")
            VpnControls {
                Layout.fillWidth: true
                heading: false
                Component.onCompleted: {
                    VpnState.panelOpened();
                    VpnState.refreshLists(false);
                }
                Component.onDestruction: VpnState.panelClosed()
            }
        }
    }

    ToggleDialog {
        shownPropertyString: "showPhoneDialog"
        dialog: ControlsDialog {
            title: Translation.tr("Phone")
            PhoneControls {
                Layout.fillWidth: true
                heading: false
                Component.onCompleted: KdeConnect.refresh()
                onLeaving: {
                    root.showPhoneDialog = false;
                    if (!GlobalStates.sidebarRightPinned) GlobalStates.sidebarRightOpen = false;
                }
            }
        }
    }

    ToggleDialog {
        shownPropertyString: "showUpdatesDialog"
        dialog: ControlsDialog {
            title: Translation.tr("Updates")
            UpdateControls {
                Layout.fillWidth: true
            }
        }
    }

    ToggleDialog {
        shownPropertyString: "showWifiDialog"
        dialog: WifiDialog {}
        onShownChanged: {
            if (!shown) return;
            Network.enableWifi();
            Network.rescanWifi();
        }
    }

    ToggleDialog {
        shownPropertyString: "showIconPickerDialog"
        dialog: IconPickerDialog {}
    }

    component ToggleDialog: Loader {
        id: toggleDialogLoader
        required property string shownPropertyString
        property alias dialog: toggleDialogLoader.sourceComponent
        readonly property bool shown: root[shownPropertyString]
        anchors.fill: parent

        // Follows `shown`, whoever changes it: the dialog itself (Done, a click
        // outside), another one asked for from the bar, the panel closing.
        active: false
        Component.onCompleted: if (shown) open()
        onShownChanged: {
            if (shown) open();
            else if (item) {
                item.show = false;
                drop();
            }
        }
        function open() {
            active = true;
            item.origin = root.dialogOrigin();
            item.show = true;
            item.forceActiveFocus();
        }
        // Gone once it has faded out (or can't be seen).
        function drop() {
            if (item && !shown && !item.visible) active = false;
        }
        Connections {
            target: toggleDialogLoader.item
            function onDismiss() { root[toggleDialogLoader.shownPropertyString] = false }
            function onVisibleChanged() { Qt.callLater(toggleDialogLoader.drop) }
        }
    }

    component LoaderedQuickPanelImplementation: Loader {
        id: quickPanelImplLoader
        required property string styleName
        Layout.alignment: item?.Layout.alignment ?? Qt.AlignHCenter
        Layout.fillWidth: item?.Layout.fillWidth ?? false
        visible: active
        active: Config.options.sidebar.quickToggles.style === styleName
        Connections {
            target: quickPanelImplLoader.item
            function onOpenAudioOutputDialog() { root.showAudioOutputDialog = true; }
            function onOpenAudioInputDialog() { root.showAudioInputDialog = true; }
            function onOpenBluetoothDialog() { root.showBluetoothDialog = true; }
            function onOpenNightLightDialog() { root.showNightLightDialog = true; }
            function onOpenWifiDialog() { root.showWifiDialog = true; }
            function onOpenDndDialog() { root.showDndDialog = true; }
        }
    }

    // Who and how long up, with the system buttons. With the banner on, the
    // wallpaper (or the chosen image) runs behind it: while editing, click to
    // choose an image, right click to go back to the wallpaper (a stray click
    // used to close the panel and open a file dialog).
    component SidebarHeader: Item {
        id: header
        readonly property bool banner: Config.options.sidebar.banner
        implicitHeight: 64

        ClippingRectangle {
            anchors.fill: parent
            visible: header.banner
            radius: Appearance.rounding.normal
            color: Appearance.colors.colLayer1

            StyledImage {
                anchors.fill: parent
                fillMode: Image.PreserveAspectCrop
                source: Config.options.sidebar.bannerImage !== ""
                    ? Config.options.sidebar.bannerImage
                    : Wallpapers.isVideo(Config.options.background.wallpaperPath)
                        ? Config.options.background.thumbnailPath
                        : Config.options.background.wallpaperPath
                cache: false
                antialiasing: true
                sourceSize.width: width * 2
            }
            // Keeps the text and buttons readable over any picture.
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: ColorUtils.applyAlpha(Appearance.colors.colLayer1Base, 0.92) }
                    GradientStop { position: 0.55; color: ColorUtils.applyAlpha(Appearance.colors.colLayer1Base, 0.62) }
                    GradientStop { position: 1; color: ColorUtils.applyAlpha(Appearance.colors.colLayer1Base, 0.78) }
                }
            }
            MouseArea {
                hoverEnabled: true
                enabled: root.editMode
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: (event) => {
                    if (event.button === Qt.LeftButton) {
                        fileChooser.running = true
                        GlobalStates.sidebarRightOpen = false
                    } else if (event.button === Qt.RightButton) {
                        Config.options.sidebar.bannerImage = ""
                    }
                }
            }
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 8
            spacing: 10

            Item {
                visible: !header.banner
                implicitWidth: 28
                implicitHeight: 28

                CustomIcon {
                    anchors.fill: parent
                    source: Config.options.custom.distroIcon || SystemInfo.distroIcon
                    colorize: Config.options.custom.colorizeIcon
                    color: Appearance.colors.colOnLayer0
                }
                MouseArea {
                    hoverEnabled: true
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.showIconPickerDialog = true
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: Config.options.profile.displayName === "" ? SystemInfo.username : Config.options.profile.displayName
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnLayer1
                }
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: root.editMode && header.banner ? Translation.tr("Change picture") : Translation.tr("Up • %1").arg(DateTime.uptime)
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                }
            }

            SystemButtons {
                color: "transparent"
            }
        }
    }

    // Edit toggles, reload, settings and session.
    component SystemButtons: ButtonGroup {
        padding: 4

        // Seldom needed: with the editing, and left of its button, which stays
        // under the pointer (a double click would reload the shell).
        QuickToggleButton {
            visible: root.editMode || Config.options.sidebar.quickToggles.style !== "android"
            toggled: false
            buttonIcon: "restart_alt"
            onClicked: {
                Quickshell.execDetached(["niri", "msg", "action", "reload-config"]);
                Quickshell.reload(true);
            }
            StyledToolTip {
                text: Translation.tr("Reload Niri & Quickshell")
            }
        }
        QuickToggleButton {
            toggled: root.editMode
            visible: Config.options.sidebar.quickToggles.style === "android"
            buttonIcon: root.editMode ? "check" : "edit"
            onClicked: root.editMode = !root.editMode
            StyledToolTip {
                text: root.editMode ? Translation.tr("Done") : Translation.tr("Edit the panel")
            }
        }
        // Pinned: open beside the windows, its strip reserved (Ctrl+P).
        QuickToggleButton {
            toggled: GlobalStates.sidebarRightPinned
            buttonIcon: "push_pin"
            onClicked: GlobalStates.sidebarRightPinned = !GlobalStates.sidebarRightPinned
            StyledToolTip {
                text: GlobalStates.sidebarRightPinned ? Translation.tr("Unpin the panel (Ctrl+P)")
                    : Translation.tr("Keep the panel open beside your windows (Ctrl+P)")
            }
        }
        QuickToggleButton {
            toggled: GlobalStates.settingsOpen
            buttonIcon: "settings"
            onClicked: {
                GlobalStates.sidebarRightOpen = false;
                GlobalStates.settingsOpen = !GlobalStates.settingsOpen
            }
            StyledToolTip {
                text: Translation.tr("Settings")
            }
        }
        QuickToggleButton {
            toggled: false
            buttonIcon: "mode_off_on"
            onClicked: GlobalStates.sessionOpen = true
            StyledToolTip {
                text: Translation.tr("Session")
            }
        }
    }
}
