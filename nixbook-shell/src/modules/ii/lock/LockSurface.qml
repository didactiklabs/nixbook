import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import QtQuick.Effects
import Qt5Compat.GraphicalEffects
import Quickshell.Services.UPower
import Quickshell.Services.Mpris
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.common.panels.lock
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.SystemTray

MouseArea {
    id: root
    required property LockContext context
    readonly property bool requirePasswordToPower: Config.options.lock.security.requirePasswordToPower
    readonly property MprisPlayer activePlayer: {
        const preferred = Config.options.bar.media.preferredPlayer.trim().toLowerCase()
        if (preferred.length === 0) return MprisController.activePlayer
        const _ = MprisController.players.count
        for (const p of MprisController.players) {
            if ((p.identity ?? "").toLowerCase().includes(preferred) ||
                (p.desktopEntry ?? "").toLowerCase().includes(preferred))
                return p
        }
        return MprisController.activePlayer
    }

    property var    artUrl:      activePlayer?.trackArtUrl ?? ""

    // Force focus on entry
    function forceFieldFocus() {
        passwordBox.forceActiveFocus();
    }
    Connections {
        target: context
        function onShouldReFocus() {
            forceFieldFocus();
        }
    }
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton
    onPressed: mouse => {
        forceFieldFocus();
    }
    onPositionChanged: mouse => {
        forceFieldFocus();
    }

    // Toolbar appearing animation
    property real toolbarScale: 0.9
    property real toolbarOpacity: 0
    Behavior on toolbarScale {
        NumberAnimation {
            duration: Appearance.animation.elementMove.duration
            easing.type: Appearance.animation.elementMove.type
            easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
        }
    }
    Behavior on toolbarOpacity {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }

    // Init
    Component.onCompleted: {
        forceFieldFocus();
        toolbarScale = 1;
        toolbarOpacity = 1;
    }

    // Key presses
    property bool ctrlHeld: false
    Keys.onPressed: event => {
        root.context.resetClearTimer();
        if (event.key === Qt.Key_Control) {
            root.ctrlHeld = true;
        }
        if (event.key === Qt.Key_Escape) { // Esc to clear
            root.context.currentText = "";
        } 
        forceFieldFocus();
    }
    Keys.onReleased: event => {
        if (event.key === Qt.Key_Control) {
            root.ctrlHeld = false;
        }
        forceFieldFocus();
    }

    Loader {
        anchors.fill: parent
        z: -1

        sourceComponent: Item {
            anchors.fill: parent

            Image {
                id: lockBgSource
                anchors.fill: parent
                // The lock screen's own wallpaper when one is set. A live
                // (video) wallpaper shows its still frame: an Image can't
                // decode the video, and the lock screen was left blank.
                source: {
                    const p = Wallpapers.posterFor(Config.options.background.lockWall !== ""
                        ? Config.options.background.lockWall
                        : Config.options.background.wallpaperPath);
                    return p ? `file://${p}` : "";
                }
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: true
                // Decoded at screen resolution, like Background.qml (the same
                // size there, so the same wallpaper comes from the cache), not
                // the original 4K–8K file on every lock. Drawn directly: the
                // radius-0 FastBlur it went through drew nothing different.
                // (0 = the original size: wait for the surface's size.)
                sourceSize: width > 0 && height > 0
                    ? Wallpapers.pixelSize(Screen.name, width, height, Screen.devicePixelRatio)
                    : Qt.size(1, 1)
            }
        }
    }

    // Clicking the centered wallpaper (a square around the screen center
    // matching its locked size) plays the heartbeat thump on the background.
    // Keeps the password field focused like any other lock-screen press.
    MouseArea {
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        id: centeredWallpaperThumpArea
        z: 1
        width: Math.max(1, Config.options.background.centeredWallpaperSize)
        height: width
        anchors.centerIn: parent
        visible: Config.options.background.centeredWallpaper
        onClicked: {
            root.forceFieldFocus()
            GlobalStates.centeredWallpaperThumpRequested()
        }
        // Scroll cycles the centered wallpaper shape (up = next, down = previous),
        // same cooldown as the desktop so fast scrolling can't skip shapes.
        onWheel: (wheel) => {
            if (!Config.options.background.centeredWallpaperShapeCycle) return
            if (shapeCycleCooldown.running) return
            root.forceFieldFocus()
            GlobalStates.cycleCenteredWallpaperShape(wheel.angleDelta.y > 0 ? 1 : -1)
            shapeCycleCooldown.restart()
            wheel.accepted = true
        }
        Timer {
            id: shapeCycleCooldown
            interval: 400
        }
    }

    // The time, the date and the weather. The desktop's clock widget is on the
    // wallpaper layer, which niri never shows behind a lock surface.
    ColumnLayout {
        id: lockClock
        anchors {
            horizontalCenter: parent.horizontalCenter
            top: parent.top
            topMargin: Math.round(parent.height * 0.09)
        }
        spacing: 0
        opacity: root.toolbarOpacity
        scale: root.toolbarScale
        // White on any wallpaper, held apart from it by a soft shadow.
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#a0000000"
            shadowBlur: 0.9
            shadowVerticalOffset: 2
            shadowHorizontalOffset: 0
        }

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: DateTime.time
            font.family: Appearance.font.family.numbers
            font.pixelSize: Math.round(Math.min(132, Math.max(72, root.height * 0.11)))
            font.weight: Font.DemiBold
            color: "#ffffff"
        }
        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: DateTime.collapsedCalendarFormat
            font.family: Appearance.font.family.title
            font.pixelSize: Appearance.font.pixelSize.hugeass
            font.weight: Font.Medium
            color: "#ffffff"
        }
        // Shown once the weather service has an answer.
        RowLayout {
            id: lockWeather
            readonly property string temp: Weather.data?.temp ?? ""
            visible: temp.length > 0
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 10
            spacing: 8
            MaterialSymbol {
                Layout.alignment: Qt.AlignVCenter
                fill: 1
                text: Icons.getWeatherIcon(Weather.data?.wCode) ?? "cloud"
                iconSize: Appearance.font.pixelSize.hugeass + 4
                color: "#ffffff"
            }
            StyledText {
                Layout.alignment: Qt.AlignVCenter
                text: lockWeather.temp
                font.family: Appearance.font.family.numbers
                font.pixelSize: Appearance.font.pixelSize.hugeass
                font.weight: Font.DemiBold
                color: "#ffffff"
            }
            StyledText {
                Layout.alignment: Qt.AlignVCenter
                visible: text.length > 0
                text: {
                    const d = Weather.data?.description ?? "";
                    return d.length > 0 ? d.charAt(0).toUpperCase() + d.slice(1) : "";
                }
                font.pixelSize: Appearance.font.pixelSize.large
                color: "#e6ffffff"
            }
        }
    }

    // Security key cue: pam_u2f (security.pam.u2f.settings.cue) sends an info
    // message while it waits for a touch; show it above the password box.
    Rectangle {
        id: keyCue
        readonly property bool shown: root.context.waitingForKey
        anchors {
            horizontalCenter: parent.horizontalCenter
            bottom: mainIsland.top
            bottomMargin: 12
        }
        implicitWidth: keyCueRow.implicitWidth + 32
        implicitHeight: keyCueRow.implicitHeight + 16
        radius: height / 2
        color: Appearance.colors.colPrimaryContainer
        opacity: shown ? 1 : 0
        scale: shown ? 1 : 0.9
        visible: opacity > 0
        Behavior on opacity {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
        Behavior on scale {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }

        RowLayout {
            id: keyCueRow
            anchors.centerIn: parent
            spacing: 10
            MaterialSymbol {
                text: "passkey"
                fill: 1
                iconSize: Appearance.font.pixelSize.huge
                color: Appearance.colors.colOnPrimaryContainer
                SequentialAnimation on opacity {
                    running: keyCue.shown
                    loops: Animation.Infinite
                    alwaysRunToEnd: true
                    NumberAnimation { to: 0.35; duration: 650; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1; duration: 650; easing.type: Easing.InOutSine }
                }
            }
            StyledText {
                text: Translation.tr("Touch your security key")
                font.pixelSize: Appearance.font.pixelSize.normal
                font.weight: Font.Medium
                color: Appearance.colors.colOnPrimaryContainer
            }
        }
    }

    // One of your recent Anki cards (services/Anki.qml: anki.deck, another
    // each hour; anki.enable and anki.lockScreen); nothing to press here.
    Rectangle {
        id: japaneseWord
        readonly property var card: Anki.lockCard
        visible: card !== null
        anchors {
            right: parent.right
            bottom: mainIsland.top
            margins: 24
        }
        implicitWidth: Math.min(360, Math.max(200, wordColumn.implicitWidth + 40))
        implicitHeight: wordColumn.implicitHeight + 28
        radius: Appearance.rounding.large
        color: Appearance.colors.colLayer1
        opacity: root.toolbarOpacity
        scale: root.toolbarScale

        ColumnLayout {
            id: wordColumn
            anchors { fill: parent; margins: 14; leftMargin: 20; rightMargin: 20 }
            spacing: 0
            StyledText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: japaneseWord.card?.front ?? ""
                font.pixelSize: 34
                font.weight: Font.Medium
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 18
                color: Appearance.colors.colOnLayer1
            }
            StyledText {
                Layout.fillWidth: true
                Layout.topMargin: 4
                horizontalAlignment: Text.AlignHCenter
                text: japaneseWord.card?.back ?? ""
                visible: text.length > 0
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colOnSurfaceVariant
            }
        }
    }

    // Main toolbar: password box
    Toolbar {
        id: mainIsland
        anchors {
            horizontalCenter: parent.horizontalCenter
            bottom: parent.bottom
            bottomMargin: 20
        }
        Behavior on anchors.bottomMargin {
            animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
        }

        scale: root.toolbarScale
        opacity: root.toolbarOpacity

        // Fingerprint
        Loader {
            Layout.leftMargin: 10
            Layout.rightMargin: 6
            Layout.alignment: Qt.AlignVCenter
            active: root.context.fingerprintsConfigured
            visible: active

            sourceComponent: MaterialSymbol {
                id: fingerprintIcon
                fill: 1
                text: "fingerprint"
                iconSize: Appearance.font.pixelSize.hugeass
                color: Appearance.colors.colOnSurfaceVariant
            }
        }

        ToolbarTextField {
            id: passwordBox
            Layout.rightMargin: -Layout.leftMargin
            placeholderText: root.context.waitingForKey ? Translation.tr("Touch your security key")
                : GlobalStates.screenUnlockFailed ? Translation.tr("Incorrect password") : Translation.tr("Enter password")

            // Style
            clip: true
            font.pixelSize: Appearance.font.pixelSize.small
            selectedTextColor: materialShapeChars ? "transparent" : Appearance.colors.colOnSecondaryContainer
            selectionColor: materialShapeChars ? "transparent" : Appearance.colors.colSecondaryContainer

            // Password
            enabled: !root.context.unlockInProgress
            echoMode: TextInput.Password
            inputMethodHints: Qt.ImhSensitiveData

            // Synchronizing (across monitors) and unlocking
            onTextChanged: root.context.currentText = this.text
            onAccepted: {
                root.context.tryUnlock(ctrlHeld);
            }
            Connections {
                target: root.context
                function onCurrentTextChanged() {
                    passwordBox.text = root.context.currentText;
                }
            }

            Keys.onPressed: event => {
                root.context.resetClearTimer();
            }
            
            layer.enabled: true
            layer.effect: OpacityMask {
                maskSource: Rectangle {
                    width: passwordBox.width - 8
                    height: passwordBox.height
                    radius: height / 2
                }
            }

            // Shake when wrong password
            ErrorShakeAnimation {
                id: wrongPasswordShakeAnim
                target: passwordBox
            }
            Connections {
                target: GlobalStates
                function onScreenUnlockFailedChanged() {
                    if (GlobalStates.screenUnlockFailed) wrongPasswordShakeAnim.restart();
                }
            }

            // We're drawing dots manually
            property bool materialShapeChars: Config.options.lock.materialShapeChars
            color: ColorUtils.transparentize(Appearance.colors.colOnLayer1, materialShapeChars ? 1 : 0)
            Loader {
                active: passwordBox.materialShapeChars
                anchors {
                    fill: parent
                    leftMargin: passwordBox.padding
                    rightMargin: passwordBox.padding
                }
                sourceComponent: PasswordChars {
                    length: root.context.currentText.length
                    selectionStart: passwordBox.selectionStart
                    selectionEnd: passwordBox.selectionEnd
                    cursorPosition: passwordBox.cursorPosition
                }
            }
        }

        ToolbarButton {
            id: confirmButton
            implicitWidth: height
            toggled: true
            enabled: !root.context.unlockInProgress
            colBackgroundToggled: Appearance.colors.colPrimary

            onClicked: root.context.tryUnlock()

            contentItem: MaterialSymbol {
                anchors.centerIn: parent
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                iconSize: 24
                text: {
                    if (root.context.targetAction === LockContext.ActionEnum.Unlock) {
                        return root.ctrlHeld ? "coffee" : "arrow_right_alt";
                    } else if (root.context.targetAction === LockContext.ActionEnum.Poweroff) {
                        return "power_settings_new";
                    } else if (root.context.targetAction === LockContext.ActionEnum.Reboot) {
                        return "restart_alt";
                    }
                }
                color: confirmButton.enabled ? Appearance.colors.colOnPrimary : Appearance.colors.colSubtext
            }
        }
    }

    // Left toolbar
    Toolbar {
        id: leftIsland
        visible: Config.options.lock.showToolbars
        anchors {
            right: mainIsland.left
            top: mainIsland.top
            bottom: mainIsland.bottom
            rightMargin: 10
        }
        scale: root.toolbarScale
        opacity: root.toolbarOpacity

        // Username
        IconAndTextPair {
            Layout.leftMargin: 8
            icon: "account_circle"
            visible: !Config.options.lock.showMedia || MprisController.activePlayer === null
            text: SystemInfo.username
        }

        // Media player info 
        Loader {
            Layout.leftMargin: 2
            Layout.rightMargin: 2
            Layout.alignment: Qt.AlignVCenter
            // Not loaded when hidden: its position timer would run for nothing.
            active: MprisController.activePlayer !== null && Config.options.lock.showMedia
            visible: active
            
            sourceComponent: Item {
                implicitWidth: mediaRow.implicitWidth
                implicitHeight: mediaRow.implicitHeight
                
                // The same player as the cover art (root.artUrl).
                readonly property MprisPlayer activePlayer: root.activePlayer
                readonly property string cleanedTitle: StringUtils.cleanMusicTitle(activePlayer?.trackTitle) || ""
                
                Timer {
                    running: activePlayer?.playbackState == MprisPlaybackState.Playing && !Idle.screensOff
                    interval: Config.options.resources.updateInterval
                    repeat: true
                    onTriggered: MprisController.readPosition(activePlayer)
                }
                
                RowLayout {
                    id: mediaRow
                    spacing: 8
                    anchors.centerIn: parent
                    
                    Rectangle {
                        id: artRect
                        implicitWidth: 40
                        implicitHeight: 40
                        radius: Appearance.rounding.full
                        color: Appearance.colors.colPrimaryContainer
                        Layout.alignment: Qt.AlignVCenter
                        clip: true 

                        layer.enabled: true
                        layer.effect: OpacityMask {
                            maskSource: Rectangle {
                                width: artRect.width
                                height: artRect.height
                                radius: artRect.radius
                            }
                        }

                        StyledImage {
                            anchors.centerIn: parent
                            width: artRect.width
                            height: artRect.height
                            source: root.artUrl
                            fillMode: Image.PreserveAspectCrop
                            cache: false
                            antialiasing: true
                            sourceSize.width: artRect.width * 2
                            sourceSize.height: artRect.height * 2
                            visible: root.artUrl !== ""
                        }

                        MaterialSymbol {
                            anchors.centerIn: parent
                            fill: 1
                            text: "music_note"
                            iconSize: Appearance.font.pixelSize.normal
                            color: Appearance.colors.colOnSecondaryContainer
                            visible: root.artUrl === ""
                        }
                    }
                    
                    Column {
                        Layout.alignment: Qt.AlignVCenter
                        spacing: -2
                        
                        StyledText {
                            horizontalAlignment: Text.AlignLeft
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            width: Math.min(implicitWidth, 180) 
                            color: Appearance.colors.colOnSurfaceVariant
                            textFormat: Text.PlainText // the player's text, not markup
                            text: {
                                var artist = activePlayer?.trackArtist || " ";
                                return artist.length > 25 ? artist.substring(0, 25) + "..." : artist;
                            }
                            font.pixelSize: Appearance.font.pixelSize.smaller
                        }
                        
                        StyledText {
                            horizontalAlignment: Text.AlignLeft
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            width: Math.min(implicitWidth, 180) 
                            color: Appearance.colors.colOnSurfaceVariant
                            textFormat: Text.PlainText
                            text: {
                                var title = cleanedTitle;
                                return title.length > 30 ? title.substring(0, 30) + "..." : title;
                            }
                            font.weight: Font.Medium
                            font.pixelSize: Appearance.font.pixelSize.small
                        }
                    }
                    
                    ClippedFilledCircularProgress {
                        id: mediaCircProg
                        Layout.alignment: Qt.AlignVCenter
                        lineWidth: Appearance.rounding.unsharpen
                        value: activePlayer?.position / activePlayer?.length
                        implicitSize: 24
                        colPrimary: Appearance.colors.colOnSurfaceVariant
                        enableAnimation: false
                        
                        Item {
                            anchors.centerIn: parent
                            width: mediaCircProg.implicitSize
                            height: mediaCircProg.implicitSize
                            
                            MaterialSymbol {
                                anchors.centerIn: parent
                                fill: 1
                                text: "music_note"
                                iconSize: Appearance.font.pixelSize.normal
                                color: Appearance.colors.colOnSurfaceVariant
                            }
                        }
                    }
                }
            }
        }

        // Keyboard layout (Xkb)
        Loader {
            Layout.rightMargin: 8
            Layout.fillHeight: true
            visible: !Config.options.lock.showMedia || MprisController.activePlayer === null

            sourceComponent: Row {
                spacing: 8

                MaterialSymbol {
                    id: keyboardIcon
                    anchors.verticalCenter: parent.verticalCenter
                    fill: 1
                    text: "keyboard_alt"
                    iconSize: Appearance.font.pixelSize.huge
                    color: Appearance.colors.colOnSurfaceVariant
                }
                Loader {
                    anchors.verticalCenter: parent.verticalCenter
                    sourceComponent: StyledText {
                        text: NiriXkb.currentLayoutCode
                        color: Appearance.colors.colOnSurfaceVariant
                        animateChange: true
                    }
                }
            }
        }

        // Input method (Fcitx): its tray icon; a click switches it. Not the
        // bar's tray item: its menu and tooltip are popups, which a lock
        // surface can't have, and the compositor ended the shell for one
        // (a red screen until it came back).
        Item {
            id: fcitxIndicator
            readonly property var item: SystemTray.items.values.find(i => i.id == "Fcitx") ?? null
            visible: item !== null
            Layout.rightMargin: 10
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: 20
            implicitHeight: 20
            IconImage {
                anchors.fill: parent
                source: fcitxIndicator.item?.icon ?? ""
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    fcitxIndicator.item?.activate();
                    root.forceFieldFocus();
                }
            }
        }
    }

    // Right toolbar
    Toolbar {
        id: rightIsland
        visible: Config.options.lock.showToolbars
        anchors {
            left: mainIsland.right
            top: mainIsland.top
            bottom: mainIsland.bottom
            leftMargin: 10
        }

        scale: root.toolbarScale
        opacity: root.toolbarOpacity

        IconAndTextPair {
            visible: Battery.available
            icon: Battery.isCharging ? "bolt" : "battery_android_full"
            text: Math.round(Battery.percentage * 100)
            color: (Battery.isLow && !Battery.isCharging) ? Appearance.colors.colError : Appearance.colors.colOnSurfaceVariant
        }

        PowerToolbarButton {
            id: sleepButton
            symbol: "bedtime"
            label: Translation.tr("Sleep")
            onClicked: Session.suspend()
        }

        PasswordGuardedPowerButton {
            id: rebootButton
            symbol: "restart_alt"
            label: Translation.tr("Reboot")
            targetAction: LockContext.ActionEnum.Reboot
        }

        PasswordGuardedPowerButton {
            id: powerButton
            symbol: "power_settings_new"
            label: Translation.tr("Shutdown")
            targetAction: LockContext.ActionEnum.Poweroff
        }
    }

    // Shutting down / restarting: over everything, until the machine goes down.
    PowerActionOverlay {
        z: 100
        action: Session.powerAction
        detail: Session.closingApps ? Translation.tr("Closing apps…") : ""
    }

    // A power action with its name: icons alone were easy to miss.
    component PowerToolbarButton: ToolbarButton {
        id: powerBtn
        required property string symbol
        required property string label
        implicitWidth: powerRow.implicitWidth + 28
        colBackgroundToggled: Appearance.colors.colSecondaryContainer
        colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
        colRippleToggled: Appearance.colors.colSecondaryContainerActive
        readonly property color colText: toggled ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnSurfaceVariant

        contentItem: Item {
            RowLayout {
                id: powerRow
                anchors.centerIn: parent
                spacing: 6
                MaterialSymbol {
                    Layout.alignment: Qt.AlignVCenter
                    text: powerBtn.symbol
                    iconSize: 20
                    color: powerBtn.colText
                }
                StyledText {
                    Layout.alignment: Qt.AlignVCenter
                    text: powerBtn.label
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: powerBtn.colText
                }
            }
        }
    }

    component PasswordGuardedPowerButton: PowerToolbarButton {
        id: guardedBtn
        required property var targetAction

        toggled: root.context.targetAction === guardedBtn.targetAction

        onClicked: {
            if (!root.requirePasswordToPower) {
                root.context.unlocked(guardedBtn.targetAction);
                return;
            }
            if (root.context.targetAction === guardedBtn.targetAction) {
                root.context.resetTargetAction();
            } else {
                root.context.targetAction = guardedBtn.targetAction;
                root.context.shouldReFocus();
            }
        }
    }

    component IconAndTextPair: Row {
        id: pair
        required property string icon
        required property string text
        property color color: Appearance.colors.colOnSurfaceVariant

        spacing: 4
        Layout.fillHeight: true
        Layout.leftMargin: 10
        Layout.rightMargin: 10
        

        MaterialSymbol {
            anchors.verticalCenter: parent.verticalCenter
            fill: 1
            text: pair.icon
            iconSize: Appearance.font.pixelSize.huge
            animateChange: true
            color: pair.color
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: pair.text
            color: pair.color
        }
    }
}
