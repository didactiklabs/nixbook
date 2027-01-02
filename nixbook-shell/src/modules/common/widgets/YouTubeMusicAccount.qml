import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// YouTube Music (services/YouTubeMusic.qml): signing in with the YouTube
// session of a browser, what to do first when there is none, and Last.fm
// scrobbling (Dux Music's sign-in). In Settings > Apps & accounts >
// YouTube Music and in the right sidebar's YouTube Music tab while signed out.
ColumnLayout {
    id: root
    spacing: 6
    // Shorter texts (the sidebar tab).
    property bool compact: false
    // Last.fm is about songs: not shown with the videos.
    property bool scrobbling: true

    component SmallButton: RippleButtonWithIcon {
        buttonRadius: Appearance.rounding.small
    }

    property bool busy: false
    property string status: ""
    property bool statusError: false
    // The browsers with a YouTube login; "" = the
    // most recent.
    property var browsers: []
    property string browser: ""
    // {on, user}
    property var lastfm: ({})
    // The Last.fm page is open: waiting for "I've allowed it".
    property bool lastfmPending: false

    function say(text, error) {
        root.status = text;
        root.statusError = !!error;
    }
    function refreshBrowsers() {
        YouTubeMusic.browsers((ok, answer) => root.browsers = ok ? (answer.browsers ?? []) : []);
    }
    function refreshLastfm() {
        YouTubeMusic.lastfm("status", (ok, answer) => {
            if (ok) root.lastfm = answer;
        });
    }
    Component.onCompleted: {
        YouTubeMusic.refresh();
        root.refreshBrowsers();
        root.refreshLastfm();
    }

    StyledText {
        Layout.fillWidth: true
        visible: !root.compact
        wrapMode: Text.WordWrap
        color: Appearance.colors.colSubtext
        text: Translation.tr("Your YouTube Music playlists in the right sidebar's YouTube Music tab, played by Dux Music: one queue for its app and the panel, which goes on with the app closed. It signs in with the YouTube session of your browser, which stays in your keyring.")
    }

    // -- YouTube -------------------------------------------------------------
    StyledText {
        Layout.fillWidth: true
        visible: YouTubeMusic.signedIn
        wrapMode: Text.WordWrap
        text: YouTubeMusic.state?.browser
            ? Translation.tr("Signed in as %1 (the session of %2).").arg(YouTubeMusic.account).arg(YouTubeMusic.state.browser)
            : Translation.tr("Signed in as %1.").arg(YouTubeMusic.account)
    }
    // Not signed in: what to do first.
    StyledText {
        Layout.fillWidth: true
        visible: !YouTubeMusic.signedIn
        wrapMode: Text.WordWrap
        textFormat: Text.StyledText
        text: Translation.tr("<b>1.</b> Sign in to YouTube Music in your browser (Zen, Firefox, Chrome, Brave, Vivaldi, Edge…).<br><b>2.</b> Then click <b>Use my browser's session</b>: this computer uses that session (it stays in your keyring).")
    }
    // Which one, when several have a login.
    Flow {
        Layout.fillWidth: true
        visible: !YouTubeMusic.signedIn && root.browsers.length > 1
        spacing: 6
        Repeater {
            model: ["", ...root.browsers]
            delegate: RippleButton {
                id: chip
                required property string modelData
                implicitHeight: 28
                implicitWidth: chipText.implicitWidth + 20
                buttonRadius: Appearance.rounding.full
                toggled: root.browser === chip.modelData
                onClicked: root.browser = chip.modelData
                contentItem: StyledText {
                    id: chipText
                    horizontalAlignment: Text.AlignHCenter
                    text: chip.modelData === "" ? Translation.tr("The most recent") : chip.modelData
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: chip.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                }
            }
        }
    }
    Flow {
        Layout.fillWidth: true
        spacing: 6
        SmallButton {
            visible: !YouTubeMusic.signedIn
            materialIcon: "open_in_new"
            mainText: Translation.tr("Open YouTube Music")
            onClicked: AppLaunch.openUrl("https://music.youtube.com")
        }
        SmallButton {
            enabled: !root.busy
            materialIcon: YouTubeMusic.signedIn ? "sync" : "login"
            mainText: root.busy ? Translation.tr("Reading the session…")
                : YouTubeMusic.signedIn ? Translation.tr("Read the session again") : Translation.tr("Use my browser's session")
            onClicked: {
                root.busy = true;
                root.say("", false);
                YouTubeMusic.login(root.browser, (ok, answer) => {
                    root.busy = false;
                    root.refreshBrowsers();
                    root.say(ok ? Translation.tr("Signed in as %1 (the session of %2).").arg(answer.account).arg(answer.browser)
                        : (answer?.error ?? ""), !ok);
                });
            }
        }
        SmallButton {
            visible: YouTubeMusic.signedIn
            enabled: !root.busy
            materialIcon: "logout"
            mainText: Translation.tr("Sign out")
            onClicked: YouTubeMusic.forget(() => root.say(Translation.tr("Signed out: the session is out of the keyring (your browser stays signed in)."), false))
        }
    }

    // -- Last.fm --------------------------------------------------------------
    StyledText {
        Layout.fillWidth: true
        Layout.topMargin: 6
        visible: root.scrobbling
        text: Translation.tr("Last.fm")
        font.weight: Font.DemiBold
        color: Appearance.colors.colOnLayer1
    }
    StyledText {
        Layout.fillWidth: true
        visible: root.scrobbling
        wrapMode: Text.WordWrap
        color: root.lastfm.on ? Appearance.colors.colOnLayer1 : Appearance.colors.colSubtext
        text: root.lastfm.on ? Translation.tr("Scrobbling to Last.fm as %1.").arg(root.lastfm.user || "?")
            : root.lastfmPending ? Translation.tr("Allow Dux Music on the Last.fm page that just opened in your browser, then click I've allowed it.")
            : Translation.tr("Songs played here can be scrobbled to your Last.fm profile: sign in once.")
    }
    Flow {
        Layout.fillWidth: true
        visible: root.scrobbling
        spacing: 6
        SmallButton {
            visible: !root.lastfm.on && !root.lastfmPending
            enabled: !root.busy
            materialIcon: "login"
            mainText: Translation.tr("Sign in to Last.fm")
            onClicked: {
                root.busy = true;
                YouTubeMusic.lastfm("start", (ok, answer) => {
                    root.busy = false;
                    root.lastfmPending = ok;
                    root.say(ok ? "" : (answer?.error ?? ""), !ok);
                });
            }
        }
        SmallButton {
            visible: root.lastfmPending
            enabled: !root.busy
            materialIcon: "check"
            mainText: Translation.tr("I've allowed it")
            onClicked: {
                root.busy = true;
                YouTubeMusic.lastfm("finish", (ok, answer) => {
                    root.busy = false;
                    if (ok) root.lastfmPending = false;
                    root.say(ok ? Translation.tr("Scrobbling to Last.fm as %1.").arg(answer.user || "?") : (answer?.error ?? ""), !ok);
                    root.refreshLastfm();
                });
            }
        }
        SmallButton {
            visible: root.lastfmPending
            materialIcon: "close"
            mainText: Translation.tr("Cancel")
            onClicked: root.lastfmPending = false
        }
        SmallButton {
            visible: root.lastfm.on === true
            materialIcon: "logout"
            mainText: Translation.tr("Sign out of Last.fm")
            onClicked: YouTubeMusic.lastfm("forget", () => root.refreshLastfm())
        }
    }

    StyledText {
        Layout.fillWidth: true
        visible: root.status !== ""
        wrapMode: Text.WordWrap
        color: root.statusError ? Appearance.m3colors.m3error : Appearance.colors.colSubtext
        text: root.status
    }
}
