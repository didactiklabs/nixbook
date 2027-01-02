pragma ComponentBehavior: Bound
import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.services
// Quickshell only serves directories that are imported, Loader sources included.
import qs.modules.ii.sidebarRight.calendar
import qs.modules.ii.sidebarRight.jellyfin
import qs.modules.ii.sidebarRight.youtube
import qs.modules.ii.sidebarRight.youtubeMusic
import qs.modules.ii.sidebarRight.notifications
import qs.modules.ii.sidebarRight.overview
import qs.modules.ii.sidebarRight.pomodoro
import qs.modules.ii.sidebarRight.todo
import QtQuick
import QtQuick.Layouts
import Quickshell

/**
 * The right sidebar under its header: the tabs, always at the same place, what
 * the panel puts between them and the page (its controls), and one page at a
 * time, filling the rest. Each page gets the whole height, so notifications
 * aren't squeezed by a calendar that is always there.
 */
ColumnLayout {
    id: root
    spacing: 8

    readonly property var tabs: {
        const list = Config.options.sidebar.overviewTab ? [{
            "type": "overview",
            "name": Translation.tr("Overview"),
            "icon": "space_dashboard",
            "widget": "overview/OverviewWidget.qml"
        }] : [];
        list.push({
            "type": "notifications",
            "name": Translation.tr("Notifications"),
            "icon": "notifications",
            "widget": "notifications/NotificationList.qml"
        });
        // Jellyfin's up next and recently added: on by default, shown once
        // Jellyfin is signed in on this computer.
        if (Config.options.sidebar.jellyfinTab && Jellyfin.ready) {
            list.push({
                "type": "jellyfin",
                "group": "media",
                "name": Translation.tr("Jellyfin"),
                "icon": "live_tv",
                "widget": "jellyfin/JellyfinWidget.qml"
            });
        }
        // YouTube Music in the background: on by default, shown signed out
        // too (how to sign in).
        if (Config.options.sidebar.youtubeMusicTab) {
            list.push({
                "type": "youtubeMusic",
                "group": "media",
                "name": Translation.tr("YouTube Music"),
                "icon": "queue_music",
                "widget": "youtubeMusic/YouTubeMusicWidget.qml"
            });
        }
        // YouTube's videos (home, subscriptions, a search), played in mpv:
        // on by default, searchable signed out too.
        if (Config.options.sidebar.youtubeTab) {
            list.push({
                "type": "youtube",
                "group": "media",
                "name": Translation.tr("YouTube"),
                "icon": "smart_display",
                "widget": "youtube/YouTubeWidget.qml"
            });
        }
        if (Config.options.sidebar.bottomGroup) {
            list.push({
                "type": "calendar",
                "name": Translation.tr("Calendar"),
                "icon": "calendar_month",
                "widget": "calendar/CalendarWidget.qml"
            }, {
                "type": "todo",
                "group": "tasks",
                "name": Translation.tr("To Do"),
                "icon": "done_outline",
                "widget": "todo/TodoWidget.qml"
            }, {
                "type": "timer",
                "group": "tasks",
                "name": Translation.tr("Timer"),
                "icon": "schedule",
                "widget": "pomodoro/PomodoroWidget.qml"
            });
        }
        return list;
    }
    // The strip's tabs: pages of one kind share one (what plays; what there is
    // to do), a row of chips above them says which. The page shown stays what
    // is remembered and asked for from elsewhere (Persistent.states.sidebar.tab).
    readonly property var groups: {
        const out = [];
        for (const tab of root.tabs) {
            const there = tab.group ? out.find(g => g.type === tab.group) : null;
            if (there) there.pages.push(tab);
            else out.push({
                type: tab.group ?? tab.type,
                name: tab.group === "media" ? Translation.tr("Media") : tab.name,
                icon: tab.group === "media" ? "subscriptions" : tab.icon,
                pages: [tab],
            });
        }
        // A kind with one page is that page.
        return out.map(g => g.pages.length > 1 ? g : Object.assign({}, g, { name: g.pages[0].name, icon: g.pages[0].icon }));
    }
    readonly property int selectedGroup: Math.max(0, root.groups.findIndex(g => g.pages.some(p => p.type === root.tabs[root.selectedTab]?.type)))
    readonly property var groupPages: root.groups[root.selectedGroup]?.pages ?? []
    readonly property int selectedTab: Math.max(0, tabs.findIndex(tab => tab.type === Persistent.states.sidebar.tab))
    property int previousIndex: -1
    // The page in view: it changes halfway through the swap, and what is
    // between the tabs and the page with it.
    readonly property alias shownType: tabStack.shownType
    readonly property bool onFirstPage: root.shownType === root.tabs[0].type
    property alias between: betweenSlot.data

    // A tab: the page of it shown last.
    function selectGroup(index) {
        const group = root.groups[Math.max(0, Math.min(index, root.groups.length - 1))];
        const last = group.type === "media" ? Persistent.states.sidebar.mediaPage : group.type === "tasks" ? Persistent.states.sidebar.taskPage : "";
        root.showPage((group.pages.find(p => p.type === last) ?? group.pages[0]).type);
    }
    function showPage(type) {
        Persistent.states.sidebar.tab = type;
    }
    onSelectedTabChanged: {
        const tab = root.tabs[root.selectedTab];
        if (tab?.group === "media") Persistent.states.sidebar.mediaPage = tab.type;
        else if (tab?.group === "tasks") Persistent.states.sidebar.taskPage = tab.type;
    }

    // Round and round (Ctrl+Tab, Ctrl+Shift+Tab).
    function cycle(step) {
        root.selectGroup((root.selectedGroup + step + root.groups.length) % root.groups.length);
    }
    // What a tab has for you, seen from another one: how many, or a dot for
    // what runs.
    readonly property int eventsLeft: {
        const now = DateTime.clock.date;
        return CalendarEvents.eventsOn(now).filter(e => !e.allDay && e.end > now).length;
    }
    function countOf(type) {
        return type === "notifications" ? Notifications.list.length
            : type === "calendar" ? root.eventsLeft
            : type === "todo" ? Todo.overdueCount + Todo.dueTodayCount : 0;
    }
    function runs(type) {
        return type === "timer" ? TimerService.pomodoroRunning || TimerService.stopwatchRunning || TimerService.countdownRunning
            : type === "youtubeMusic" ? (YouTubeMusic.player?.isPlaying ?? false) : false;
    }

    // Something arrived while the panel was closed: that's what it opens on.
    // Opening marks them read, so this has to be noted when they come in.
    property bool notifiedWhileClosed: false
    Connections {
        target: Notifications
        function onUnreadChanged() {
            if (Notifications.unread > 0 && !GlobalStates.sidebarRightOpen)
                root.notifiedWhileClosed = true;
        }
    }
    Connections {
        target: GlobalStates
        function onSidebarRightOpenChanged() {
            // (Not when a page was asked for: the bar's clock.)
            if (GlobalStates.sidebarRightOpen && root.notifiedWhileClosed && !GlobalStates.sidebarRightTabAsked)
                Persistent.states.sidebar.tab = "notifications";
            GlobalStates.sidebarRightTabAsked = false;
            root.notifiedWhileClosed = false;
        }
    }

    // Closed for a minute (not pinned, nor put away while pinned): back to the
    // first page, so the panel always opens on the same one. Sooner, it is
    // as you left it. A page chosen meanwhile (a link's) is kept.
    Timer {
        id: backToFirst
        interval: 60000
        running: Persistent.ready && !GlobalStates.sidebarRightOpen && !GlobalStates.sidebarRightPinned && !Persistent.states.sidebar.right.parked
        onTriggered: root.showPage(root.tabs[0].type)
    }
    Connections {
        target: Persistent.states.sidebar
        function onTabChanged() {
            if (!GlobalStates.sidebarRightOpen) backToFirst.stop();
        }
    }

    Keys.onPressed: event => {
        if ((event.key === Qt.Key_PageDown || event.key === Qt.Key_PageUp) && event.modifiers === Qt.ControlModifier) {
            root.selectGroup(root.selectedGroup + (event.key === Qt.Key_PageDown ? 1 : -1));
            event.accepted = true;
        }
    }

    // Tab strip: the current tab shows its name, the others just their icon.
    Rectangle {
        id: tabStrip
        Layout.fillWidth: true
        visible: root.groups.length > 1
        implicitHeight: 44
        radius: Appearance.rounding.full
        color: Appearance.colors.colLayer1

        readonly property real padding: 4
        readonly property real spacing: 2
        readonly property real innerWidth: width - padding * 2 - spacing * (root.groups.length - 1)
        // The open tab gets the room its icon and name need (the others
        // narrower, down to 36 px each, when there are many tabs); a name
        // still too long is elided in it rather than drawn over its
        // neighbours.
        readonly property real currentWanted: 22 + 6 + currentName.advanceWidth + 28
        readonly property real otherTabWidth: root.groups.length < 2 ? 0 : Math.max(36, Math.min(innerWidth / (root.groups.length + 1.4), (innerWidth - currentWanted) / (root.groups.length - 1)))
        readonly property real currentTabWidth: innerWidth - otherTabWidth * (root.groups.length - 1)

        WheelHandler {
            property real turned: 0
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                turned += event.angleDelta.y;
                if (Math.abs(turned) < 120) return;
                const next = root.selectedGroup + (turned > 0 ? -1 : 1);
                turned = 0;
                root.selectGroup(next);
            }
        }
        TextMetrics {
            id: currentName
            text: root.groups[root.selectedGroup]?.name ?? ""
            font.family: Appearance.font.family.main
            font.pixelSize: Appearance.font.pixelSize.small
            font.weight: Font.DemiBold
        }

        Row {
            anchors.fill: parent
            anchors.margins: tabStrip.padding
            spacing: tabStrip.spacing

            Repeater {
                model: root.groups
                delegate: TabButton {}
            }
        }
    }

    ColumnLayout {
        id: betweenSlot
        Layout.fillWidth: true
        Layout.fillHeight: false
        spacing: 10
        // Nothing in it: no gap either.
        Layout.topMargin: implicitHeight > 0 ? 0 : -root.spacing
    }

    // The pages of a tab with several.
    Row {
        id: pageChips
        Layout.fillWidth: true
        visible: root.groupPages.length > 1
        spacing: 4
        Repeater {
            model: root.groupPages
            RippleButton {
                id: chip
                required property var modelData
                readonly property bool current: modelData.type === root.tabs[root.selectedTab]?.type
                width: (pageChips.width - pageChips.spacing * (root.groupPages.length - 1)) / root.groupPages.length
                implicitHeight: 32
                buttonRadius: Appearance.rounding.full
                toggled: current
                colBackground: "transparent"
                colBackgroundToggled: Appearance.colors.colLayer2
                colBackgroundToggledHover: Appearance.colors.colLayer2Hover
                colRippleToggled: Appearance.colors.colLayer2Active
                onClicked: root.showPage(modelData.type)
                contentItem: Item {
                    Row {
                        anchors.centerIn: parent
                        spacing: 6
                        MaterialSymbol {
                            id: chipIcon
                            anchors.verticalCenter: parent.verticalCenter
                            text: chip.modelData.icon
                            iconSize: Appearance.font.pixelSize.normal
                            fill: chip.current ? 1 : 0
                            color: chip.current ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(implicitWidth, chip.width - chipIcon.width - 18)
                            elide: Text.ElideRight
                            text: chip.modelData.type === "youtubeMusic" ? Translation.tr("Music") : chip.modelData.name
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: chip.current ? Appearance.colors.colOnLayer2 : Appearance.colors.colSubtext
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.fillHeight: true
        radius: Appearance.rounding.normal
        color: Appearance.colors.colLayer1
        clip: true

        // Each page is built on its first visit and kept, then only
        // shown/hidden (the calendar and the notifications straight away, see below):
        // swapping one Loader's source rebuilt it on every switch, mid-fade.
        Item {
            id: tabStack
            anchors.fill: parent
            anchors.rightMargin: -anchors.leftMargin
            // The page shown, by type: pages are kept when tabs come or go,
            // so an index would point at another one.
            property string shownType: ""
            property bool forward: true

            Component.onCompleted: {
                // From here on it changes halfway through the animation.
                tabStack.shownType = root.tabs[root.selectedTab]?.type ?? "";
                root.previousIndex = root.selectedTab;
            }

            Connections {
                target: root
                function onSelectedTabChanged() {
                    tabStack.forward = root.selectedTab > root.previousIndex;
                    root.previousIndex = root.selectedTab;
                    tabSwitch.restart();
                }
            }

            SequentialAnimation {
                id: tabSwitch
                ParallelAnimation {
                    PropertyAnimation {
                        target: tabStack
                        properties: "opacity"
                        to: 0
                        duration: Appearance.animation.elementMoveFast.duration
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
                    }
                    PropertyAnimation {
                        target: tabStack.anchors
                        properties: "leftMargin"
                        to: tabStack.forward ? -10 : 10
                        duration: Appearance.animation.elementMoveFast.duration
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Appearance.animation.elementMoveFast.bezierCurve
                    }
                }
                // Read here, not bound in a PropertyAction: that kept the
                // value from before the switch.
                ScriptAction {
                    script: tabStack.shownType = root.tabs[root.selectedTab]?.type ?? ""
                }
                ParallelAnimation {
                    PropertyAnimation {
                        target: tabStack.anchors
                        properties: "leftMargin"
                        from: tabStack.forward ? 10 : -10
                        to: 0
                        duration: Appearance.animation.elementMoveFast.duration
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Appearance.animation.elementMoveEnter.bezierCurve
                    }
                    PropertyAnimation {
                        target: tabStack
                        properties: "opacity"
                        to: 1
                        duration: Appearance.animation.elementMoveFast.duration
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Appearance.animation.elementMoveEnter.bezierCurve
                    }
                }
            }

            // Keyed by type: the list is rebuilt whenever a tab comes or goes
            // (Jellyfin signed in, a setting), and a plain array
            // made the Repeater destroy every page, built again on the next
            // visit (the notifications page: ~0.3 s).
            Repeater {
                model: ScriptModel {
                    values: root.tabs
                    objectProp: "type"
                }
                delegate: Loader {
                    id: pageLoader
                    required property var modelData
                    readonly property bool inView: visible && GlobalStates.sidebarRightOpen
                    // The cursor in the page's own field (a search, a new
                    // task), so it can be typed in at once; not taken from
                    // another field of the page.
                    onInViewChanged: if (pageLoader.inView) Qt.callLater(pageLoader.startTyping)
                    onLoaded: if (pageLoader.inView) Qt.callLater(pageLoader.startTyping)
                    function startTyping() {
                        if (pageLoader.inView) pageLoader.item?.startTyping?.();
                    }
                    anchors.fill: parent
                    anchors.margins: 8
                    // Built up front: the calendar (heavy), and the
                    // notifications, the first tab and the one the panel opens
                    // on when something arrived. Built on its first click it
                    // froze the switch ~0.4 s, mid-fade; with the panel (kept
                    // loaded, built at startup) it costs nothing in view.
                    active: tabStack.shownType === modelData.type || item !== null || modelData.type === "calendar"
                        || modelData.type === "notifications"
                    visible: tabStack.shownType === modelData.type
                    source: modelData.widget
                }
            }
        }
    }

    component TabButton: RippleButton {
        id: tabButton
        required property int index
        required property var modelData
        readonly property bool current: root.selectedGroup === index
        // The list says how many on its own page, so only another tab
        // shows it here.
        readonly property int badge: current ? 0 : modelData.pages.reduce((n, p) => n + root.countOf(p.type), 0)
        readonly property bool running: !current && badge === 0 && modelData.pages.some(p => root.runs(p.type))

        width: current ? tabStrip.currentTabWidth : tabStrip.otherTabWidth
        height: parent.height
        Behavior on width {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
        buttonRadius: Appearance.rounding.full
        toggled: current
        colBackgroundToggled: Appearance.colors.colSecondaryContainer
        colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
        colRippleToggled: Appearance.colors.colSecondaryContainerActive
        onClicked: root.selectGroup(index)

        contentItem: Item {
            Row {
                anchors.centerIn: parent
                spacing: 6
                MaterialSymbol {
                    id: tabIcon
                    anchors.verticalCenter: parent.verticalCenter
                    iconSize: 22
                    fill: tabButton.current ? 1 : 0
                    text: tabButton.modelData.icon
                    color: tabButton.current ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1

                    Rectangle {
                        visible: tabButton.badge > 0
                        anchors {
                            horizontalCenter: parent.right
                            verticalCenter: parent.top
                            horizontalCenterOffset: -2
                            verticalCenterOffset: 3
                        }
                        width: Math.max(height, badgeText.implicitWidth + 7)
                        height: 16
                        radius: Math.min(height / 2, Appearance.rounding.full)
                        color: Appearance.colors.colPrimary
                        StyledText {
                            id: badgeText
                            anchors.centerIn: parent
                            text: tabButton.badge
                            font.pixelSize: Appearance.font.pixelSize.smallest
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colOnPrimary
                        }
                    }
                    Rectangle {
                        visible: tabButton.running
                        anchors { horizontalCenter: parent.right; verticalCenter: parent.top; verticalCenterOffset: 4 }
                        width: 8
                        height: 8
                        radius: 4
                        color: Appearance.colors.colPrimary
                    }
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    // What's left beside the icon: elided past it.
                    width: Math.min(implicitWidth, tabButton.width - tabIcon.width - parent.spacing - 20)
                    visible: tabButton.current && width > 24
                    elide: Text.ElideRight
                    text: tabButton.modelData.name
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnSecondaryContainer
                }
            }
        }

        StyledToolTip {
            extraVisibleCondition: !tabButton.current
            text: tabButton.modelData.name
        }
    }
}
