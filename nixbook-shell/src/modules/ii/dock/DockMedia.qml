pragma ComponentBehavior: Bound
import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services
import qs.modules.common.models
import Qt5Compat.GraphicalEffects
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Services.Mpris

Item {
    id: root

    property real cardWidth:     330
    property real buttonPadding: 5
    property real artMargin:     5

    property var player: MprisController.activePlayer

    // Scroll over the card switches the media source (app / browser / phone);
    // the media popup's chips pick one explicitly.
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: (event) => {
            if (event.angleDelta.y !== 0)
                MprisController.cyclePlayer(event.angleDelta.y > 0 ? -1 : 1)
        }
    }

    property var    artUrl:      player?.trackArtUrl ?? ""
    property string trackTitle:  player?.trackTitle  ?? ""
    property string trackArtist: player?.trackArtist ?? ""
    property bool   isPlaying:   player?.isPlaying   ?? false
    property bool   hasTrack:    trackTitle.length > 0
    // A phone's player relayed by KDE Connect shows only while it plays (or
    // when picked in the media popup): once a desktop player quit, the card
    // fell back to the song paused on the phone.
    readonly property bool idlePhone: player !== null && !isPlaying
        && MprisController.playerSource(player) === "phone" && MprisController.selectedPlayer !== player
    readonly property bool shown: hasTrack && !idlePhone
    // The dock is out (hidden, it only slid off: each change would still be
    // a frame of its window).
    property bool revealed: true

    property string artDownloadLocation: Directories.coverArt
    property string artFileName:         Qt.md5(artUrl)
    property string artFilePath:         `${artDownloadLocation}/${artFileName}`
    property bool   artDownloaded:       false

    property string displayedArtFilePath: {
        if (!root.artDownloaded) return ""
        if (root.artUrl.startsWith("file://")) return root.artUrl
        return Qt.resolvedUrl(artFilePath)
    }

    // The fallback lives in the binding (assigning it replaced the binding).
    property color artDominantColor: !root.artUrl ? Appearance.m3colors.m3secondaryContainer
        : ColorUtils.mix(
            colorQuantizer?.colors[0] ?? Appearance.colors.colPrimary,
            Appearance.colors.colPrimaryContainer,
            0.8)

    property QtObject blendedColors: AdaptedMaterialScheme {
        color: root.artDominantColor
    }

    onArtFilePathChanged: {
        if (!root.artUrl || root.artUrl.length === 0) {
            root.artDownloaded = false
            return
        }

        if (root.artUrl.startsWith("file://")) {
            root.artDownloaded = true
            return
        }

        artDownloader.targetFile  = root.artUrl
        artDownloader.artFilePath = root.artFilePath
        root.artDownloaded = false
        artDownloader.running = true
    }

    Process {
        id: artDownloader
        property string targetFile:  root.artUrl
        property string artFilePath: root.artFilePath
        command: ["bash", "-c", '[ -f "$1" ] || { curl --proto =http,https --proto-redir =http,https -sSL "$2" -o "$1.part.$$" && mv -f "$1.part.$$" "$1"; }; rm -f "$1.part.$$"', "_", artFilePath, targetFile]
        // A track change while a download runs queues a rerun for the new
        // cover: only the run fetching the current one marks it ready.
        property string startedPath
        onStarted: startedPath = artFilePath
        onExited: if (startedPath === root.artFilePath) root.artDownloaded = true
    }

    ColorQuantizer {
        id: colorQuantizer
        source: root.displayedArtFilePath
        depth: 0
        rescaleSize: 1
    }

    visible:        root.shown
    implicitWidth:  root.shown ? root.cardWidth : 0
    implicitHeight: parent?.height ?? 46

    Behavior on implicitWidth {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }

    StyledRectangularShadow {
        target: card
        visible: root.shown
    }

    Rectangle {
        id: card
        anchors.fill:         parent
        anchors.topMargin:    Appearance.sizes.gapsOut
        anchors.bottomMargin: Appearance.sizes.gapsOut
        anchors.leftMargin:   Appearance.sizes.gapsOut
        anchors.rightMargin:  Appearance.sizes.gapsOut - 2
        radius: Appearance.rounding.normal
        color:  "transparent"

        layer.enabled: true
        layer.effect: OpacityMask {
            maskSource: Rectangle {
                width:  card.width
                height: card.height
                radius: card.radius
            }
        }

        Rectangle {
            anchors.fill: parent
            color: ColorUtils.applyAlpha(root.blendedColors.colLayer0, 1)
            z: 0
        }

        // Blur art 
        Image {
            id: blurredArt
            anchors.fill: parent
            source: root.displayedArtFilePath
            fillMode: Image.PreserveAspectCrop
            // Blurred to nothing anyway: a small shared decode, not the full
            // cover once per screen's dock on every track change.
            sourceSize.width: 128
            sourceSize.height: 128
            cache: true
            antialiasing: true
            asynchronous: true
            z: 1
            layer.enabled: true
            layer.effect: StyledBlurEffect {
                source: blurredArt
            }
        }

        // Overlay
        Rectangle {
            anchors.fill: parent
            color: ColorUtils.transparentize(root.blendedColors.colLayer0, 0.3)
            z: 2
        }

        // Where the song is: a thin line along the card's bottom, read while
        // it shows and plays as often as it takes to grow by half a pixel (a
        // second at least: a 40-minute video moves a pixel every 7 s), and
        // drawn in half pixels, so another reader of the position (they all
        // hear positionChanged) doesn't redraw it either. No animation: the
        // dock is always mapped, and each frame of it makes niri recomposite
        // the output. A click or a drag on the bottom strip seeks, hovering
        // it says the time.
        Item {
            id: progress
            z: 4
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 5
            readonly property real length: root.player?.length ?? 0
            property real position: 0
            visible: root.shown && progress.length > 0
            function read(force) {
                MprisController.readPosition(root.player, force);
            }
            Connections {
                target: root.player
                function onPositionChanged() { if (root.revealed) progress.position = root.player.position; }
                function onPostTrackChanged() { if (root.revealed) progress.read(true); }
                function onPlaybackStateChanged() { if (root.revealed) progress.read(true); }
            }
            Connections {
                target: root
                function onRevealedChanged() { if (root.revealed) progress.read(true); }
            }
            Timer {
                interval: Math.max(1000, Math.min(30000, progress.length * 1000 / Math.max(1, progress.width * 2)))
                repeat: true
                triggeredOnStart: true
                running: progress.visible && root.revealed && root.isPlaying && ObjectUtils.shown(progress)
                onTriggered: progress.read(false)
            }
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: seekArea.containsMouse ? 4 : 2
                color: ColorUtils.transparentize(root.blendedColors.colOnLayer0, 0.8)
                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: Math.round(parent.width * Math.max(0, Math.min(1, progress.position / Math.max(1, progress.length))) * 2) / 2
                    color: root.blendedColors.colPrimary
                }
            }
            MouseArea {
                id: seekArea
                anchors.fill: parent
                hoverEnabled: true
                enabled: root.player?.canSeek ?? false
                cursorShape: Qt.PointingHandCursor
                function seek(x) {
                    const at = Math.max(0, Math.min(1, x / width)) * progress.length;
                    root.player.position = at;
                    progress.position = at;
                }
                onPressed: mouse => seekArea.seek(mouse.x)
                onPositionChanged: mouse => { if (pressed) seekArea.seek(mouse.x); }
            }
        }
        // The time, while the line is hovered (inside the card: a tooltip
        // would be cut by the dock's window).
        Rectangle {
            z: 5
            visible: seekArea.containsMouse || seekArea.pressed
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: 6
            anchors.bottomMargin: 7
            implicitWidth: timeText.implicitWidth + 10
            implicitHeight: timeText.implicitHeight + 4
            radius: Appearance.rounding.small
            color: root.blendedColors.colLayer0
            StyledText {
                id: timeText
                anchors.centerIn: parent
                function time(s) {
                    s = Math.max(0, Math.round(s || 0));
                    return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`;
                }
                text: `${time(progress.position)} / ${time(progress.length)}`
                font.pixelSize: Appearance.font.pixelSize.smallest
                color: root.blendedColors.colOnLayer0
            }
        }

        // The card itself (its buttons are over this): the media popup.
        MouseArea {
            anchors.fill: parent
            z: 2
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: GlobalStates.mediaControlsOpen = !GlobalStates.mediaControlsOpen
        }

        RowLayout {
            width:  card.width
            height: card.height
            clip:   true
            spacing: 8
            z: 3

            // Art
            Rectangle {
                id: artRect
                Layout.alignment:  Qt.AlignVCenter
                Layout.leftMargin: root.artMargin + 2
                implicitWidth:     36
                implicitHeight:    36
                color:  ColorUtils.transparentize(root.blendedColors.colLayer1, 0.5)
                radius: Appearance.rounding.small

                // Source badge (only when there is a choice of players)
                Rectangle {
                    z: 2
                    visible: MprisController.players.length > 1 && root.player !== null
                    anchors { right: parent.right; bottom: parent.bottom }
                    width: 16; height: 16; radius: 8
                    color: root.blendedColors.colLayer0
                    IconImage {
                        anchors.centerIn: parent
                        width: 12; height: 12
                        visible: MprisController.playerIcon(root.player) !== ""
                        source: visible ? Quickshell.iconPath(MprisController.playerIcon(root.player), "audio-x-generic") : ""
                        asynchronous: true
                    }
                    MaterialSymbol {
                        anchors.centerIn: parent
                        visible: MprisController.playerIcon(root.player) === ""
                        text: MprisController.playerSymbol(root.player)
                        iconSize: 11
                        color: root.blendedColors.colOnLayer0
                    }
                }

                layer.enabled: true
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width:  artRect.width
                        height: artRect.height
                        radius: artRect.radius
                    }
                }

                // Without a cover, the badge in the corner says it already
                // when there are several players.
                MaterialSymbol {
                    anchors.centerIn: parent
                    visible: cover.status !== Image.Ready && MprisController.players.length < 2
                    text: MprisController.playerSymbol(root.player)
                    iconSize: parent.height * 0.5
                    color: root.blendedColors.colSubtext
                }
                StyledImage {
                    id: cover
                    anchors.fill: parent
                    source: root.displayedArtFilePath
                    fillMode: Image.PreserveAspectCrop
                    cache: true
                    antialiasing: true
                    sourceSize.width:  artRect.width * 2
                    sourceSize.height: artRect.height * 2
                }
            }

            // Artist + Title
            ColumnLayout {
                Layout.fillWidth:  true
                Layout.fillHeight: true
                spacing: -2

                Item { Layout.fillHeight: true }

                StyledText {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: root.trackArtist
                    font.pixelSize: Appearance.font.pixelSize.small - 2
                    color: root.blendedColors.colSubtext
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.fillWidth: true
                    textFormat: Text.PlainText
                    text: StringUtils.cleanMusicTitle(root.trackTitle) || "Untitled"
                    font.pixelSize: Appearance.font.pixelSize.normal - 4
                    color: root.blendedColors.colOnLayer0
                    elide: Text.ElideRight
                    opacity: 0.7
                }

                Item { Layout.fillHeight: true }
            }

            // Buttons
            RowLayout {
                Layout.rightMargin: 4
                Layout.alignment:   Qt.AlignVCenter
                spacing: 1

                component DockIconButton: RippleButton {
                    property string iconName
                    property bool active: false
                    implicitWidth:  24
                    implicitHeight: 24
                    buttonRadius: implicitWidth / 2
                    colBackground:      ColorUtils.transparentize(root.blendedColors.colSecondaryContainer, 1)
                    colBackgroundHover: root.blendedColors.colSecondaryContainerHover
                    colRipple:          root.blendedColors.colSecondaryContainerActive
                    contentItem: MaterialSymbol {
                        anchors.centerIn: parent
                        horizontalAlignment: Text.AlignHCenter
                        text: parent.iconName
                        iconSize: Appearance.font.pixelSize.normal
                        fill: 1
                        color: parent.active ? root.blendedColors.colPrimary : root.blendedColors.colOnSecondaryContainer
                    }
                }

                // Previous
                DockIconButton {
                    iconName: "skip_previous"
                    downAction: () => root.player?.previous()
                }

                // Play / Pause
                RippleButton {
                    implicitWidth:  26
                    implicitHeight: 26
                    buttonRadius: root.isPlaying
                        ? Appearance.rounding.normal
                        : implicitWidth / 2
                    colBackground: root.isPlaying
                        ? root.blendedColors.colPrimary
                        : root.blendedColors.colSecondaryContainer
                    colBackgroundHover: root.isPlaying
                        ? root.blendedColors.colPrimaryHover
                        : root.blendedColors.colSecondaryContainerHover
                    colRipple: root.isPlaying
                        ? root.blendedColors.colPrimaryActive
                        : root.blendedColors.colSecondaryContainerActive
                    downAction: () => root.player?.togglePlaying()
                    contentItem: MaterialSymbol {
                        anchors.centerIn: parent
                        horizontalAlignment: Text.AlignHCenter
                        text: root.isPlaying ? "pause" : "play_arrow"
                        iconSize: Appearance.font.pixelSize.large
                        fill: 1
                        color: root.isPlaying
                            ? root.blendedColors.colOnPrimary
                            : root.blendedColors.colOnSecondaryContainer
                        Behavior on color {
                            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                        }
                    }
                }

                // Next
                RippleButton {
                    implicitWidth:  28
                    implicitHeight: 28
                    colBackground:      ColorUtils.transparentize(root.blendedColors.colSecondaryContainer, 1)
                    colBackgroundHover: root.blendedColors.colSecondaryContainerHover
                    colRipple:          root.blendedColors.colSecondaryContainerActive
                    downAction: () => root.player?.next()
                    contentItem: MaterialSymbol {
                        anchors.centerIn: parent
                        horizontalAlignment: Text.AlignHCenter
                        text: "skip_next"
                        iconSize: Appearance.font.pixelSize.large
                        fill: 1
                        color: root.blendedColors.colOnSecondaryContainer
                    }
                }

                // Shuffle / repeat / bring the player up (when supported)
                DockIconButton {
                    visible: root.player?.shuffleSupported ?? false
                    iconName: (root.player?.shuffle ?? false) ? "shuffle_on" : "shuffle"
                    active: root.player?.shuffle ?? false
                    downAction: () => MprisController.toggleShuffle(root.player)
                }
                DockIconButton {
                    visible: root.player?.loopSupported ?? false
                    iconName: MprisController.loopIcon(root.player)
                    active: (root.player?.loopState ?? MprisLoopState.None) !== MprisLoopState.None
                    downAction: () => MprisController.cycleLoop(root.player)
                }
                DockIconButton {
                    id: dockMoreButton
                    visible: root.player !== null
                    iconName: "more_horiz"
                    downAction: () => dockActionsMenu.toggle()
                    MediaActionsMenu {
                        id: dockActionsMenu
                        anchorItem: dockMoreButton
                        player: root.player
                        holdsDock: true
                    }
                }
            }
        }
    }
}
