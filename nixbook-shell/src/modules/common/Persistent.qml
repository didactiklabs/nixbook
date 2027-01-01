pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    property alias states: persistentStatesJsonAdapter
    property string fileDir: Directories.state
    property string fileName: "states.json"
    property string filePath: `${root.fileDir}/${root.fileName}`

    property bool ready: false
    // A new niri session (its IPC socket path is per instance), not just
    // a shell restart: the lock screen's launch-on-startup keys off it.
    property string previousSessionSignature: ""
    property bool isNewSession: previousSessionSignature !== states.sessionSignature

    onReadyChanged: {
        root.previousSessionSignature = root.states.sessionSignature
        root.states.sessionSignature = Quickshell.env("NIRI_SOCKET") || ""
    }

    Timer {
        id: fileReloadTimer
        interval: 100
        repeat: false
        onTriggered: {
            persistentStatesFileView.reload()
        }
    }

    Timer {
        id: fileWriteTimer
        interval: 100
        repeat: false
        onTriggered: {
            persistentStatesFileView.writeAdapter()
        }
    }

    FileView {
        id: persistentStatesFileView
        path: root.filePath

        watchChanges: true
        onFileChanged: fileReloadTimer.restart()
        onAdapterUpdated: fileWriteTimer.restart()
        onLoaded: root.ready = true
        onLoadFailed: error => {
            console.log("Failed to load persistent states file:", error);
            if (error == FileViewError.FileNotFound) {
                fileWriteTimer.restart();
            }
        }

        adapter: JsonAdapter {
            id: persistentStatesJsonAdapter

            property string sessionSignature: ""

            // One-time settings migrations already applied (Config.qml).
            property JsonObject migrations: JsonObject {
                property bool screenshotSavePath: false
                property bool appCommands: false
                property bool sidebarIconNoGemini: false
                property bool dedupWindow: false
                property bool jellyfinOff: false
                property bool seerrOff: false
                property bool metaModels: false
                property bool barDockDefaults: false
                property bool musicRecognitionRemoved: false
                property bool meshRemoved: false
                property bool interFont: false
                property bool barHugDefaults: false
                property bool widgetsPeekToggle: false
                property bool notificationButton: false
                property bool japanesePeek: false
                property bool japaneseSwitch: false
                property bool duxFiles: false
            }

            // Automatic updates (UpdateState): the run started on its own
            // (its target revision and when, to tell its result from a manual
            // run's), a revision whose update failed (not retried on its own),
            // the last result seen, and when the remote revision was first
            // seen (the wait when main's build can't be asked).
            property JsonObject appearance: JsonObject {
                // The period whose look was put on last (DayNight.qml).
                property string dayNight: ""
            }
            property JsonObject updates: JsonObject {
                property string autoTarget: ""
                property real autoStartedAt: 0
                property string failedRev: ""
                property real lastFinished: 0
                property string seenRev: ""
                property real seenAt: 0
            }

            property JsonObject ai: JsonObject {
                property string model: "config-assistant"
                // Claude's words the user has seen (Initiative.markRead), the
                // last 300 ids: what is unread gets a small bubble, also
                // after a restart; what was read doesn't come back.
                property list<string> initiativeRead: []
            }

            property JsonObject cheatsheet: JsonObject {
                property int tabIndex: 0
            }

            property JsonObject sidebar: JsonObject {
                // The right sidebar's page (SidebarTabs).
                property string tab: "overview"
                // The left sidebar pinned (Ctrl+P), and open while pinned:
                // it opens pinned again after a restart or reboot, on the
                // monitor it was pinned on (output name, e.g. "eDP-1").
                property JsonObject left: JsonObject {
                    property bool pinned: false
                    property bool open: false
                    property string screen: ""
                    // Closed with its key while pinned (Mod+Space): unpinned
                    // for now, pinned again when that key opens it.
                    property bool parked: false
                }
                // The right sidebar's controls folded to one row of toggles,
                // the room left to the page under them.
                property bool controlsFolded: false
                // The same while it is pinned and slim.
                property bool controlsFoldedSlim: true
                // The page last shown of each tab with several (SidebarTabs).
                property string mediaPage: "youtubeMusic"
                property string taskPage: "todo"
                // The right sidebar pinned (the header's pin, Ctrl+P), on the
                // monitor it was pinned on: always open, it comes back so.
                property JsonObject right: JsonObject {
                    property bool pinned: false
                    property string screen: ""
                    // Closed with its key while pinned (Mod+N): unpinned for
                    // now, pinned again when that key opens it.
                    property bool parked: false
                }
            }


            property JsonObject media: JsonObject {
                // D-Bus name of the player picked in a media source selector;
                // "" = automatic (follow whatever is playing).
                property string selectedPlayer: ""
                // The YouTube tab's volume (0-1): each video it opens in mpv
                // starts there.
                property real videoVolume: 1
                // Jellyfin's player (mpv): -1 until set from the shell.
                property real jellyfinVolume: -1
                // Echo cancellation on (services/EchoCancel.qml): started
                // again at the next login.
                property bool echoCancel: false
            }

            property JsonObject idle: JsonObject {
                property bool inhibit: false
            }

            property JsonObject notifications: JsonObject {
                // Do not disturb chosen for a while (Notifications.silentFor):
                // when it ends, ms since the epoch (0: none). One with no end
                // isn't kept, as before.
                property real dndUntil: 0
            }

            property JsonObject calendar: JsonObject {
                // The Calendar window's view (day, week, month, agenda) and
                // its left side (the calendars).
                property string view: "week"
                property bool sidebar: true
            }

            property JsonObject network: JsonObject {
                // The radios airplane mode turned off (AirplaneMode), to turn
                // back on.
                property list<string> radiosBeforeAirplane: []
            }

            property JsonObject record: JsonObject {
                property bool enable: false
            }

            property JsonObject timer: JsonObject {
                property JsonObject pomodoro: JsonObject {
                    property bool running: false
                    property int start: 0
                    property bool isBreak: false
                    property int cycle: 0
                }
                property JsonObject stopwatch: JsonObject {
                    property bool running: false
                    property int start: 0
                    property list<var> laps: []
                }
                property JsonObject countdown: JsonObject {
                    property bool running: false
                    property int duration: 0
                    property int start: 0
                }
                // TimerService: one alarm at a date and time (epoch seconds),
                // once or every day; snoozeUntil rings it again after a snooze.
                property JsonObject alarm: JsonObject {
                    property bool enabled: false
                    property int at: 0
                    property string label: ""
                    property bool daily: false
                    property int snoozeUntil: 0
                }
            }
        }
    }
}
