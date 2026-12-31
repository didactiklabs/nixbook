import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import Quickshell.Io
import Quickshell
import Quickshell.Wayland

Scope { // Scope
    id: root
    property bool detach: false
    property bool pin: false
    // Extended (Ctrl+O), for the toolbar's state (SidebarLeftContent).
    readonly property bool extended: sidebarLoader.item?.extend ?? false
    property Component contentComponent: SidebarLeftContent {}
    property Item sidebarContent
    readonly property bool centerOnly: Config.options.bar.layouts.leftLayout.length === 0 && Config.options.bar.layouts.rightLayout.length === 0 && !Config.options.bar.vertical
    readonly property real barCenterOnlyOffset: (Config.options.bar.centerOnlyReserveFrame && root.centerOnly)
        ? Config.options.bar.frameThickness
        : Appearance.sizes.barHeight
    // The margin on the bar's edge (top or bottom): with only a center
    // section, over the strip the bar leaves free.
    readonly property real barEdgeMargin: {
        if (Config?.options.bar.autoHide.enable) return 0;
        if (!root.centerOnly) return 0;
        switch (Config.options.bar.cornerStyle) {
        case 0: return -root.barCenterOnlyOffset;
        case 1:
        case 2: return -root.barCenterOnlyOffset + Appearance.sizes.gapsOut;
        case 3: return -root.barCenterOnlyOffset - Appearance.sizes.gapsOut;
        default: return 0;
        }
    }

    // Ctrl+O extend and Ctrl+P pin (docked), Ctrl+D detach/attach — from
    // the panel's key handler or its text fields (GlobalStates.sidebarLeftKey).
    Connections {
        target: GlobalStates
        function onSidebarLeftShortcut(key) {
            if (key === Qt.Key_D) root.toggleDetach();
            else if (root.detach) return;
            else if (key === Qt.Key_O && sidebarLoader.item) sidebarLoader.item.extend = !sidebarLoader.item.extend;
            else if (key === Qt.Key_P) root.togglePin();
        }
        function onSidebarLeftOpenChanged() {
            root.enforcePinnedOpen();
            if (Persistent.ready && root.pin) Persistent.states.sidebar.left.open = GlobalStates.sidebarLeftOpen;
        }
    }

    // Pinned and docked, the sidebar reserves its strip (exclusiveZone):
    // closed, it would leave a blank space. Every close (Escape, links…) is
    // refused, but its key's: Mod+Space (IPC toggle/close) closes it and frees
    // the strip, "parked", and Mod+Space again (IPC toggle/open) opens it
    // pinned, on its monitor.
    readonly property bool forcedOpen: root.pin && !root.detach
    function enforcePinnedOpen() {
        if (root.forcedOpen && !GlobalStates.sidebarLeftOpen) GlobalStates.sidebarLeftOpen = true;
    }
    onForcedOpenChanged: root.enforcePinnedOpen()

    readonly property bool parked: Persistent.states.sidebar.left.parked
    function park() {
        Persistent.states.sidebar.left.parked = true;
        root.pin = false;
        GlobalStates.sidebarLeftOpen = false;
    }
    function unpark() {
        Persistent.states.sidebar.left.parked = false;
        root.restoringPin = true; // back on the monitor it was pinned on
        root.pin = true;
        root.restoringPin = false;
        sidebarLoader.item?.restorePinnedScreen();
        GlobalStates.sidebarLeftOpen = true;
    }

    // Pinned survives restarts and reboots (Persistent states.json); a
    // pinned sidebar is always open, on the monitor it was pinned on.
    property bool restoringPin: false
    function restorePin() {
        root.restoringPin = true; // keep the saved monitor (onPinChanged)
        root.pin = Persistent.states.sidebar.left.pinned;
        root.restoringPin = false;
        sidebarLoader.item?.restorePinnedScreen();
        root.enforcePinnedOpen();
    }
    Connections {
        target: Persistent
        function onReadyChanged() {
            if (Persistent.ready) root.restorePin();
        }
    }
    onPinChanged: {
        if (!Persistent.ready) return;
        Persistent.states.sidebar.left.pinned = root.pin;
        if (root.pin) Persistent.states.sidebar.left.parked = false;
        Persistent.states.sidebar.left.open = root.pin && GlobalStates.sidebarLeftOpen;
        if (root.pin && !root.restoringPin)
            Persistent.states.sidebar.left.screen = sidebarLoader.item?.screen?.name ?? WM.focusedMonitor?.name ?? "";
        // A sidebar kept mapped since before the bar was created squeezes it
        // once it reserves its strip.
        if (root.pin) sidebarLoader.item?.checkBarOrder();
    }

    function toggleDetach() {
        root.detach = !root.detach;
    }

    function togglePin() {
        // Unpinned by hand: not pinned again by Mod+Space.
        if (root.pin) Persistent.states.sidebar.left.parked = false;
        root.pin = !root.pin;
    }

    Component.onCompleted: {
        root.sidebarContent = contentComponent.createObject(null, {
            "scopeRoot": root,
        });
        root.sidebarContent.parent = sidebarLoader.item.contentParent; // append (keeps the Persona texture child)
        if (Persistent.ready) root.restorePin();
    }

    onDetachChanged: {
        if (root.detach) {
            GlobalFocusGrab.removeDismissable(sidebarLoader.item) // Remove sidebar from the focus grab system
            sidebarContent.parent = null; // Detach content from sidebar
            sidebarLoader.active = false; // Unload sidebar
            detachedSidebarLoader.active = true; // Load detached window
            sidebarContent.parent = detachedSidebarLoader.item.contentParent; // append (keeps the Persona texture child)
        } else {
            sidebarContent.parent = null; // Detach content from window
            detachedSidebarLoader.active = false; // Unload detached window
            sidebarLoader.active = true; // Load sidebar
            sidebarContent.parent = sidebarLoader.item.contentParent; // append (keeps the Persona texture child)
        }
        // The content moved to another window: give its input the keyboard again.
        Qt.callLater(() => root.sidebarContent?.focusActiveItem());
    }

    Loader {
        id: sidebarLoader
        active: true
        
        sourceComponent: PanelWindow { // Window
            id: panelWindow

            // Open, or still playing the exit animation.
            property bool reallyVisible: false
            // Stays mapped once opened (see SidebarRight: hiding destroys the
            // surface and Qt rebuilt the GL context on every open). Closed =
            // no input region, no keyboard focus, transparent content.
            property bool keepMapped: false
            // Pinned, it is on the Overlay layer, which niri draws over a fullscreen
            // window (a film, a game): gone while one is on its screen, back after.
            // Its screen is read from the last one it was given: hiding it
            // changes what `screen` reports, which re-evaluated this binding
            // from inside `visible` (a binding loop; see SidebarRight).
            property string screenName: ""
            onScreenChanged: if (panelWindow.screen) panelWindow.screenName = panelWindow.screen.name
            readonly property bool underFullscreen: root.pin && WM.fullscreenOnMonitor(panelWindow.screenName)
            visible: (reallyVisible || keepMapped) && !remapping && !underFullscreen

            // Pinned, the sidebar reserves its strip (exclusiveZone), and niri
            // places the surfaces that reserve space in the order they were
            // mapped, each in what the earlier ones left: mapped before the
            // bar, it squeezed the bar into the space on its right. That
            // happened whenever the bar was created after it (every unlock
            // destroys the bar, startup, a screen plugged in). So when a bar is
            // created on its screen, or it gets pinned, the order is read back
            // from niri (`niri msg layers` lists them in that order) and, when
            // it comes first, the sidebar is mapped again: behind the bar.
            property bool remapping: false

            // Pinned, it is open from the start, and on the Overlay layer a
            // surface mapped later is drawn on top: it showed over the loading
            // screen (mapped once the saved pin loads, or again behind the
            // bar, and always after the early splash, another process). While
            // the shell boots it stays mapped (its strip stays reserved, no
            // window reflow) but draws nothing, blurs nothing and takes no
            // input; it fades in with the loading screen's fade-out. Not tied
            // to the pin: the saved open state can arrive before the pin.
            // The same under the session (power) menu, an Overlay surface mapped
            // before it: the pinned panel showed over it.
            readonly property bool bootHidden: Preloader.booting || GlobalStates.sessionOpen
            // Out of the picture while a part of the screen is picked for the chat.
            readonly property bool snipping: GlobalStates.chatSnipping
            onSnippingChanged: if (!snipping && GlobalStates.sidebarLeftOpen) Qt.callLater(() => root.sidebarContent?.focusActiveItem())
            // What it covers of the screen, for DAI's bubble to go beside it.
            Binding {
                target: GlobalStates
                property: "sidebarLeftCovers"
                value: GlobalStates.sidebarLeftOpen && !root.pin && !root.detach ? panelWindow.sidebarWidth : 0
            }
            // Changes once, at the end of the boot: only that is animated.
            property real bootFade: bootHidden ? 0 : 1
            Behavior on bootFade {
                NumberAnimation { duration: 320; easing.type: Easing.OutCubic } // BootSplash's fade-out
            }
            function checkBarOrder() {
                if (!root.pin || root.detach) return;
                barOrderCheck.tries = 0;
                barOrderCheck.restart();
            }
            Connections {
                target: GlobalStates
                function onBarCreated(screenName) {
                    if (screenName === panelWindow.screen?.name) panelWindow.checkBarOrder();
                }
            }
            Timer {
                id: barOrderCheck
                property int tries: 0
                interval: 300 // the bar maps once it has drawn its first frame
                onTriggered: barOrderProc.running = true
            }
            Process {
                id: barOrderProc
                command: ["niri", "msg", "--json", "layers"]
                stdout: StdioCollector {
                    onStreamFinished: panelWindow.applyBarOrder(text)
                }
            }
            function applyBarOrder(text) {
                if (!root.pin || root.detach) return;
                let layers;
                try {
                    layers = JSON.parse(text);
                } catch (e) {
                    return;
                }
                const here = layers.filter(l => l.output === panelWindow.screen?.name).map(l => l.namespace);
                const sidebar = here.indexOf("quickshell:sidebarLeft");
                const bar = here.findIndex(n => n === "quickshell:bar" || n === "quickshell:verticalBar");
                // Not mapped: it goes behind whatever is there when it maps.
                if (sidebar < 0) return;
                // No bar yet (still drawing its first frame): look again.
                if (bar < 0) {
                    if (++barOrderCheck.tries < 10) barOrderCheck.restart();
                    return;
                }
                if (sidebar > bar) return;
                console.log("[SidebarLeft] mapped before the bar on", panelWindow.screen?.name, "- mapping it again behind it");
                panelWindow.remapping = true;
                Qt.callLater(() => {
                    panelWindow.remapping = false;
                    if (++barOrderCheck.tries < 10) barOrderCheck.restart(); // confirm
                });
            }
            Connections {
                target: Preloader
                function onSidebarLeftChanged() {
                    if (Preloader.sidebarLeft && !root.detach)
                        panelWindow.keepMapped = true;
                }
            }
            function followFocusedScreen() {
                const s = Quickshell.screens.find(s => s.name === WM.focusedMonitor?.name);
                if (s && panelWindow.screen !== s) panelWindow.screen = s;
            }
            // Pinned: back on the monitor it was pinned on. Not connected (yet:
            // a dock or external screen can show up after the shell starts),
            // it waits on the focused one and moves there once it appears.
            function restorePinnedScreen() {
                if (!root.pin || root.detach) return;
                const name = Persistent.states.sidebar.left.screen;
                const s = Quickshell.screens.find(s => s.name === name);
                if (s) {
                    if (panelWindow.screen !== s) panelWindow.screen = s;
                } else if (!panelWindow.screen) {
                    panelWindow.followFocusedScreen();
                }
            }
            Connections {
                target: Quickshell
                function onScreensChanged() { panelWindow.restorePinnedScreen() }
            }

            Component.onCompleted: {
                panelWindow.reportStrip();
                panelWindow.restorePinnedScreen(); // re-attached (Ctrl+D) while pinned
                reallyVisible = GlobalStates.sidebarLeftOpen;
            }

            Connections {
                target: GlobalStates
                function onSidebarLeftOpenChanged() {
                    if (GlobalStates.sidebarLeftOpen) {
                        closeAnimTimer.stop();
                        if (root.pin) panelWindow.restorePinnedScreen();
                        else panelWindow.followFocusedScreen();
                        panelWindow.reallyVisible = true;
                        panelWindow.keepMapped = true;
                        // Focus the current tab (the chat's input): without an
                        // active focus item the panel got the keyboard but every
                        // key — typing, Ctrl+O/P/D — went nowhere until a click.
                        Qt.callLater(() => root.sidebarContent?.focusActiveItem());
                    } else {
                        GlobalStates.sidebarLeftPeek = false;
                        panelWindow.peekUsed = false;
                        closeAnimTimer.restart();
                    }
                }
            }

            // A peek (edge handle hover) is a glance until it is used: the
            // pointer stays inside it, away from the edge it came from, or
            // clicks it. Until then the keyboard stays with the window
            // underneath, and leaving closes it at once.
            property bool peekUsed: false
            onPeekUsedChanged: if (peekUsed) Qt.callLater(() => root.sidebarContent?.focusActiveItem())
            readonly property bool glancing: GlobalStates.sidebarLeftOpen && GlobalStates.sidebarLeftPeek
                && !root.pin && !panelWindow.peekUsed
            Timer {
                interval: 400
                running: panelWindow.glancing && sidebarLeftBackground.x === Appearance.sizes.gapsOut
                    && peekHover.hovered && peekHover.point.position.x > 48
                onTriggered: panelWindow.peekUsed = true
            }

            // Close once the pointer has been outside the panel a moment —
            // beside it in this window (not the edge margin it was opened
            // from) or anywhere else on screen.
            Timer {
                interval: panelWindow.glancing ? 100 : 350
                running: GlobalStates.sidebarLeftOpen && GlobalStates.sidebarLeftPeek && !root.pin
                    && ((outsideClickArea.containsMouse
                         && outsideClickArea.mouseX > sidebarLeftBackground.x + sidebarLeftBackground.width)
                        || GlobalFocusGrab.pointerOutside)
                onTriggered: panelWindow.hide()
            }

            Timer {
                id: closeAnimTimer
                interval: Appearance.animation.elementMoveExit.duration
                onTriggered: panelWindow.reallyVisible = false
            }

            property bool extend: false
            property real sidebarWidth: panelWindow.extend ? Appearance.sizes.sidebarWidthExtended : Appearance.sizes.leftSidebarWidth
            property var contentParent: sidebarLeftBackground

            function hide() {
                GlobalStates.sidebarLeftOpen = false
            }

            exclusionMode: ExclusionMode.Normal
            exclusiveZone: root.pin ? sidebarWidth : 0
            // Said to the rest of the shell (a live wallpaper pauses once the
            // windows cover what this strip leaves of the screen).
            readonly property string reservedOn: root.pin ? (panelWindow.screen?.name ?? "") : ""
            function reportStrip() { GlobalStates.reserveStrip("sidebarLeft", panelWindow.reservedOn, panelWindow.exclusiveZone) }
            onReservedOnChanged: panelWindow.reportStrip()
            onExclusiveZoneChanged: panelWindow.reportStrip()
            Component.onDestruction: GlobalStates.reserveStrip("sidebarLeft", "", 0)
            implicitWidth: Appearance.sizes.sidebarWidthExtended + Appearance.sizes.elevationMargin
            WlrLayershell.namespace: "quickshell:sidebarLeft"
            // Overlay so it stays above GlobalFocusGrab's click catcher (Top).
            WlrLayershell.layer: WlrLayer.Overlay
            // Open panels take the keyboard (Exclusive): these surfaces stay mapped
            // once built, so niri never sees them "open" and an OnDemand surface
            // only got the keyboard after a click — typing went to the window
            // underneath. Closing releases it.
            // A pinned sidebar is permanent: click-to-focus only.
            // An agent working underneath (MakeWay): its keys go to the apps.
            // A glancing peek leaves it to the window underneath.
            WlrLayershell.keyboardFocus: !panelWindow.reallyVisible || MakeWay.active || panelWindow.glancing || panelWindow.snipping ? WlrKeyboardFocus.None
                : root.pin ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive
            color: "transparent"

            anchors {
                top: true
                left: true
                bottom: true
            }

            margins {
                top: Config.options.bar.bottom ? 0 : root.barEdgeMargin
                bottom: Config.options.bar.bottom ? root.barEdgeMargin : 0
            }

            // Pinned, only the panel's own reserved strip takes input: the
            // window is wider (extended width, shadow), and that transparent
            // rest lies over the windows beside it.
            // An agent working underneath (MakeWay): its clicks go through.
            mask: !panelWindow.reallyVisible || panelWindow.bootHidden || panelWindow.snipping || MakeWay.active ? noInput : root.pin ? pinnedMask : openMask
            Region {
                id: openMask
                item: fullMaskArea
            }
            Region {
                id: pinnedMask
                item: pinnedMaskArea
            }
            Region { id: noInput }
            // Niri's blur behind the body (NiriConfig.panelBlur), while open;
            // not while an agent's screenshot hides the panel (MakeWay.capture).
            readonly property bool blurred: NiriConfig.panelBlur && panelWindow.reallyVisible && !panelWindow.bootHidden
                && !MakeWay.capture && !panelWindow.snipping
            BackgroundEffect.blurRegion: panelWindow.blurred ? blurArea : null
            BlurCommit { blur: panelWindow.blurred }
            Region {
                id: blurArea
                item: sidebarLeftBackground
                radius: sidebarLeftBackground.radius
            }

            // A pinned sidebar is part of the layout, not a popup: keep it out
            // of the dismissable set (it would also keep the click catcher up).
            onReallyVisibleChanged: panelWindow.syncDismissable()
            function syncDismissable() {
                if (panelWindow.reallyVisible && !root.pin)
                    GlobalFocusGrab.addDismissable(panelWindow);
                else
                    GlobalFocusGrab.removeDismissable(panelWindow);
            }
            Connections {
                target: root
                function onPinChanged() { panelWindow.syncDismissable() }
            }
            Connections {
                target: GlobalFocusGrab
                function onDismissed() {
                    if (GlobalFocusGrab.spares(panelWindow) || root.pin) return;
                    panelWindow.hide();
                }
            }

            // Content
            Item {
                id: fullMaskArea
                anchors.fill: parent
            }
            Item {
                id: pinnedMaskArea
                anchors { top: parent.top; bottom: parent.bottom; left: parent.left }
                width: panelWindow.sidebarWidth
            }

            // Beside the panel: closes it, unless pinned (part of the layout).
            MouseArea {
                hoverEnabled: true
                cursorShape: root.pin ? Qt.ArrowCursor : Qt.PointingHandCursor
                id: outsideClickArea
                anchors.fill: parent
                onClicked: if (!root.pin) panelWindow.hide()
            }

            StyledRectangularShadow {
                target: sidebarLeftBackground
                radius: sidebarLeftBackground.radius
                visible: !Persona.shapes && !Cyberpunk.frames // the theme frames draw their own
                // With the panel: a shadow left at full opacity drew at the
                // screen's left edge while it was closed.
                opacity: sidebarLeftBackground.opacity
            }
            Rectangle {
                id: sidebarLeftBackground
                anchors.top: parent.top
                anchors.topMargin: Appearance.sizes.gapsOut
                width: panelWindow.sidebarWidth - Appearance.sizes.gapsOut - Appearance.sizes.elevationMargin
                height: parent.height - Appearance.sizes.gapsOut * 2
                // Persona style: the slanted comic-panel frame (same as the
                // popups) replaces the rounded body.
                color: Persona.shapes || Cyberpunk.frames ? "transparent" : Appearance.colors.colLayer0
                border.width: Persona.shapes || Cyberpunk.frames ? 0 : 1
                border.color: ColorUtils.transparentize(Appearance.colors.colLayer0Border, 0.8)
                radius: Appearance.rounding.screenRounding - Appearance.sizes.gapsOut + 1

                PersonaFrame {
                    visible: Persona.shapes
                    anchors.fill: parent
                    z: -1
                    color: Appearance.colors.colLayer0
                }
                // Background art without the frame (shapes off, art on)
                PersonaTexture {
                    visible: Persona.halftone && !Persona.shapes
                    anchors.fill: parent
                    anchors.margins: parent.border.width
                }
                // Cyberpunk theme: the HUD frame (cut corners)
                CyberpunkFrame {
                    visible: Cyberpunk.frames
                    anchors.fill: parent
                    z: -1
                    color: Appearance.colors.colLayer0
                }
                // Chiikawa theme: a wash of its colour, the character in the corner
                ChiikawaDecor {
                    anchors.fill: parent
                    anchors.margins: parent.border.width
                }
                // Ghibli theme: a wash of its colour, the spirit in the corner
                GhibliDecor {
                    anchors.fill: parent
                    anchors.margins: parent.border.width
                }

                readonly property bool sidebarOpen: GlobalStates.sidebarLeftOpen
                // Nothing drawn while closed (the surface stays mapped).
                // (≈invisible while booting: draws once so textures are uploaded)
                // Faded while an agent works underneath, gone from its screenshots.
                opacity: panelWindow.snipping ? 0 : (panelWindow.reallyVisible
                    ? Math.max(panelWindow.bootFade, Preloader.prerender ? 0.004 : 0)
                    : (Preloader.prerender ? 0.004 : 0)) * MakeWay.fade(0.9)

                // Why clicks go through it now, and how to stop the agent.
                Rectangle {
                    z: 100
                    visible: MakeWay.active
                    anchors.top: parent.top
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.topMargin: 8
                    width: makeWayLabel.implicitWidth + 24
                    height: makeWayLabel.implicitHeight + 10
                    radius: Math.min(height / 2, Appearance.rounding.full)
                    color: Appearance.colors.colPrimary
                    StyledText {
                        id: makeWayLabel
                        anchors.centerIn: parent
                        text: Translation.tr("DAI is working under this panel · Mod+Shift+Esc stops it")
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colOnPrimary
                    }
                }
                // Closed: wholly off the screen, its shadow's reach too. It
                // used to stop at gapsOut - width, which left its last 5 px
                // (and the shadow beyond) on the left edge: a line there, and
                // the panel's text in that strip while it closed.
                x: sidebarOpen ? Appearance.sizes.gapsOut : -(width + 3 * Appearance.sizes.elevationMargin)

                // On the panel itself, not on the item on top below: hover goes
                // to the topmost item under the pointer and its ancestors, so a
                // HoverHandler on a covering item took it from every HoverHandler
                // inside (buttons shown on hover never showed).
                HoverHandler { id: peekHover }
                // On top of everything inside: a widget's own MouseArea would keep the
                // press from a handler on the panel itself.
                Item {
                    anchors.fill: parent
                    z: 1000
                    PointHandler {
                        acceptedButtons: Qt.AllButtons
                        onActiveChanged: if (active) panelWindow.peekUsed = true
                    }
                }

                // A peek (edge handle hover) slides in at the dock's pace.
                readonly property var enterAnim: GlobalStates.sidebarLeftPeek
                    ? Appearance.animation.elementMoveFast
                    : Appearance.animation.elementMoveEnter
                Behavior on x {
                    NumberAnimation {
                        duration: sidebarLeftBackground.sidebarOpen
                            ? sidebarLeftBackground.enterAnim.duration
                            : Appearance.animation.elementMoveExit.duration
                        easing.type: sidebarLeftBackground.sidebarOpen
                            ? sidebarLeftBackground.enterAnim.type
                            : Appearance.animation.elementMoveExit.type
                        easing.bezierCurve: sidebarLeftBackground.sidebarOpen
                            ? sidebarLeftBackground.enterAnim.bezierCurve
                            : Appearance.animation.elementMoveExit.bezierCurve
                    }
                }

                Behavior on width {
                    animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
                }

                MouseArea {
                    hoverEnabled: true
                    cursorShape: Qt.ArrowCursor
                    anchors.fill: parent
                    onClicked: (mouse) => { mouse.accepted = true }
                }

                Keys.onPressed: (event) => {
                    if (event.key === Qt.Key_Escape) {
                        panelWindow.hide();
                    }
                    if (GlobalStates.sidebarLeftKey(event)) event.accepted = true;
                }
            }
        }
    }

    Loader {
        id: detachedSidebarLoader
        active: false

        sourceComponent: FloatingWindow {
            id: detachedSidebarRoot
            property var contentParent: detachedSidebarBackground
            color: "transparent"

            visible: GlobalStates.sidebarLeftOpen
            onVisibleChanged: {
                if (!visible) GlobalStates.sidebarLeftOpen = false;
            }
            
            Rectangle {
                id: detachedSidebarBackground
                anchors.fill: parent
                color: Appearance.colors.colWindow

                Keys.onPressed: (event) => {
                    if (GlobalStates.sidebarLeftKey(event)) event.accepted = true;
                }
            }
        }
    }

    IpcHandler {
        target: "sidebarLeft"

        // Pinned (docked), its key (Mod+Space) parks it; parked, it opens
        // it pinned.
        function toggle(): void {
            if (root.forcedOpen && GlobalStates.sidebarLeftOpen) root.park()
            else if (root.parked && !root.detach && !GlobalStates.sidebarLeftOpen) root.unpark()
            else GlobalStates.sidebarLeftOpen = !GlobalStates.sidebarLeftOpen
        }

        function close(): void {
            if (root.forcedOpen) root.park()
            else GlobalStates.sidebarLeftOpen = false
        }

        function open(): void {
            if (root.parked && !root.detach && !GlobalStates.sidebarLeftOpen) root.unpark()
            else GlobalStates.sidebarLeftOpen = true
        }
    }
}
