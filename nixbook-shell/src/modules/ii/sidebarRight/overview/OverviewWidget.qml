pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.ii.tasks
import QtQuick
import QtQuick.Layouts
import Quickshell

/**
 * The day at a glance, the right panel's first page: the date and the
 * weather, what comes next, what plays, the tasks due, the latest
 * notifications, how the computer does. Each card leads to its own page or
 * app, and is there only when it has something. Nothing moves or polls here:
 * it shows what the services already know.
 */
StyledFlickable {
    id: root
    contentHeight: column.implicitHeight
    clip: true

    readonly property date now: DateTime.clock.date
    readonly property var events: CalendarEvents.upcoming(3, root.now)
    readonly property var tasks: Todo.list.filter(t => !t.done && ["overdue", "today"].includes(Todo.deadlineGroup(t)))
        .sort((a, b) => a.due - b.due)
    readonly property var notices: Notifications.list.slice().sort((a, b) => b.time - a.time).slice(0, 3)
    readonly property var player: MprisController.activePlayer
    function show(tab) {
        Persistent.states.sidebar.tab = tab;
    }

    // A card: its heading (a click opens what it is about), its content.
    component Card: Rectangle {
        id: card
        property string icon
        property string title
        property string aside: ""
        default property alias content: cardContent.data
        signal opened()
        Layout.fillWidth: true
        implicitHeight: cardColumn.implicitHeight + 20
        radius: Appearance.rounding.normal
        color: Appearance.colors.colLayer2
        ColumnLayout {
            id: cardColumn
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
            spacing: 6
            MouseArea {
                id: cardMouse
                Layout.fillWidth: true
                implicitHeight: cardHeading.implicitHeight
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: card.opened()
                RowLayout {
                    id: cardHeading
                    anchors.fill: parent
                    spacing: 6
                    MaterialSymbol {
                        text: card.icon
                        iconSize: Appearance.font.pixelSize.normal
                        color: Appearance.colors.colPrimary
                    }
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: card.title
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colSubtext
                    }
                    StyledText {
                        text: card.aside
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                    }
                    MaterialSymbol {
                        text: "chevron_right"
                        iconSize: Appearance.font.pixelSize.normal
                        color: cardMouse.containsMouse ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                    }
                }
            }
            ColumnLayout {
                id: cardContent
                Layout.fillWidth: true
                spacing: 4
            }
        }
    }
    component PlayButton: RippleButton {
        id: playButton
        property string symbol
        implicitWidth: 34
        implicitHeight: 34
        buttonRadius: Appearance.rounding.full
        colBackground: "transparent"
        contentItem: MaterialSymbol {
            anchors.centerIn: parent
            horizontalAlignment: Text.AlignHCenter
            text: playButton.symbol
            fill: 1
            iconSize: Appearance.font.pixelSize.huge
            color: Appearance.colors.colOnLayer2
        }
    }
    // How full or busy: its icon, a bar, the figure.
    component Gauge: ColumnLayout {
        id: gauge
        property string icon
        property string name
        property real value: 0
        property bool alert: gauge.value > 0.9
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        spacing: 4
        RowLayout {
            spacing: 4
            MaterialSymbol {
                text: gauge.icon
                iconSize: Appearance.font.pixelSize.normal
                color: gauge.alert ? Appearance.colors.colError : Appearance.colors.colSubtext
            }
            StyledText {
                Layout.fillWidth: true
                text: `${Math.round(gauge.value * 100)}%`
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colOnLayer2
            }
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 4
            radius: 2
            color: Appearance.colors.colLayer3
            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, gauge.value))
                height: parent.height
                radius: 2
                color: gauge.alert ? Appearance.colors.colError : Appearance.colors.colPrimary
            }
        }
        StyledText {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: gauge.name
            font.pixelSize: Appearance.font.pixelSize.smallest
            color: Appearance.colors.colSubtext
        }
    }

    ColumnLayout {
        id: column
        width: root.width
        spacing: 8

        // The day, and the weather when it is known.
        RowLayout {
            Layout.fillWidth: true
            Layout.margins: 6
            spacing: 10
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: Translation.locale.toString(root.now, "dddd")
                    font.family: Appearance.font.family.title
                    font.pixelSize: Appearance.font.pixelSize.title
                    color: Appearance.colors.colOnLayer1
                }
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: Translation.locale.toString(root.now, "d MMMM")
                    color: Appearance.colors.colSubtext
                }
            }
            RowLayout {
                visible: String(Weather.data?.temp ?? "") !== ""
                spacing: 8
                MaterialSymbol {
                    text: Icons.getWeatherIcon(Weather.data.wCode) ?? "cloud"
                    iconSize: 34
                    color: Appearance.colors.colPrimary
                }
                ColumnLayout {
                    spacing: 0
                    StyledText {
                        text: Weather.data?.temp ?? ""
                        font.pixelSize: Appearance.font.pixelSize.huge
                        color: Appearance.colors.colOnLayer1
                    }
                    StyledText {
                        text: Weather.data?.city ?? ""
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                    }
                }
            }
        }

        Card {
            icon: "event"
            title: Translation.tr("Coming up")
            onOpened: root.show("calendar")
            StyledText {
                visible: root.events.length === 0
                text: Translation.tr("Nothing in the next days")
                color: Appearance.colors.colSubtext
            }
            Repeater {
                model: root.events
                RowLayout {
                    id: eventRow
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 8
                    Rectangle {
                        implicitWidth: 4
                        Layout.fillHeight: true
                        radius: 2
                        color: eventRow.modelData.color || Appearance.colors.colPrimary
                    }
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        textFormat: Text.PlainText // an invitation's: anyone's words
                        text: eventRow.modelData.summary
                        color: Appearance.colors.colOnLayer2
                    }
                    StyledText {
                        text: CalendarEvents.whenText(eventRow.modelData, root.now)
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                    }
                }
            }
        }

        // (Not with the panel's own player on.)
        Card {
            visible: root.player !== null && !Config.options.sidebar.mediaPlayer && String(root.player?.trackTitle ?? "") !== ""
            icon: "music_note"
            title: root.player ? MprisController.playerName(root.player) : ""
            onOpened: {
                if (YouTubeMusic.player === root.player) root.show("youtubeMusic");
                else {
                    GlobalStates.sidebarRightOpen = false;
                    GlobalStates.mediaControlsOpen = true;
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 2
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        text: root.player?.trackTitle ?? ""
                        color: Appearance.colors.colOnLayer2
                    }
                    StyledText {
                        Layout.fillWidth: true
                        visible: text.length > 0
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        text: root.player?.trackArtist ?? ""
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                    }
                }
                PlayButton {
                    visible: root.player?.canGoPrevious ?? false
                    symbol: "skip_previous"
                    onClicked: root.player.previous()
                }
                PlayButton {
                    symbol: root.player?.isPlaying ? "pause" : "play_arrow"
                    onClicked: root.player.togglePlaying()
                }
                PlayButton {
                    visible: root.player?.canGoNext ?? false
                    symbol: "skip_next"
                    onClicked: root.player.next()
                }
            }
        }

        Card {
            visible: root.tasks.length > 0
            icon: "task_alt"
            title: Translation.tr("Due today")
            aside: root.tasks.length > 3 ? String(root.tasks.length) : ""
            onOpened: root.show("todo")
            Repeater {
                model: ScriptModel { values: root.tasks.slice(0, 3) }
                TaskRow {
                    required property var modelData
                    Layout.fillWidth: true
                    task: modelData
                    onClicked: {
                        GlobalStates.openTasksPanel(modelData.id);
                        GlobalStates.sidebarRightOpen = false;
                    }
                }
            }
        }

        Card {
            visible: root.notices.length > 0
            icon: "notifications"
            title: Translation.tr("Notifications")
            aside: Notifications.list.length > 3 ? String(Notifications.list.length) : ""
            onOpened: root.show("notifications")
            Repeater {
                model: ScriptModel { values: root.notices }
                ColumnLayout {
                    id: notice
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 0
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        text: notice.modelData.summary || notice.modelData.appName
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer2
                    }
                    StyledText {
                        Layout.fillWidth: true
                        visible: text !== ""
                        elide: Text.ElideRight
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        textFormat: Text.PlainText
                        text: String(notice.modelData.body ?? "").replace(/<[^>]*>/g, "").replace(/\s+/g, " ")
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colSubtext
                    }
                }
            }
        }

        Card {
            icon: "monitor_heart"
            title: Translation.tr("This computer")
            aside: Translation.tr("Up • %1").arg(DateTime.uptime)
            onOpened: {
                AppLaunch.spawnShell(Config.options.apps.taskManager);
                GlobalStates.sidebarRightOpen = false;
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 14
                Gauge { icon: "memory"; name: Translation.tr("Processor"); value: ResourceUsage.cpuUsage }
                Gauge { icon: "memory_alt"; name: Translation.tr("Memory"); value: ResourceUsage.memoryUsedPercentage }
                Gauge { icon: "hard_drive"; name: Translation.tr("Disk"); value: ResourceUsage.diskUsedPercentage }
                Gauge {
                    visible: Battery.available
                    icon: Battery.isCharging ? "battery_charging_full" : "battery_full"
                    name: Translation.tr("Battery")
                    value: Battery.percentage
                    alert: Battery.isLowAndNotCharging
                }
            }
        }
    }
}
