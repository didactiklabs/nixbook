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

    ColumnLayout {
        id: mainLayout 
        Layout.fillWidth: true   
        Layout.fillHeight: true
        spacing: 20

        // Anki (services/Anki.qml): the Anki app through AnkiConnect.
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
                // The AnkiWeb account: your cards on Anki's phone apps and
                // ankiweb.net. Signing in happens in Anki's own window.
                Item {
                    id: ankiWeb
                    visible: Config.options.anki.enable
                    Layout.fillWidth: true
                    implicitHeight: ankiWebColumn.implicitHeight
                    property string message: ""
                    property bool confirmSignOut: false
                    // Asked while this is on screen.
                    readonly property bool onScreen: ObjectUtils.shown(ankiWeb)
                    onOnScreenChanged: Anki.watch(ankiWeb, ankiWeb.onScreen)
                    Component.onCompleted: Anki.watch(ankiWeb, ankiWeb.onScreen)
                    Component.onDestruction: Anki.watch(ankiWeb, false)
                    Timer {
                        id: confirmTimer
                        interval: 3000
                        onTriggered: ankiWeb.confirmSignOut = false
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
                                text: !Anki.connected ? Translation.tr("Open Anki to see your AnkiWeb account")
                                    : Anki.signedIn ? Translation.tr("AnkiWeb: signed in as %1").arg(Anki.account.user)
                                    : Anki.accountSupported ? Translation.tr("AnkiWeb: not signed in")
                                    : Translation.tr("Sign in to AnkiWeb in Anki: Tools > Preferences > Syncing")
                            }
                        }
                        ConfigRow {
                            uniform: true
                            RippleButtonWithIcon {
                                visible: !Anki.signedIn && (Anki.accountSupported || !Anki.connected)
                                Layout.fillWidth: true
                                buttonRadius: Appearance.rounding.normal
                                materialIcon: "login"
                                mainText: Anki.connected ? Translation.tr("Sign in to AnkiWeb") : Translation.tr("Open Anki")
                                onClicked: Anki.connected ? Anki.signIn() : Anki.open()
                            }
                            RippleButtonWithIcon {
                                visible: Anki.signedIn || (Anki.connected && !Anki.accountSupported)
                                Layout.fillWidth: true
                                buttonRadius: Appearance.rounding.normal
                                materialIcon: "sync"
                                mainText: Anki.syncing ? Translation.tr("Syncing…") : Translation.tr("Sync now")
                                onClicked: if (!Anki.syncing) Anki.syncNow(err => ankiWeb.message = err ? Translation.tr("Sync failed: %1").arg(Anki.errorText(err)) : Translation.tr("Synced"))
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
                        StyledText {
                            Layout.leftMargin: 8
                            visible: ankiWeb.message.length > 0
                            text: ankiWeb.message
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: Appearance.colors.colSubtext
                        }
                    }
                }
                // A deck someone shared (ankiweb.net/shared, GitHub): the
                // .apkg file downloaded in the browser, handed to Anki
                // (its sounds and pictures too, cards new).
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
                    text: Translation.tr("Add the Anki desktop widget to see today's cards and study them. The shell talks to Anki through its AnkiConnect add-on (code 2055492159), which comes with nixbook's desktop apps. Learning Japanese uses it too.")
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
        // used by the right sidebar's Jellyfin tab and by DAI when it is on.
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

        // SparkyFitness (services/SparkyFitness.qml): the user's self-hosted
        // fitness tracker, for the Activity and Nutrition desktop widgets and
        // DAI's tools. Its address is a setting (sparkyFitness.url); the API
        // key goes to the keyring (`sparkyfitness-mcp credentials save`, on
        // stdin), checked on the server first.
        ContentSection {
            id: sparky
            icon: "fitness_center"
            shape: MaterialShape.Shape.Cookie4Sided
            title: Translation.tr("SparkyFitness")
            shown: SparkyFitness.available

            // {has_key, key_source: env|file|keyring|null, url}
            property var conn: ({})
            property string status: ""
            property bool busy: false
            readonly property string url: sparkyUrl.value.trim().replace(/\/+$/, "")
            readonly property bool canCheck: !sparky.busy && sparky.url !== "" && (sparkyKey.text !== "" || sparky.conn.has_key === true)

            function readStatus() {
                SparkyFitness.credentialsStatus((ok, answer) => sparky.conn = ok ? answer : {});
            }
            function said(ok, answer, verb) {
                sparky.busy = false;
                sparkyKey.text = "";
                if (!ok) {
                    sparky.status = answer?.error ?? Translation.tr("Couldn't run the SparkyFitness helper");
                    return;
                }
                sparky.readStatus();
                sparky.status = answer.readOnly
                    ? Translation.tr("%1: connected, %2 tools, read-only key (DAI can read but not log)").arg(answer.server).arg(answer.tools)
                    : Translation.tr("%1: connected, %2 tools").arg(answer.server).arg(answer.tools);
            }
            Component.onCompleted: sparky.readStatus()

            GroupedList {
                ConfigSwitch {
                    configKey: "sparkyFitness.enable";
                    enabled: !nixManaged;
                    buttonIcon: "fitness_center"
                    text: Translation.tr("Use SparkyFitness")
                    checked: Config.options.sparkyFitness.enable
                    onCheckedChanged: {
                        Config.options.sparkyFitness.enable = checked;
                    }
                }
                ConfigTextArea {
                    id: sparkyUrl
                    configKey: "sparkyFitness.url";
                    shown: Config.options.sparkyFitness.enable
                    enabled: !nixManaged;
                    Layout.fillWidth: true
                    fieldWidth: 320
                    buttonIcon: "dns"
                    text: Translation.tr("SparkyFitness address")
                    placeholderText: Translation.tr("e.g. https://fitness.example.org")
                    value: Config.options.sparkyFitness.url
                    Connections {
                        target: sparkyUrl.textArea
                        function onEditingFinished() {
                            if (!sparkyUrl.nixManaged) Config.options.sparkyFitness.url = sparky.url
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                visible: Config.options.sparkyFitness.enable
                spacing: 6

                StyledText {
                    Layout.fillWidth: true
                    visible: ["env", "file"].includes(sparky.conn.key_source ?? "")
                    wrapMode: Text.WordWrap
                    color: Appearance.colors.colSubtext
                    text: Translation.tr("API key: set outside the shell (SPARKYFITNESS_API_KEY or its file).")
                }
                MaterialTextField {
                    id: sparkyKey
                    Layout.fillWidth: true
                    visible: !["env", "file"].includes(sparky.conn.key_source ?? "")
                    placeholderText: sparky.conn.has_key
                        ? Translation.tr("API key (saved: leave empty to keep it)")
                        : Translation.tr("API key")
                    echoMode: TextInput.Password
                    onAccepted: if (sparky.canCheck) sparkySave.clicked()
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: 6
                    RippleButtonWithIcon {
                        id: sparkySave
                        buttonRadius: Appearance.rounding.small
                        enabled: sparky.canCheck
                        materialIcon: "link"
                        mainText: sparky.busy ? Translation.tr("Checking…") : Translation.tr("Save and check")
                        onClicked: {
                            sparky.busy = true;
                            sparky.status = "";
                            SparkyFitness.saveCredentials(sparky.url, sparkyKey.text, (ok, answer) => sparky.said(ok, answer));
                        }
                    }
                    RippleButtonWithIcon {
                        buttonRadius: Appearance.rounding.small
                        visible: sparky.conn.has_key === true
                        enabled: !sparky.busy && SparkyFitness.url !== ""
                        materialIcon: "network_check"
                        mainText: Translation.tr("Test")
                        onClicked: {
                            sparky.busy = true;
                            SparkyFitness.testCredentials((ok, answer) => sparky.said(ok, answer));
                        }
                    }
                    RippleButtonWithIcon {
                        buttonRadius: Appearance.rounding.small
                        visible: SparkyFitness.url !== ""
                        materialIcon: "open_in_new"
                        mainText: Translation.tr("Open SparkyFitness")
                        onClicked: SparkyFitness.open("")
                    }
                    RippleButtonWithIcon {
                        buttonRadius: Appearance.rounding.small
                        visible: sparky.conn.key_source === "keyring"
                        enabled: !sparky.busy
                        materialIcon: "key_off"
                        mainText: Translation.tr("Forget the key")
                        onClicked: SparkyFitness.forget((ok, answer) => {
                            sparky.readStatus();
                            sparky.status = ok ? Translation.tr("Forgotten.") : (answer?.error ?? "");
                        })
                    }
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: sparky.status.length > 0
                    wrapMode: Text.WordWrap
                    text: sparky.status
                }
                StyledText {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    color: Appearance.colors.colSubtext
                    text: Translation.tr("The address is your SparkyFitness web app's; make an API key there in Settings > API keys (a read-only one shows the widgets but can't add water). Then add the Activity and Nutrition desktop widgets, and ask DAI about your food and workouts (Settings > Assistant > Apps it can use).")
                }
            }
        }

        // Dawarich: a self-hosted server as DAI's tools (dawarich-mcp). Its
        // address is a setting (dawarich.url), its API key in the keyring.
        ContentSection {
            icon: "location_on"
            shape: MaterialShape.Shape.Cookie6Sided
            title: Translation.tr("Dawarich")
            shown: Ai.assistantMcpServers.dawarich !== undefined

            GroupedList {
                ConfigSwitch {
                    configKey: "dawarich.enable"
                    enabled: !nixManaged
                    buttonIcon: "location_on"
                    text: Translation.tr("Let DAI use Dawarich")
                    checked: Config.options.dawarich.enable
                    onCheckedChanged: {
                        Config.options.dawarich.enable = checked;
                    }
                }
                ConfigTextArea {
                    id: dawarichUrl
                    configKey: "dawarich.url"
                    shown: Config.options.dawarich.enable
                    enabled: !nixManaged
                    Layout.fillWidth: true
                    fieldWidth: 320
                    buttonIcon: "dns"
                    text: Translation.tr("Dawarich address")
                    placeholderText: "https://dawarich.example.org"
                    value: Config.options.dawarich.url
                    readonly property string typed: dawarichUrl.value.trim().replace(/\/+$/, "")
                    Connections {
                        target: dawarichUrl.textArea
                        function onEditingFinished() {
                            if (!dawarichUrl.nixManaged) Config.options.dawarich.url = dawarichUrl.typed;
                        }
                    }
                }
            }

            McpServerAccount {
                Layout.fillWidth: true
                visible: Config.options.dawarich.enable
                server: "dawarich"
                title: "Dawarich"
                url: dawarichUrl.typed
                onAccepted: url => {
                    if (!dawarichUrl.nixManaged) Config.options.dawarich.url = url;
                }
                hint: Translation.tr("Copy your API key from your account page in Dawarich. DAI can then tell you where you were, and add or correct visits, places, trips and notes; it asks you before deleting anything.")
            }
        }

        // AirTrail: a self-hosted server as DAI's tools (airtrail-mcp). Its
        // address is a setting (airtrail.url), its API key in the keyring.
        ContentSection {
            icon: "flight"
            shape: MaterialShape.Shape.Cookie7Sided
            title: Translation.tr("AirTrail")
            shown: Ai.assistantMcpServers.airtrail !== undefined

            GroupedList {
                ConfigSwitch {
                    configKey: "airtrail.enable"
                    enabled: !nixManaged
                    buttonIcon: "flight"
                    text: Translation.tr("Let DAI use AirTrail")
                    checked: Config.options.airtrail.enable
                    onCheckedChanged: {
                        Config.options.airtrail.enable = checked;
                    }
                }
                ConfigTextArea {
                    id: airtrailUrl
                    configKey: "airtrail.url"
                    shown: Config.options.airtrail.enable
                    enabled: !nixManaged
                    Layout.fillWidth: true
                    fieldWidth: 320
                    buttonIcon: "dns"
                    text: Translation.tr("AirTrail address")
                    placeholderText: "https://airtrail.example.org"
                    value: Config.options.airtrail.url
                    readonly property string typed: airtrailUrl.value.trim().replace(/\/+$/, "")
                    Connections {
                        target: airtrailUrl.textArea
                        function onEditingFinished() {
                            if (!airtrailUrl.nixManaged) Config.options.airtrail.url = airtrailUrl.typed;
                        }
                    }
                }
            }

            McpServerAccount {
                Layout.fillWidth: true
                visible: Config.options.airtrail.enable
                server: "airtrail"
                title: "AirTrail"
                url: airtrailUrl.typed
                onAccepted: url => {
                    if (!airtrailUrl.nixManaged) Config.options.airtrail.url = url;
                }
                hint: Translation.tr("Make a key in AirTrail: Settings > Security > API Keys, with full access so DAI can add and correct flights (a read-only one lets it look). It asks you before deleting anything.")
            }
        }

        // Paperless: a self-hosted server as DAI's tools (paperless-mcp). Its
        // address is a setting (paperless.url), its API key (a token,
        // in Paperless) in the keyring.
        ContentSection {
            icon: "description"
            shape: MaterialShape.Shape.Cookie7Sided
            title: Translation.tr("Paperless")
            shown: Ai.assistantMcpServers.paperless !== undefined

            GroupedList {
                ConfigSwitch {
                    configKey: "paperless.enable"
                    enabled: !nixManaged
                    buttonIcon: "description"
                    text: Translation.tr("Let DAI use Paperless")
                    checked: Config.options.paperless.enable
                    onCheckedChanged: {
                        Config.options.paperless.enable = checked;
                    }
                }
                ConfigTextArea {
                    id: paperlessUrl
                    configKey: "paperless.url"
                    shown: Config.options.paperless.enable
                    enabled: !nixManaged
                    Layout.fillWidth: true
                    fieldWidth: 380
                    buttonIcon: "dns"
                    text: Translation.tr("Paperless address")
                    placeholderText: "https://paperless.example.org"
                    value: Config.options.paperless.url
                    readonly property string typed: paperlessUrl.value.trim().replace(/\/+$/, "")
                    Connections {
                        target: paperlessUrl.textArea
                        function onEditingFinished() {
                            if (!paperlessUrl.nixManaged) Config.options.paperless.url = paperlessUrl.typed;
                        }
                    }
                }
            }

            McpServerAccount {
                Layout.fillWidth: true
                visible: Config.options.paperless.enable
                server: "paperless"
                title: "Paperless"
                url: paperlessUrl.typed
                onAccepted: url => {
                    if (!paperlessUrl.nixManaged) Config.options.paperless.url = url;
                }
                hint: Translation.tr("Copy your key in Paperless: your user menu > My Profile > API Auth Token. DAI can then find and read your documents, file new ones, and sort and tag them; it asks you before deleting, emailing or sharing one.")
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
                    configKey: "media.duxMusic";
                    shown: YouTubeMusic.duxAvailable || Config.options.media.duxMusic
                    enabled: !nixManaged;
                    buttonIcon: "queue_music"
                    text: Translation.tr("Play music with Dux Music")
                    checked: Config.options.media.duxMusic
                    onCheckedChanged: { Config.options.media.duxMusic = checked }
                    StyledToolTip {
                        text: Translation.tr("One player for the Dux Music app and this panel: what you start in one is managed in the other, and goes on with the app closed")
                    }
                }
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

        // Watching and listening together (services/Party.qml).
        ContentSection {
            icon: "groups"
            shape: MaterialShape.Shape.Flower
            title: Translation.tr("RPCU Party")

            StyledText {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                color: Appearance.colors.colSubtext
                text: Translation.tr("YouTube videos and songs with friends, in time with each other: the button on a video or a song starts a party and copies its invite link. They need only a browser.")
            }
            GroupedList {
                Layout.fillWidth: true
                ConfigSwitch {
                    configKey: "media.party.enable";
                    enabled: !nixManaged;
                    buttonIcon: "group_add"
                    text: Translation.tr("Watch and listen together")
                    checked: Config.options.media.party.enable
                    onCheckedChanged: { Config.options.media.party.enable = checked }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                visible: Party.enabled
                spacing: 8
                Component.onCompleted: Party.refresh(true)
                StyledText {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: Party.busy === "linking" ? Translation.tr("Accept in your browser") : Party.linked ? Translation.tr("Signed in as %1.").arg(Party.account)
                        : Translation.tr("Not signed in on this computer")
                }
                RippleButtonWithIcon {
                    buttonRadius: Appearance.rounding.small
                    materialIcon: Party.linked ? "open_in_new" : "login"
                    mainText: Party.linked ? Translation.tr("Open RPCU Party") : Translation.tr("Sign in")
                    enabled: Party.busy === ""
                    onClicked: Party.linked ? AppLaunch.openUrl(Party.server) : Party.link()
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
