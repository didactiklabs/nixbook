pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.functions
import qs.services
import QtQuick
import QtQuick.Layouts

/**
 * The party you are in (services/Party.qml), on top of the YouTube and
 * YouTube Music tabs: who is there, what plays, its controls (everyone's),
 * this computer's volume, the invite link. Out of one: what is being waited
 * for, and your parties someone is in.
 */
Rectangle {
    id: root

    readonly property var room: Party.room
    readonly property var others: Party.active ? [] : Party.open
    property bool copied: false

    visible: Party.enabled && (Party.active || Party.busy !== "" || Party.error !== "" || root.others.length > 0)
    implicitHeight: col.implicitHeight + 16
    radius: Appearance.rounding.small
    color: Appearance.colors.colLayer2

    onVisibleChanged: root.copied = false
    function copy() {
        Party.copyInvite(ok => {
            root.copied = ok;
            copiedOff.restart();
        });
    }
    Timer {
        id: copiedOff
        interval: 2500
        onTriggered: root.copied = false
    }

    component PartyButton: RippleButton {
        id: button
        property string symbol
        property string tip
        implicitWidth: 34
        implicitHeight: 34
        buttonRadius: Appearance.rounding.full
        colBackground: ColorUtils.transparentize(Appearance.colors.colLayer1Hover, 1)
        contentItem: MaterialSymbol {
            horizontalAlignment: Text.AlignHCenter
            text: button.symbol
            iconSize: Appearance.font.pixelSize.huge
            color: Appearance.colors.colOnLayer2
        }
        StyledToolTip {
            text: button.tip
        }
    }
    component PartyText: StyledText {
        Layout.fillWidth: true
        elide: Text.ElideRight
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colSubtext
    }

    ColumnLayout {
        id: col
        anchors.fill: parent
        anchors.margins: 8
        spacing: 2

        RowLayout {
            Layout.fillWidth: true
            visible: Party.active || Party.busy !== ""
            spacing: 6
            MaterialSymbol {
                visible: Party.busy === ""
                text: "groups"
                iconSize: Appearance.font.pixelSize.large
                color: Appearance.colors.colPrimary
            }
            MaterialLoadingIndicator {
                implicitSize: 18
                visible: Party.busy !== ""
                loading: visible
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                StyledText {
                    Layout.fillWidth: true
                    text: Party.busy === "linking" ? Translation.tr("Accept in your browser") : Party.busy !== "" ? Translation.tr("Starting a party…")
                        : root.room?.media?.title || Translation.tr("Nothing plays yet: add a video or a song")
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnLayer2
                }
                PartyText {
                    readonly property var waited: (root.room?.members ?? []).filter(m => m.state === "loading").map(m => m.name)
                    text: Party.busy !== "" ? "" : root.copied ? Translation.tr("Invite link copied")
                        : root.room?.playing && !root.room?.running && waited.length > 0 ? Translation.tr("Waiting for %1").arg(waited.join(", "))
                        : Party.people.length > 1 ? Translation.tr("With %1").arg(Party.people.join(", "))
                        : Translation.tr("Only you so far: send the invite link")
                    visible: text !== ""
                }
            }
            PartyButton {
                visible: Party.active
                symbol: "person_add"
                tip: Translation.tr("Copy the invite link")
                onClicked: root.copy()
            }
            PartyButton {
                visible: Party.active && !!root.room?.media
                symbol: root.room?.playing ? "pause" : "play_arrow"
                tip: root.room?.playing ? Translation.tr("Pause for everyone") : Translation.tr("Play for everyone")
                onClicked: Party.toggle()
            }
            PartyButton {
                visible: Party.active && (root.room?.queue ?? []).length > 0
                symbol: "skip_next"
                tip: Translation.tr("Next: %1").arg(root.room?.queue?.[0]?.title ?? "")
                onClicked: Party.tell("next")
            }
            PartyButton {
                visible: Party.active || Party.busy === "linking"
                symbol: Party.active ? "logout" : "close"
                tip: Party.active ? Translation.tr("Leave the party") : Translation.tr("Cancel")
                onClicked: Party.active ? Party.leave() : Party.cancelLink()
            }
        }

        // A film: which of your Jellyfin apps shows it.
        PartyText {
            visible: Party.film !== null
            text: ({
                    none: (Party.film?.open ?? []).length > 0 ? Translation.tr("Where do you watch?") : Translation.tr("Open Jellyfin on your TV, phone or computer"),
                    waiting: Translation.tr("Open Jellyfin on %1").arg(Party.film?.want ?? ""),
                    open: Translation.tr("Joining…"),
                    joined: Translation.tr("Playing on %1").arg(Party.film?.want ?? ""),
                    shut: Translation.tr("You closed the film: play opens it again"),
                    left: Translation.tr("You left from your app. Choose it again to come back."),
                    denied: Translation.tr("Your Jellyfin account can't see this film"),
                    account: Translation.tr("Sign in to Jellyfin once first")
                })[Party.film?.status ?? ""] ?? ""
            wrapMode: Text.WordWrap
        }
        Flow {
            Layout.fillWidth: true
            visible: Party.film !== null && (Party.film?.open ?? []).length > 0
            spacing: 4
            Repeater {
                model: [...new Set((Party.film?.open ?? []).map(d => d.name))]
                delegate: RippleButton {
                    id: device
                    required property string modelData
                    toggled: Party.film?.want === device.modelData
                    implicitHeight: 28
                    implicitWidth: deviceName.implicitWidth + 20
                    buttonRadius: Appearance.rounding.full
                    colBackground: Appearance.colors.colLayer3
                    onClicked: Party.watchOn(device.toggled ? "" : device.modelData)
                    contentItem: StyledText {
                        id: deviceName
                        horizontalAlignment: Text.AlignHCenter
                        text: device.modelData
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: device.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
                    }
                }
            }
        }

        // Reactions: over what plays, for everyone.
        RowLayout {
            Layout.fillWidth: true
            visible: Party.active && !!root.room?.media
            spacing: 0
            Repeater {
                model: Party.reactions
                delegate: RippleButton {
                    id: reaction
                    required property string modelData
                    Layout.fillWidth: true
                    implicitHeight: 32
                    buttonRadius: Appearance.rounding.full
                    colBackground: ColorUtils.transparentize(Appearance.colors.colLayer1Hover, 1)
                    onClicked: Party.react(reaction.modelData)
                    contentItem: StyledText {
                        horizontalAlignment: Text.AlignHCenter
                        text: reaction.modelData
                        font.family: "Noto Color Emoji"
                        font.pixelSize: Appearance.font.pixelSize.larger
                    }
                }
            }
        }

        // This computer's volume only.
        RowLayout {
            id: volumeRow
            Layout.fillWidth: true
            visible: Party.player !== null
            spacing: 6
            readonly property real volume: MprisController.playerVolume(Party.player)
            readonly property bool muted: MprisController.playerMuted(Party.player)
            PartyButton {
                symbol: volumeRow.muted ? "volume_off" : volumeRow.volume < 0.5 ? "volume_down" : "volume_up"
                tip: volumeRow.muted ? Translation.tr("Unmute") : Translation.tr("Mute")
                onClicked: MprisController.togglePlayerMute(Party.player)
            }
            StyledSlider {
                Layout.fillWidth: true
                configuration: StyledSlider.Configuration.XS
                from: 0
                to: 1
                value: volumeRow.volume
                onMoved: YouTubeMusic.setVideoVolume(value)
            }
            StyledText {
                Layout.preferredWidth: 38
                horizontalAlignment: Text.AlignRight
                text: `${Math.round(volumeRow.volume * 100)}%`
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
        }

        Repeater {
            model: root.others
            delegate: RowLayout {
                id: other
                required property var modelData
                Layout.fillWidth: true
                spacing: 6
                MaterialSymbol {
                    text: "groups"
                    iconSize: Appearance.font.pixelSize.large
                    color: Appearance.colors.colPrimary
                }
                PartyText {
                    text: `${other.modelData.name} · ${other.modelData.people.join(", ")}`
                    color: Appearance.colors.colOnLayer2
                }
                PartyButton {
                    symbol: "login"
                    tip: Translation.tr("Join the party")
                    onClicked: Party.join(other.modelData.id)
                }
            }
        }

        PartyText {
            visible: Party.error !== ""
            text: Party.error
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
            color: Appearance.m3colors.m3error
        }
    }
}
