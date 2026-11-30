import QtQuick
import Quickshell
import Quickshell.Io
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

// Settings > Apps & accounts: the services the shell signs in to (Google
// Keep, Jellyfin, YouTube Music; from the General and Services pages).
ContentPage {
    id: page
    forceWidth: true

    function goTo(term) {
        const t = term.toLowerCase().trim()

        function findTarget(rootItem) {
            for (let i = 0; i < rootItem.children.length; i++) {
                let child = rootItem.children[i]
                if (child.title && child.title.toLowerCase().includes(t)) {
                    return child
                }
            }

            for (let i = 0; i < rootItem.children.length; i++) {
                let found = findTarget(rootItem.children[i])
                if (found) return found
            }
            return null
        }

        let target = findTarget(mainLayout)
        if (target) {
            let pos = target.mapToItem(mainLayout, 0, 0)
            page.contentY = Math.max(0, pos.y - 0)
        }
    }
    
    ColumnLayout {
        id: mainLayout 
        Layout.fillWidth: true   
        Layout.fillHeight: true
        spacing: 20

        // Anki in the shell (services/Anki.qml, nixbook-anki; no Anki app).
        ContentSection {
            icon: "style"
            shape: MaterialShape.Shape.PuffyDiamond
            title: "Anki"
            GroupedList {
                ConfigSwitch {
                    configKey: "anki.enable";
                    enabled: !nixManaged;
                    buttonIcon: "style"
                    text: Translation.tr("Use Anki")
                    checked: Config.options.anki.enable
                    onCheckedChanged: {
                        Config.options.anki.enable = checked;
                    }
                }
                ConfigTextArea {
                    configKey: "anki.deck";
                    shown: Config.options.anki.enable
                    enabled: !nixManaged;
                    id: ankiDeckField
                    Layout.fillWidth: true
                    fieldWidth: 220
                    buttonIcon: "style"
                    text: Translation.tr("Deck to study")
                    placeholderText: Translation.tr("All decks")
                    value: Config.options.anki.deck
                    onValueChanged: ankiDeckTimer.restart()
                    Timer {
                        id: ankiDeckTimer
                        interval: 600
                        onTriggered: Config.options.anki.deck = ankiDeckField.value.trim()
                    }
                }
                // The AnkiWeb account: the same cards and progress as Anki's
                // phone apps and ankiweb.net (services/Anki.qml signs in and
                // syncs itself; no Anki app). The password goes to AnkiWeb
                // once; only its sync key is kept, in the keyring.
                Item {
                    id: ankiWeb
                    visible: Config.options.anki.enable
                    Layout.fillWidth: true
                    implicitHeight: ankiWebColumn.implicitHeight
                    property string message: ""
                    property bool busy: false
                    property bool confirmSignOut: false
                    onVisibleChanged: Anki.watch(ankiWeb, ankiWeb.visible)
                    Component.onCompleted: Anki.watch(ankiWeb, ankiWeb.visible)
                    Component.onDestruction: Anki.watch(ankiWeb, false)
                    Timer {
                        id: confirmTimer
                        interval: 3000
                        onTriggered: ankiWeb.confirmSignOut = false
                    }
                    function signIn() {
                        if (ankiWeb.busy || !ankiEmail.text.trim() || !ankiPassword.text) return;
                        ankiWeb.busy = true;
                        ankiWeb.message = Translation.tr("Signing in…");
                        Anki.signIn(ankiEmail.text.trim(), ankiPassword.text, (err) => {
                            ankiWeb.busy = false;
                            ankiPassword.text = "";
                            ankiWeb.message = err ? err : Translation.tr("Synced");
                        });
                    }
                    ColumnLayout {
                        id: ankiWebColumn
                        anchors { left: parent.left; right: parent.right }
                        spacing: 6
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.leftMargin: 8
                            spacing: 10
                            MaterialSymbol {
                                text: Anki.signedIn ? "cloud_done" : "cloud_off"
                                iconSize: Appearance.font.pixelSize.larger
                                color: Anki.signedIn ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                            }
                            StyledText {
                                Layout.fillWidth: true
                                wrapMode: Text.Wrap
                                color: Appearance.colors.colOnSecondaryContainer
                                text: Anki.signedIn ? Translation.tr("AnkiWeb: signed in as %1").arg(Anki.user)
                                    : Translation.tr("AnkiWeb: not signed in")
                            }
                        }
                        // Signed out: email and password (a free AnkiWeb account).
                        MaterialTextField {
                            id: ankiEmail
                            visible: !Anki.signedIn
                            Layout.fillWidth: true
                            placeholderText: Translation.tr("AnkiWeb email")
                            onAccepted: ankiPassword.forceActiveFocus()
                        }
                        MaterialTextField {
                            id: ankiPassword
                            visible: !Anki.signedIn
                            Layout.fillWidth: true
                            placeholderText: Translation.tr("Password")
                            echoMode: TextInput.Password
                            onAccepted: ankiWeb.signIn()
                        }
                        ConfigRow {
                            uniform: true
                            RippleButtonWithIcon {
                                visible: !Anki.signedIn
                                enabled: !ankiWeb.busy && ankiEmail.text.trim().length > 0 && ankiPassword.text.length > 0
                                Layout.fillWidth: true
                                buttonRadius: Appearance.rounding.normal
                                materialIcon: "login"
                                mainText: Translation.tr("Sign in to AnkiWeb")
                                onClicked: ankiWeb.signIn()
                            }
                            RippleButtonWithIcon {
                                visible: Anki.signedIn
                                Layout.fillWidth: true
                                buttonRadius: Appearance.rounding.normal
                                materialIcon: "sync"
                                mainText: Anki.syncing ? Translation.tr("Syncing…") : Translation.tr("Sync now")
                                onClicked: if (!Anki.syncing) Anki.syncNow(err => ankiWeb.message = err ? Translation.tr("Sync failed: %1").arg(err) : Translation.tr("Synced"))
                            }
                            RippleButtonWithIcon {
                                visible: Anki.signedIn
                                Layout.fillWidth: true
                                buttonRadius: Appearance.rounding.normal
                                materialIcon: "logout"
                                mainText: ankiWeb.confirmSignOut ? Translation.tr("Sign out?") : Translation.tr("Sign out")
                                onClicked: {
                                    if (!ankiWeb.confirmSignOut) { ankiWeb.confirmSignOut = true; confirmTimer.restart(); return; }
                                    ankiWeb.confirmSignOut = false;
                                    Anki.signOut();
                                }
                            }
                        }
                        // Both sides changed in a way that can't be merged.
                        ConfigRow {
                            visible: Anki.conflict !== null
                            uniform: true
                            RippleButtonWithIcon {
                                Layout.fillWidth: true
                                buttonRadius: Appearance.rounding.normal
                                materialIcon: "cloud_download"
                                mainText: Translation.tr("Keep AnkiWeb's cards")
                                onClicked: Anki.fullSync(false, err => ankiWeb.message = err ? err : Translation.tr("Synced"))
                            }
                            RippleButtonWithIcon {
                                Layout.fillWidth: true
                                buttonRadius: Appearance.rounding.normal
                                materialIcon: "cloud_upload"
                                mainText: Translation.tr("Keep the cards here")
                                onClicked: Anki.fullSync(true, err => ankiWeb.message = err ? err : Translation.tr("Synced"))
                            }
                        }
                        StyledText {
                            Layout.leftMargin: 8
                            Layout.fillWidth: true
                            visible: ankiWeb.message.length > 0 || Anki.conflict !== null
                            wrapMode: Text.Wrap
                            text: Anki.conflict !== null ? Translation.tr("Your cards here and on AnkiWeb both changed in a way that can't be merged. Keep which?") : ankiWeb.message
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: Appearance.colors.colSubtext
                        }
                    }
                }
                // A self-hosted sync server instead of AnkiWeb (Anki's
                // anki-sync-server); empty: AnkiWeb. Used at the next sign-in.
                ConfigTextArea {
                    configKey: "anki.server";
                    shown: Config.options.anki.enable && !Anki.signedIn
                    enabled: !nixManaged;
                    id: ankiServerField
                    Layout.fillWidth: true
                    fieldWidth: 250
                    buttonIcon: "dns"
                    text: Translation.tr("Sync server")
                    placeholderText: "AnkiWeb"
                    value: Config.options.anki.server
                    onValueChanged: ankiServerTimer.restart()
                    Timer {
                        id: ankiServerTimer
                        interval: 600
                        onTriggered: Config.options.anki.server = ankiServerField.value.trim()
                    }
                }
                // A deck someone shared (ankiweb.net/shared, GitHub): the
                // .apkg file downloaded in the browser, imported here with
                // its sounds and pictures (no Anki app to import it with).
                ColumnLayout {
                    id: ankiImport
                    visible: Config.options.anki.enable
                    Layout.fillWidth: true
                    spacing: 4
                    property string message: ""
                    ConfigRow {
                        uniform: true
                        RippleButtonWithIcon {
                            Layout.fillWidth: true
                            enabled: !Anki.importing
                            buttonRadius: Appearance.rounding.normal
                            materialIcon: "download"
                            mainText: Anki.importing ? Translation.tr("Importing…") : Translation.tr("Import a deck (.apkg)…")
                            onClicked: Anki.pickAndImport((msg, err) => ankiImport.message = err ? err : msg)
                        }
                    }
                    StyledText {
                        Layout.leftMargin: 8
                        Layout.rightMargin: 8
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colSubtext
                        text: ankiImport.message || Translation.tr("A shared deck: download its .apkg file (ankiweb.net/shared), then import it here. Its cards come in new.")
                    }
                }
                ConfigSwitch {
                    configKey: "anki.lockScreen";
                    shown: Config.options.anki.enable
                    enabled: !nixManaged;
                    buttonIcon: "lock"
                    text: Translation.tr("A card on the lock screen")
                    checked: Config.options.anki.lockScreen
                    onCheckedChanged: {
                        Config.options.anki.lockScreen = checked;
                    }
                }
                StyledText {
                    Layout.leftMargin: 8
                    Layout.rightMargin: 8
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    color: Appearance.colors.colSubtext
                    font.pixelSize: Appearance.font.pixelSize.small
                    text: Translation.tr("Flashcards with Anki's scheduler, in the shell: no Anki app needed. Sign in to AnkiWeb to have the same cards and progress as Anki on your phone. Add the Anki desktop widget to see today's cards; Study opens the review.")
                }
            }
        }

        ContentSection {
            icon: "cloud_sync"
            shape: MaterialShape.Shape.PuffyDiamond
            title: Translation.tr("Google Keep")
            GroupedList {
                ConfigSwitch {
                    configKey: "keep.enable";
                    enabled: !nixManaged;
                    buttonIcon: "sync"
                    text: Translation.tr("Sync the notes with Google Keep")
                    checked: Config.options.keep.enable
                    onCheckedChanged: {
                        Config.options.keep.enable = checked;
                    }
                }
                ConfigRow {
                    uniform: true
                    ConfigSpinBox {
                        configKey: "keep.refreshMinutes";
                        enabled: !nixManaged;
                        icon: "timer"
                        text: Translation.tr("Every")
                        value: Config.options.keep.refreshMinutes
                        from: 5
                        to: 240
                        stepSize: 5
                        onValueChanged: {
                            Config.options.keep.refreshMinutes = value;
                        }
                    }
                }
                ConfigSwitch {
                    configKey: "keep.push";
                    enabled: !nixManaged;
                    buttonIcon: "north_east"
                    text: Translation.tr("Send the shell's new notes to Keep")
                    checked: Config.options.keep.push
                    onCheckedChanged: {
                        Config.options.keep.push = checked;
                    }
                }
                ConfigSwitch {
                    configKey: "keep.pull";
                    enabled: !nixManaged;
                    buttonIcon: "south_west"
                    text: Translation.tr("Bring Keep's new notes in")
                    checked: Config.options.keep.pull
                    onCheckedChanged: {
                        Config.options.keep.pull = checked;
                    }
                }
            }
        }

        // Jellyfin on this computer (services/Jellyfin.qml): a plain service,
        // used by watching along in the Mesh and by DAI when it is on.
        ContentSection {
            icon: "movie"
            shape: MaterialShape.Shape.Oval
            title: Translation.tr("Jellyfin")
            shown: Jellyfin.available

            JellyfinAccount {
                Layout.fillWidth: true
            }

            // services/Jellyfin.qml writes it into the player's settings.
            ConfigSpinBox {
                configKey: "ai.jellyfin.maxBitrateMbps"
                enabled: !nixManaged
                icon: "speed"
                text: Translation.tr("Streaming limit away from home, in Mbit/s (0: none, the files played as they are)")
                value: Config.options.ai.jellyfin.maxBitrateMbps
                from: 0
                to: 1000
                stepSize: 5
                onValueChanged: Config.options.ai.jellyfin.maxBitrateMbps = value
                StyledToolTip {
                    text: Translation.tr("The most this computer's player streams from a Jellyfin server that isn't on your local network (over a VPN, behind a reverse proxy); more is transcoded by the server. The player restarts when it changes.")
                }
            }
        }

        // YouTube Music in the background (services/YouTubeMusic.qml): no AI,
        // signed in with a browser's YouTube session; Last.fm scrobbling.
        ContentSection {
            icon: "queue_music"
            shape: MaterialShape.Shape.Cookie4Sided
            title: Translation.tr("YouTube Music")

            YouTubeMusicAccount {
                Layout.fillWidth: true
            }
            GroupedList {
                Layout.fillWidth: true
                ConfigSwitch {
                    configKey: "media.youtubeHistory";
                    enabled: !nixManaged;
                    buttonIcon: "history"
                    text: Translation.tr("Add what plays here to my YouTube history, with how far I got")
                    checked: Config.options.media.youtubeHistory
                    onCheckedChanged: { Config.options.media.youtubeHistory = checked }
                    StyledToolTip {
                        text: Translation.tr("Songs of the YouTube Music tab and videos of the YouTube tab: marked as played, and YouTube resumes them where you stopped")
                    }
                }
            }
        }

        // The quality YouTube videos start at in mpv (media.videoQuality,
        // which the player's quality script reads; its own menu changes it
        // for the video playing).
        ContentSection {
            icon: "high_quality"
            shape: MaterialShape.Shape.Clover4Leaf
            title: Translation.tr("YouTube videos")
            shown: Config.options.sidebar.youtubeTab || YouTubeMusic.linksAvailable

            GroupedList {
                ConfigSelectionArray {
                    configKey: "media.videoQuality";
                    enabled: !nixManaged;
                    text: Translation.tr("Quality videos start at")
                    icon: "high_quality"
                    currentValue: Config.options.media.videoQuality
                    onSelected: newValue => {
                        Config.options.media.videoQuality = newValue;
                    }
                    options: [
                        { displayName: Translation.tr("Best"), value: "best" },
                        { displayName: "2160p", value: "2160" },
                        { displayName: "1440p", value: "1440" },
                        { displayName: "1080p", value: "1080" },
                        { displayName: "720p", value: "720" },
                        { displayName: "480p", value: "480" },
                        { displayName: "360p", value: "360" }
                    ]
                }
            }
        }

        // Links to the Jellyfin server set up here play in mpv instead of
        // opening its web page (media.jellyfinLinks), where something
        // brings links here and Jellyfin is signed in.
        ContentSection {
            icon: "movie"
            shape: MaterialShape.Shape.Clover4Leaf
            title: Translation.tr("Jellyfin links")
            shown: YouTubeMusic.linksAvailable && Jellyfin.available

            GroupedList {
                ConfigSwitch {
                    configKey: "media.jellyfinLinks.enable";
                    enabled: !nixManaged;
                    buttonIcon: "open_in_new"
                    text: Translation.tr("Play links to your Jellyfin server's films and episodes in mpv, not the browser")
                    checked: Config.options.media.jellyfinLinks.enable
                    onCheckedChanged: {
                        Config.options.media.jellyfinLinks.enable = checked;
                    }
                }
                StyledText {
                    Layout.fillWidth: true
                    Layout.margins: 8
                    wrapMode: Text.WordWrap
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                    text: Jellyfin.ready
                        ? Translation.tr("Links from any app, and links opened in Zen from another site. Browsing inside Jellyfin's own web page stays in the browser.")
                        : Translation.tr("Sign in to Jellyfin above first: the links are the ones of that server.")
                }
            }
        }

        // YouTube links opened by the shell instead of the browser, on the
        // whole machine (YouTubeMusic.openLink; media.youtubeLinks, also
        // settable in Nix), shown where something brings the links here
        // (Zen's extension, the link router: YouTubeMusic.linksAvailable).
        // Off, or a kind off: those links open in the browser or app as before.
        ContentSection {
            icon: "link"
            shape: MaterialShape.Shape.Clover4Leaf
            title: Translation.tr("YouTube links")
            shown: YouTubeMusic.linksAvailable

            GroupedList {
                ConfigSwitch {
                    configKey: "media.youtubeLinks.enable";
                    enabled: !nixManaged;
                    buttonIcon: "open_in_new"
                    text: Translation.tr("Open YouTube links here instead of the browser, from every app")
                    checked: Config.options.media.youtubeLinks.enable
                    onCheckedChanged: {
                        Config.options.media.youtubeLinks.enable = checked;
                    }
                }
                ConfigSwitch {
                    configKey: "media.youtubeLinks.videos";
                    enabled: !nixManaged && Config.options.media.youtubeLinks.enable
                    buttonIcon: "smart_display"
                    text: Translation.tr("Play YouTube video links in mpv, not the browser")
                    checked: Config.options.media.youtubeLinks.videos
                    onCheckedChanged: {
                        Config.options.media.youtubeLinks.videos = checked;
                    }
                }
                ConfigSwitch {
                    configKey: "media.youtubeLinks.onPlay";
                    enabled: !nixManaged && Config.options.media.youtubeLinks.enable && Config.options.media.youtubeLinks.videos
                    buttonIcon: "play_circle"
                    text: Translation.tr("Open the video's page in the browser first, and play it in mpv when you press play there")
                    checked: Config.options.media.youtubeLinks.onPlay
                    onCheckedChanged: {
                        Config.options.media.youtubeLinks.onPlay = checked;
                    }
                }
                ConfigSwitch {
                    configKey: "media.youtubeLinks.music";
                    enabled: !nixManaged && Config.options.media.youtubeLinks.enable
                    buttonIcon: "queue_music"
                    text: Translation.tr("Play YouTube Music song and playlist links in the background player")
                    checked: Config.options.media.youtubeLinks.music
                    onCheckedChanged: {
                        Config.options.media.youtubeLinks.music = checked;
                    }
                }
                ConfigSwitch {
                    configKey: "media.youtubeLinks.openPanel";
                    enabled: !nixManaged && Config.options.media.youtubeLinks.enable && Config.options.media.youtubeLinks.music
                    buttonIcon: "right_panel_open"
                    text: Translation.tr("Open the right panel on the YouTube Music tab when one plays")
                    checked: Config.options.media.youtubeLinks.openPanel
                    onCheckedChanged: {
                        Config.options.media.youtubeLinks.openPanel = checked;
                    }
                }
            }
        }
    }
}
