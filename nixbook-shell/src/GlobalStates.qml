import qs.modules.common
import qs.services
import QtQuick
import Quickshell
import Quickshell.Io
pragma Singleton
pragma ComponentBehavior: Bound

Singleton {
    id: root
    signal requestBluetoothDialog()
    property bool barOpen: true
    // Bumped by Settings → "Preview cut-in" (PersonaCutIn shows a sample).
    property int personaCutInPreview: 0
    // Number of background surfaces currently running (or about to run) a
    // wallpaper transition. MaterialThemeLoader holds palette updates until it
    // drops back to 0 so the recolour doesn't stall the transition shader.
    property int wallpaperTransitionsBusy: 0
    property bool equalizerOpen: false
    // DAI's chat window (modules/ii/chatWindow): open; on screen (its
    // workspace is shown); with the keyboard. The last two are said by it.
    property bool chatWindowOpen: false
    property bool chatWindowSeen: false
    property bool chatWindowFocused: false
    // The chat to the front, its field focused.
    signal aiChatRequested()
    function openChat() {
        root.chatWindowOpen = true;
        root.aiChatRequested();
    }
    // Its key (Mod+Space): opened, called back from under something else or
    // another workspace, closed when it is where you are.
    function toggleChat() {
        if (root.chatWindowOpen && root.chatWindowFocused) root.chatWindowOpen = false;
        // What is said in the bubble goes on there, not in both.
        else if (Initiative.speaking !== null && Initiative.conversing) Initiative.expand();
        else root.openChat();
    }
    // A part of the screen for DAI to look at (ChatAttacher.snip): the chat
    // hides (chatSnipping), the region selector opens, `done` gets the
    // picture's path, or "" when given up.
    property bool chatSnipping: false
    property var _snipDone: null
    signal chatSnipRequested()
    function snipForChat(done) {
        if (root.chatSnipping) return;
        root._snipDone = done;
        root.chatSnipping = true;
        chatSnipTimer.restart(); // the chat off the screen first
    }
    Timer {
        id: chatSnipTimer
        // (A window closing is animated by niri.)
        interval: root.chatWindowOpen ? 400 : 120
        onTriggered: {
            root.chatSnipRequested();
            if (!root.regionSelectorOpen) root.chatSnipped(""); // no selector to open
        }
    }
    function chatSnipped(path) {
        const done = root._snipDone;
        root._snipDone = null;
        root.chatSnipping = false;
        if (done) done(path);
    }
    property bool sidebarRightOpen: false
    // Pinned (the header's pin, Ctrl+P): open beside the windows, its strip
    // reserved, kept across restarts (modules/ii/sidebarRight/SidebarRight).
    property bool sidebarRightPinned: false
    // A dialog of the right panel asked for from outside it (the bar's
    // icons, its own tiles): "wifi", "bluetooth", "audioOutput", "audioInput",
    // "dnd", "vpn", "phone", "updates"; the panel
    // shows it when its content is there (now, or once built) and clears
    // it. `sidebarRightDialogShown`: the one on screen ("" none), told by
    // the panel.
    // One of the right panel's pages (SidebarTabs' types), from a bar button:
    // again closes the panel (a pinned one stays).
    property bool sidebarRightTabAsked: false
    function toggleSidebarRightTab(type) {
        const there = Persistent.states.sidebar.tab === type;
        Persistent.states.sidebar.tab = type;
        if (root.sidebarRightOpen) {
            if (there && !root.sidebarRightPinned) root.sidebarRightOpen = false;
            return;
        }
        root.sidebarRightTabAsked = true;
        root.sidebarRightOpen = true;
    }
    // Where the notification popups are on their screen (empty: none), for
    // the open right panel's click-outside to leave them their clicks.
    property rect popupArea: Qt.rect(0, 0, 0, 0)
    property string sidebarRightDialog: ""
    property string sidebarRightDialogShown: ""
    // Opens the right panel on that dialog; again while it shows closes
    // the panel (never a pinned one: it stays, the dialog goes).
    // Where it was asked from (a bar icon): how far from the screen's right
    // edge, for the dialog to grow from there (-1: from the pointer).
    property real sidebarRightDialogFrom: -1
    function toggleSidebarRightDialog(name, item) {
        if (root.sidebarRightOpen && root.sidebarRightDialogShown === name) {
            if (root.sidebarRightPinned) root.sidebarRightDialog = "none";
            else root.sidebarRightOpen = false;
            return;
        }
        const at = item?.QsWindow?.mapFromItem(item, item.width / 2, 0);
        root.sidebarRightDialogFrom = at ? item.QsWindow.window.width - at.x : -1;
        root.sidebarRightDialog = name;
        root.sidebarRightOpen = true;
    }
    // The strips the pinned side panels reserve, by panel:
    // { screen (its name), width }. What is left of a screen's width is where
    // its windows go (Wallpapers.desktopCovered).
    property var reservedStrips: ({})
    function reserveStrip(panel, screenName, width) {
        const now = root.reservedStrips[panel];
        const wanted = width > 0 && screenName ? { screen: screenName, width: width } : null;
        if ((now?.screen ?? "") === (wanted?.screen ?? "") && (now?.width ?? 0) === (wanted?.width ?? 0)) return;
        const strips = Object.assign({}, root.reservedStrips);
        if (wanted) strips[panel] = wanted;
        else delete strips[panel];
        root.reservedStrips = strips;
    }
    function reservedWidth(screenName) {
        let width = 0;
        for (const panel in root.reservedStrips)
            if (root.reservedStrips[panel].screen === screenName) width += root.reservedStrips[panel].width;
        return width;
    }
    // Opened by hovering its edge handle (sidebarHandles): the sidebar closes
    // again once the pointer leaves it. Cleared when it closes.
    property bool sidebarRightPeek: false
    property bool mediaControlsOpen: false
    property bool settingsOpen: false
    property bool osdVolumeOpen: false
    property bool oskOpen: false
    property bool overviewOpen: false
    property bool regionSelectorOpen: false
    property bool searchOpen: false
    property bool screenLocked: false
    property bool screenLockContainsCharacters: false
    property bool screenUnlockFailed: false
    property bool screenTranslatorOpen: false
    property bool sessionOpen: false
    property bool wallpaperSelectorOpen: false
    // The Tasks app window (modules/ii/tasks), Google Tasks-like; opened from
    // the to-do widget. `tasksPanelTaskId`: the task to show in it first.
    // The Notes app window (modules/ii/notesApp), on `notesAppNoteId` first.
    property bool notesAppOpen: false
    property string notesAppNoteId: ""
    function openNotesApp(noteId) {
        root.notesAppNoteId = "" // the same one clicked again counts too
        root.notesAppNoteId = noteId ?? ""
        root.notesAppOpen = true
    }
    // The Calendar window (modules/ii/calendarApp), on `calendarAppDate`
    // (a Date, or null: today); `calendarAppMode` "new" opens the editor
    // for a new event there, "event" shows `calendarAppEvent`.
    property bool calendarAppOpen: false
    property var calendarAppDate: null
    property string calendarAppMode: ""
    // The next new event's {title, location} (the smart clipboard's Add to
    // calendar), taken by the editor once.
    property var calendarAppDraft: null
    function openCalendarApp(date, mode) {
        root.calendarAppDate = date ?? null
        root.calendarAppMode = mode ?? ""
        root.calendarAppOpen = true
        root.calendarAppRequest++
    }
    property var calendarAppEvent: null
    function showCalendarEvent(event, date) {
        root.calendarAppEvent = event
        root.openCalendarApp(date ?? event.start, "event")
    }
    // Bumped on each open (the same date asked again still shows it).
    property int calendarAppRequest: 0
    // The accounts window (modules/ii/accounts): add, remove, sign in.
    property bool accountsOpen: false
    // The Contacts app window (modules/ii/contactsApp), on
    // `contactsAppContactId` first.
    property bool contactsAppOpen: false
    property string contactsAppContactId: ""
    function openContactsApp(contactId) {
        root.contactsAppContactId = "" // the same one clicked again counts too
        root.contactsAppContactId = contactId ?? ""
        root.contactsAppOpen = true
    }
    property bool tasksPanelOpen: false
    property string tasksPanelTaskId: ""
    function openTasksPanel(taskId) {
        root.tasksPanelTaskId = "" // the same one clicked again counts too
        root.tasksPanelTaskId = taskId ?? ""
        root.tasksPanelOpen = true
    }
    property string settingsPage: ""
    property Item currentPageInstance: null
    property list<real> visualizerPoints: []
    // Desktop visualizers currently animating (not paused behind windows):
    // cava only runs for them while this is > 0 (MediaControls.cavaWanted).
    // Each widget reports its own state and the count is taken again from the
    // widgets that are still there and still animating: kept by adding and
    // subtracting one, a single missed or doubled step left it wrong for
    // good, and the visualizer never came back until the shell restarted.
    property int desktopVisualizersAnimating: 0
    property var _desktopVisualizers: []
    function _visualizerAnimates(widget) {
        try {
            // (A destroyed widget reads as undefined.)
            return !!widget && widget.gone === false && widget.animate === true && widget.visible === true;
        } catch (e) {
            return false;
        }
    }
    function reportDesktopVisualizer(widget) {
        const list = root._desktopVisualizers.filter(w => w !== widget && root._visualizerAnimates(w));
        if (root._visualizerAnimates(widget)) list.push(widget);
        root._desktopVisualizers = list;
        root.desktopVisualizersAnimating = list.length;
    }
    // Bumped when the desktop layer (Background.qml, Bottom layer) must be
    // re-mapped to stack above a video wallpaper that just started.
    property int backgroundRestack: 0

    // A bar window was created on this output (startup, every unlock, a
    // screen plugged in): a pinned right sidebar checks it is placed behind it
    // (SidebarRight.checkBarOrder).
    signal barCreated(string screenName)
    // A bar popup came up (StyledPopup), for this widget: every other one goes
    // at once, so two are never on screen together.
    signal barPopupOpened(var hoverTarget)
    // When a hover card last went (ms): the next one, on a neighbour, comes
    // without the wait.
    property real barHintClosedAt: 0
    property bool desktopWidgetKeyboardFocus: false
    // Desktop widgets under the pointer (AbstractWidget): the background
    // layer turns keyboard-focusable *before* the click, so the click that
    // opens a note/todo editor already gives it the keyboard.
    property int desktopWidgetsHovered: 0
    // A peek at the desktop widgets over the windows (the Widgets quick
    // toggle, Mod+Shift+D, `ipc call widgetsPeek toggle`): they stay on the
    // wallpaper, behind the windows, and never take a click there; peeking
    // moves them into WidgetsPeek's Overlay windows until a click on the
    // empty space, Escape, the toggle again, a workspace switch or the lock.
    property bool desktopWidgetsPeek: false
    // The peek with the tray of widgets to add (WidgetGallery).
    property bool desktopWidgetsGallery: false
    function openWidgetGallery() {
        root.desktopWidgetsGallery = true;
        root.desktopWidgetsPeek = true;
    }
    onDesktopWidgetsPeekChanged: if (!root.desktopWidgetsPeek) root.desktopWidgetsGallery = false
    onScreenLockedChanged: if (root.screenLocked) root.desktopWidgetsPeek = false
    // Where they are now: one window holds them at a time.
    readonly property bool desktopWidgetsOnTop: root.desktopWidgetsPeek && !root.screenLocked
    // Moving them rebuilds them in the other window: at once, not one by
    // one as after the loading screen (WidgetsLoader.instant).
    property bool desktopWidgetsMoved: false
    onDesktopWidgetsOnTopChanged: root.desktopWidgetsMoved = true
    // Popups opened from the dock (e.g. the media card's ⋯ menu): the dock
    // stays revealed while any is open, so the button that closes it stays
    // reachable (moving into the popup leaves the dock's hover area).
    property int dockPopupsOpen: 0
    // A dock button's card came up (DockAppCard): the others go.
    signal dockCardOpened(var card)
    property real dockCardClosedAt: 0
    property bool desktopMenuOpen: false
    property var desktopMenuScreen: null
    property real desktopMenuX: 0
    property real desktopMenuY: 0
    property string wallpaperSelectorTarget: "wallpaper"
    property bool dropShelfOpen: false
    property real dropShelfX: 0
    property real dropShelfY: 0
    property string osdIndicatorType: "volume"
    property bool barCenterOnly: false
    property bool diSessionOpen: false
    property bool startupLockPending: true

    Timer {
        interval: 3000
        running: true
        onTriggered: root.startupLockPending = false
    }

    readonly property bool dynamicIslandEnabled: Config.options.bar.layouts.leftLayout.includes("dynamicIsland")
        || Config.options.bar.layouts.middleLayout.includes("dynamicIsland")
        || Config.options.bar.layouts.rightLayout.includes("dynamicIsland")

    signal centeredWallpaperThumpRequested()

    // Shared by desktop (Background) and lock screen (LockSurface) scroll-to-cycle
    readonly property var centeredShapeOptions: [
        "Circle", "Square", "Slanted", "Arch", "Arrow", "SemiCircle", "Oval", "Pill",
        "Triangle", "Diamond", "ClamShell", "Pentagon", "Gem", "Sunny", "VerySunny",
        "Cookie4Sided", "Cookie6Sided", "Cookie7Sided", "Cookie9Sided", "Cookie12Sided",
        "Ghostish", "Clover4Leaf", "Clover8Leaf", "Burst", "SoftBurst", "Flower",
        "Puffy", "PuffyDiamond", "PixelCircle", "Bun", "Heart"
    ]
    function cycleCenteredWallpaperShape(direction) {
        const opts = root.centeredShapeOptions
        const i = opts.indexOf(Config.options.background.centeredWallpaperShape)
        Config.options.background.centeredWallpaperShape = opts[(i + direction + opts.length) % opts.length]
    }

    readonly property var hotCornerOptions: [
        { displayName: Translation.tr("None"),                  value: "none" },
        { displayName: Translation.tr("DAI's chat"),             value: "chatWindowOpen" },
        { displayName: Translation.tr("Right Sidebar"),          value: "sidebarRightOpen" },
        { displayName: Translation.tr("Overview Launcher"),               value: "overviewOpen" },
        { displayName: Translation.tr("Wallpaper Selector"),     value: "wallpaperSelectorOpen" },
        { displayName: Translation.tr("Media Controls"),         value: "mediaControlsOpen" },
        { displayName: Translation.tr("ScreenShot Region"),        value: "regionSelectorOpen" },
        { displayName: Translation.tr("Screen Translator"),      value: "screenTranslatorOpen" },
        { displayName: Translation.tr("On-screen Keyboard"),     value: "oskOpen" },
        { displayName: Translation.tr("Session Menu"),           value: "sessionOpen" },
        { displayName: Translation.tr("Equalizer"),           value: "equalizerOpen" }
    ]

    function toggleState(name) {
        // (One removed since it was chosen: nothing.)
        if (!name || name === "none" || root[name] === undefined) return;
        if (name === "chatWindowOpen") root.toggleChat();
        else root[name] = !root[name];
    }
    
    onSidebarRightOpenChanged: {
        // Read when they are what it opens on (SidebarTabs chooses the page on
        // this same signal).
        if (GlobalStates.sidebarRightOpen) Qt.callLater(() => {
            if (!GlobalStates.sidebarRightOpen || Persistent.states.sidebar.tab !== "notifications") return;
            Notifications.timeoutAll();
            Notifications.markAllRead();
        });
    }

    Timer {
        id: barRefreshTimer
        interval: 200
        repeat: false
        onTriggered: {
            root.barOpen = true
        }
    }

    function refreshBar() {
        if (!root.barOpen) return;
        root.barOpen = false
        barRefreshTimer.restart()
    }

    IpcHandler {
        target: "background"
        function toggleCenteredWallpaper(): void {
            Config.options.background.centeredWallpaper = !Config.options.background.centeredWallpaper
        }
    }
}