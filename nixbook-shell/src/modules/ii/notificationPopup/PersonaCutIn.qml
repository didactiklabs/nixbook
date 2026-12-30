pragma ComponentBehavior: Bound

import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Services.Notifications

/**
 * Persona "cut-in" for critical notifications: a full-screen overlay with the
 * sender's picture slashing across the screen in a jagged band, a slanted
 * dialogue box with the message typed out, a skewed name tag with the speech
 * tail, the "next" triangle and the calendar badge. Shown on the focused
 * monitor while the Persona style is on, never while locked or silenced (DND).
 *
 * Click: run the notification's default action and dismiss. Right click /
 * Escape / Enter / Space: dismiss (the notification stays in the centre).
 * Reply (when the app supports it, Notifications.replyMethod): an inline
 * reply opens a box under the dialogue (Enter sends, Esc cancels), else the
 * app's own Reply action / conversation opens. Several critical
 * notifications queue up.
 */
Scope {
    id: root

    property var queue: []
    readonly property var current: root.queue.length > 0 ? root.queue[0] : null
    // An agent working underneath (services/MakeWay.qml) is told it shows,
    // and may set it aside: hidden while it works, back after.
    onCurrentChanged: MakeWay.setCutIn("persona", root.current !== null)
    Component.onDestruction: MakeWay.setCutIn("persona", false)
    // An agent acting on the desktop: this one and those queued are
    // dismissed, as Escape would (they stay in the notification centre).
    Connections {
        target: MakeWay
        function onClearCutIns() {
            if (!root.current) return;
            root.queue = [root.current];
            root.dismiss();
        }
    }
    readonly property bool enabled: Persona.enabled && Persona.shapes

    // Why `n` gets a cut-in ("" = it doesn't): Notifications.cutInVerdict.
    function cutInReason(n) {
        const v = Notifications.cutInVerdict(n);
        return v.cutIn ? v.reason : "";
    }
    function wantsCutIn(n) {
        return root.cutInReason(n) !== "";
    }
    // A slanted-panel action button (actions, Reply).
    component CutInButton: RippleButton {
        id: cutInButton
        property string label
        property real maxWidth: Infinity
        implicitHeight: 34
        implicitWidth: cutInLabel.implicitWidth + 30
        width: Math.min(implicitWidth, maxWidth)
        buttonRadius: 0
        colBackground: cutInButton.toggled ? Persona.shadowColor : Persona.spec.frame
        colBackgroundHover: Persona.shadowColor
        contentItem: StyledText {
            id: cutInLabel
            anchors.centerIn: parent
            width: Math.min(implicitWidth, cutInButton.width - 30)
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: cutInButton.label.toUpperCase()
            font.family: Persona.titleFont
            font.pixelSize: Appearance.font.pixelSize.normal
            font.weight: Font.Bold
            color: Persona.spec.ink
        }
    }

    property var lastSeen: null
    function show(n) {
        // A newer copy of a cut-in still queued or on screen (a chat thread
        // re-posted with one more message) takes its place: no second cut-in
        // or sound for the same conversation.
        const replaces = (Config.options?.notifications?.cutIn?.mergeUpdates ?? true) ? n.replaces ?? [] : [];
        const index = root.queue.findIndex(q => replaces.includes(q.notificationId));
        if (index !== -1 && !(index === 0 && leaveAnim.running)) {
            if (index === 0) root.swapping = true;
            root.queue = root.queue.map((q, i) => i === index ? n : q);
            return;
        }
        // Its cut-in already left, within the cooldown: no new one.
        if (n.cutInUpdateOnly) return;
        Notifications.playCutInSound(n);
        root.queue = root.queue.concat([n]);
    }
    // The cut-in on screen is being swapped for its newer copy: keep it up.
    property bool swapping: false
    function next() {
        root.queue = root.queue.slice(1);
    }
    function dismiss() {
        cutIn.leave(() => root.next());
    }
    function activate() {
        const n = root.current;
        if (n && n.actions.some(a => a.identifier === "default"))
            Notifications.attemptInvokeAction(n.notificationId, "default");
        root.dismiss();
    }

    Connections {
        target: Notifications
        function onNotify(n) {
            root.lastSeen = n;
            if (root.enabled && !Notifications.silent && !GlobalStates.screenLocked && root.wantsCutIn(n))
                root.show(n);
        }
        // Discarded elsewhere (centre, app withdrew it): drop it from the queue.
        function onDiscard(id) {
            if (root.current?.notificationId === id) root.dismiss();
            else root.queue = root.queue.filter(n => n.notificationId !== id);
        }
        // Long gone from the list and about to be destroyed.
        function onRetiring(notifs) {
            root.queue = root.queue.filter(n => !notifs.includes(n));
            const n = root.lastSeen;
            if (n && notifs.includes(n))
                root.lastSeen = { appName: n.appName, summary: n.summary, body: n.body, urgency: n.urgency,
                    hints: n.hints, cutInCooledDown: n.cutInCooledDown };
        }
    }

    Connections {
        target: GlobalStates
        // The Chiikawa, Cyberpunk and Ghibli themes preview their own
        // (ChiikawaAlert, CyberpunkCutIn, GhibliCutIn).
        enabled: !Chiikawa.enabled && !Cyberpunk.enabled && !Ghibli.enabled
        function onPersonaCutInPreviewChanged() {
            root.show({ notificationId: -1, summary: Translation.tr("Preview"), body: Translation.tr("This is how a cut-in notification looks."),
                appName: "nixbook-shell", appIcon: "", image: UserAvatar.source, actions: [], time: Date.now() });
        }
    }

    IpcHandler {
        target: "personaCutIn"
        // Preview: `nixbook-shell ipc call personaCutIn test "Name" "Message"`
        // What the last notification contained and whether it got a cut-in —
        // to write rules: `nixbook-shell ipc call personaCutIn explain`
        function explain(): string {
            const n = root.lastSeen;
            if (!n) return "no notification received since the shell started";
            const hints = n.hints ?? {};
            // A loop: Qt's JavaScript engine has no Object.fromEntries.
            const plainHints = {};
            for (const k of Object.keys(hints)) {
                if (typeof hints[k] !== "object") plainHints[k] = hints[k];
            }
            return JSON.stringify({
                app: n.appName, title: n.summary, text: n.body, urgency: n.urgency,
                hints: plainHints,
                cutIn: (v => v.cutIn ? v.reason : (v.reason ? `no (${v.reason})` : "no"))(Notifications.cutInVerdict(n))
            }, null, 2);
        }
        // Would a notification like this get a cut-in, and which rule decides:
        // `nixbook-shell ipc call personaCutIn check Instagram "Victor" "hi"`
        function check(app: string, title: string, text: string): string {
            const v = Notifications.cutInVerdict({ appName: app, summary: title, body: text, hints: {} });
            return v.cutIn ? `cut-in: ${v.reason}` : (v.reason ? `no cut-in: ${v.reason}` : "no cut-in: no rule matches");
        }
        function test(name: string, message: string): void {
            root.show({ notificationId: -1, summary: name, body: message, appName: "nixbook-shell", appIcon: "", image: "", actions: [], time: Date.now() });
        }
    }

    PanelWindow {
        id: cutIn
        // Stays mapped while the theme is on: mapping a new surface (and Qt's
        // new GL context) stalled the first frames of the slam-in. Between
        // cut-ins it is a transparent 1 px surface with no input region and
        // no keyboard focus; the screen follows focus only when one shows.
        readonly property bool shown: root.current !== null
        visible: root.enabled || shown
        function followFocusedScreen() {
            const s = Quickshell.screens.find(s => s.name === WM.focusedMonitor?.name);
            if (s && cutIn.screen !== s) cutIn.screen = s;
        }
        Component.onCompleted: followFocusedScreen()
        onShownChanged: if (shown) followFocusedScreen()
        WlrLayershell.namespace: "quickshell:personaCutIn"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: shown && !MakeWay.active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        // While an agent works underneath, its clicks go through.
        mask: shown && !MakeWay.active ? null : noInput
        Region { id: noInput }
        exclusionMode: ExclusionMode.Ignore
        anchors { top: shown; bottom: shown; left: shown; right: shown }
        implicitWidth: shown ? (cutIn.screen?.width ?? 1) : 1
        implicitHeight: shown ? (cutIn.screen?.height ?? 1) : 1
        color: "transparent"

        readonly property var n: root.current
        readonly property var spec: Persona.spec
        // The screen's size, not the window's: the entrance starts before
        // the 1 px surface has grown.
        readonly property real w: cutIn.screen?.width ?? width
        readonly property real h: cutIn.screen?.height ?? height
        readonly property string fullBody: NotificationUtils.plainText(
            NotificationUtils.processNotificationBody(n?.body ?? "", n?.appName ?? "")).trim()
        // Phone chats mirrored by KDE Connect: title = the phone app or the
        // conversation, body = "sender: message" lines (the whole thread). The
        // last message's sender goes on the name tag, the title next to the
        // app name.
        readonly property var mirrored: (v => (n?.appName ?? "") === "KDE Connect" && v.sender !== "" && v.text !== "" ? v : null)(
            NotificationUtils.lastMessage(fullBody))
        readonly property string bodyText: (mirrored ? mirrored.text : fullBody)
            || NotificationUtils.plainText(n?.summary).trim()
        readonly property string speaker: mirrored ? mirrored.sender
            : ((n?.body ? NotificationUtils.plainText(n?.summary) : n?.appName) || n?.appName || "")
        readonly property var replyMethod: n ? Notifications.replyMethod(n) : null
        property bool replying: false
        onReplyingChanged: if (replying) Qt.callLater(() => replyInput.forceActiveFocus())
        function sendReply() {
            if (Notifications.sendReply(cutIn.n?.notificationId ?? -1, replyInput.text)) {
                replyInput.text = "";
                cutIn.replying = false;
                root.dismiss();
            }
        }

        // 0 → 1 entrance, reversed on leave.
        property real t: 0
        property var afterLeave: null
        function leave(cb) {
            afterLeave = cb;
            leaveAnim.restart();
        }
        onNChanged: {
            if (!n) return;
            if (root.swapping) {
                root.swapping = false;
                typed = 0;
                return;
            }
            leaveAnim.stop();
            t = 0;
            typed = 0;
            replying = false;
            replyInput.text = "";
            enterAnim.restart();
        }
        NumberAnimation on t {
            id: enterAnim
            running: false
            to: 1
            duration: 420
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Persona.curves.slam
        }
        SequentialAnimation {
            id: leaveAnim
            NumberAnimation { target: cutIn; property: "t"; to: 0; duration: 200; easing.type: Easing.InCubic }
            ScriptAction { script: { const cb = cutIn.afterLeave; cutIn.afterLeave = null; if (cb) cb(); } }
        }

        // Typewriter reveal of the message.
        property int typed: 0
        Timer {
            running: cutIn.shown && cutIn.t > 0.6 && cutIn.typed < cutIn.bodyText.length
            interval: 16
            repeat: true
            onTriggered: cutIn.typed = Math.min(cutIn.bodyText.length, cutIn.typed + 2)
        }

        Item {
            id: keyTarget
            opacity: cutIn.shown ? MakeWay.fade(0.5, "cutIn") : 0
            width: cutIn.w
            height: cutIn.h
            focus: true
            Keys.onPressed: event => {
                if ([Qt.Key_Escape, Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) {
                    // First press finishes the typing, the next one dismisses.
                    if (cutIn.typed < cutIn.bodyText.length) cutIn.typed = cutIn.bodyText.length;
                    else root.dismiss();
                    event.accepted = true;
                }
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: mouse => mouse.button === Qt.RightButton ? root.dismiss() : root.activate()
            }

            // Scrim
            Rectangle {
                anchors.fill: parent
                color: "#000000"
                opacity: 0.45 * Math.min(1, cutIn.t * 2)
            }

            // ---- cut-in band with the picture (from the right, slashing down-left)
            Item {
                id: band
                anchors.fill: parent
                opacity: Math.min(1, cutIn.t * 1.5)
                transform: Translate { x: (1 - cutIn.t) * cutIn.w * 0.45; y: (1 - cutIn.t) * -cutIn.h * 0.12 }

                // Band polygon (outer = black outline, mid = light border, inner = picture)
                function poly(inset) {
                    const w = cutIn.w, h = cutIn.h;
                    return [
                        Qt.point(w * 0.40 + inset * 1.6, h * 0.70 - inset),
                        Qt.point(w * 0.93 + inset, h * 0.05 + inset * 0.3),
                        Qt.point(w + 40, h * 0.06 + inset),
                        Qt.point(w + 40, h * 0.62 - inset),
                        Qt.point(w * 0.47 + inset * 0.4, h * 0.86 - inset * 1.2),
                    ];
                }
                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        fillColor: cutIn.spec.frame
                        strokeWidth: 0
                        PathPolyline { path: band.poly(-18) }
                    }
                    ShapePath {
                        fillColor: cutIn.spec.frameBorder
                        strokeWidth: 0
                        PathPolyline { path: band.poly(-7) }
                    }
                }
                // Accent slash behind the band (P5 red, P3R cyan, P4 yellow)
                Shape {
                    anchors.fill: parent
                    z: -1
                    ShapePath {
                        fillColor: Persona.shadowColor
                        strokeWidth: 0
                        PathPolyline {
                            path: [
                                Qt.point(cutIn.w * 0.34, cutIn.h * 0.80), Qt.point(cutIn.w * 0.90, cutIn.h * 0.0),
                                Qt.point(cutIn.w * 0.96, cutIn.h * 0.0), Qt.point(cutIn.w * 0.39, cutIn.h * 0.84)
                            ]
                        }
                    }
                }

                // Picture, masked to the inner polygon. The layer covers only
                // the polygon's columns (from w * 0.40): a smaller pass on each
                // frame of the face's zoom-in.
                readonly property real layerX: cutIn.w * 0.40
                Item {
                    id: pictureLayer
                    x: band.layerX
                    width: cutIn.w + 40 - band.layerX
                    height: parent.height
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: bandMask
                        maskThresholdMin: 0.5
                    }
                    Rectangle { // background for icons
                        anchors.fill: parent
                        color: cutIn.spec.surface3 ?? cutIn.spec.frame
                    }
                    PersonaTexture {
                        anchors.fill: parent
                        opacity: 0.5
                    }
                    Image {
                        id: face
                        readonly property bool ok: (cutIn.n?.image ?? "") !== "" && status !== Image.Error
                        visible: ok
                        x: cutIn.w * 0.42 - band.layerX; y: -cutIn.h * 0.05
                        width: cutIn.w * 0.62; height: cutIn.h * 0.95
                        source: cutIn.n?.image ?? ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        rotation: -6
                        scale: 1.0 + (1 - cutIn.t) * 0.15
                    }
                    IconImage {
                        visible: !face.ok
                        x: cutIn.w * 0.60 - band.layerX; y: cutIn.h * 0.14
                        implicitSize: Math.min(cutIn.w, cutIn.h) * 0.42
                        rotation: -8
                        source: (cutIn.n?.appIcon ?? "") !== "" ? Quickshell.iconPath(cutIn.n.appIcon, "dialog-warning") : Quickshell.iconPath("dialog-warning")
                    }
                }
                Shape {
                    id: bandMask
                    x: pictureLayer.x
                    width: pictureLayer.width
                    height: pictureLayer.height
                    visible: false
                    layer.enabled: true
                    ShapePath {
                        fillColor: "white"
                        strokeWidth: 0
                        PathPolyline { path: band.poly(0).map(p => Qt.point(p.x - band.layerX, p.y)) }
                    }
                }
            }

            // ---- date badge (top-left)
            Column {
                x: 40 - (1 - cutIn.t) * 120
                y: 30
                opacity: cutIn.t
                rotation: -8
                spacing: -14
                StyledText {
                    text: Qt.formatDate(new Date(), "M/d")
                    font.family: Persona.titleFont
                    font.pixelSize: 84
                    font.weight: Font.Black
                    color: cutIn.spec.ink
                    style: Text.Outline
                    styleColor: cutIn.spec.frame
                }
                StyledText {
                    x: 60
                    text: Qt.formatDate(new Date(), "dddd").toUpperCase()
                    font.family: Persona.titleFont
                    font.pixelSize: 34
                    font.weight: Font.Bold
                    color: cutIn.spec.frame
                    style: Text.Outline
                    styleColor: cutIn.spec.ink
                }
            }

            // ---- dialogue box
            Item {
                id: dialog
                readonly property real bx: cutIn.w * 0.27
                readonly property real bw: cutIn.w * 0.46
                readonly property real bh: Math.max(cutIn.h * 0.16, dialogText.implicitHeight + 70)
                // Actions and the reply box hang under the box: lift it so they stay on screen.
                readonly property real footer: (actions.height > 0 ? 26 + actions.height : 0)
                    + (replyBox.visible ? 16 + replyBox.height : 0)
                readonly property real by: Math.min(cutIn.h * 0.76, cutIn.h - bh - footer - 32)
                anchors.fill: parent
                opacity: Math.min(1, Math.max(0, cutIn.t * 1.6 - 0.3))
                transform: Translate { x: -(1 - cutIn.t) * 160; y: (1 - cutIn.t) * 60 }

                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath { // light outer border
                        fillColor: cutIn.spec.frameBorder
                        strokeWidth: 0
                        PathPolyline {
                            path: [
                                Qt.point(dialog.bx - 10, dialog.by + 4), Qt.point(dialog.bx + dialog.bw + 14, dialog.by - 22),
                                Qt.point(dialog.bx + dialog.bw + 6, dialog.by + dialog.bh + 8), Qt.point(dialog.bx + 4, dialog.by + dialog.bh + 14)
                            ]
                        }
                    }
                    ShapePath { // body
                        fillColor: cutIn.spec.frame
                        strokeWidth: 0
                        PathPolyline {
                            path: [
                                Qt.point(dialog.bx, dialog.by + 10), Qt.point(dialog.bx + dialog.bw, dialog.by - 12),
                                Qt.point(dialog.bx + dialog.bw - 6, dialog.by + dialog.bh), Qt.point(dialog.bx + 12, dialog.by + dialog.bh + 4)
                            ]
                        }
                    }
                    ShapePath { // "next" triangle
                        fillColor: cutIn.spec.frameBorder
                        strokeWidth: 0
                        PathPolyline {
                            path: [
                                Qt.point(dialog.bx + dialog.bw - 110, dialog.by + dialog.bh - 14), Qt.point(dialog.bx + dialog.bw + 70, dialog.by - 4),
                                Qt.point(dialog.bx + dialog.bw - 60, dialog.by + dialog.bh + 2)
                            ]
                        }
                    }
                }

                StyledText {
                    id: dialogText
                    x: dialog.bx + 48
                    y: dialog.by + 26
                    width: dialog.bw - 190
                    textFormat: Text.PlainText
                    text: cutIn.bodyText.substring(0, cutIn.typed)
                    wrapMode: Text.Wrap
                    maximumLineCount: 5
                    elide: Text.ElideRight
                    font.pixelSize: Math.round(Appearance.font.pixelSize.huge * 1.15)
                    font.weight: Font.DemiBold
                    color: cutIn.spec.ink
                }

                // Name tag (skewed, one inverted letter) with the speech tail
                Item {
                    id: nameTag
                    x: dialog.bx - 40
                    y: dialog.by - 58
                    rotation: -6
                    scale: 0.6 + 0.4 * cutIn.t
                    width: nameText.implicitWidth + 64
                    height: nameText.implicitHeight + 16
                    Shape {
                        anchors.fill: parent
                        ShapePath {
                            fillColor: cutIn.spec.bubble
                            strokeColor: cutIn.spec.frame
                            strokeWidth: 3
                            PathPolyline {
                                path: [
                                    Qt.point(0, 10), Qt.point(nameTag.width, 0), Qt.point(nameTag.width - 10, nameTag.height),
                                    Qt.point(nameTag.width * 0.62, nameTag.height), Qt.point(nameTag.width * 0.66, nameTag.height + 26),
                                    Qt.point(nameTag.width * 0.48, nameTag.height), Qt.point(12, nameTag.height - 2), Qt.point(0, 10)
                                ]
                            }
                        }
                    }
                    Text {
                        id: nameText
                        anchors.centerIn: parent
                        anchors.horizontalCenterOffset: 4
                        textFormat: Text.RichText
                        // Invert one letter, like the games' name plates.
                        text: {
                            const name = cutIn.speaker;
                            if (name.length < 3) return name;
                            const i = 1 + (name.length * 7) % (name.length - 1);
                            const esc = s => s.replace(/&/g, "&amp;").replace(/</g, "&lt;");
                            return `${esc(name.slice(0, i))}<span style="background-color:${cutIn.spec.bubbleText};color:${cutIn.spec.bubble};">${esc(name[i])}</span>${esc(name.slice(i + 1))}`;
                        }
                        font.family: Persona.titleFont
                        font.pixelSize: 38
                        font.weight: Font.Bold
                        color: cutIn.spec.bubbleText
                    }
                }

                // App name + time
                StyledText {
                    x: dialog.bx + 48
                    y: dialog.by + dialog.bh - 26
                    text: `${cutIn.mirrored ? `${NotificationUtils.plainText(cutIn.n?.summary)} · ` : ""}${cutIn.n?.appName ?? ""} · ${Qt.formatTime(new Date(cutIn.n?.time ?? Date.now()), "hh:mm")}`
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: cutIn.spec.ink
                    opacity: 0.6
                }

                // Actions (wrap instead of running off the right edge)
                Flow {
                    id: actions
                    x: dialog.bx + 40
                    y: dialog.by + dialog.bh + 26
                    width: cutIn.w - x - 32
                    spacing: 10
                    CutInButton {
                        maxWidth: actions.width
                        visible: cutIn.replyMethod !== null
                        label: cutIn.replyMethod?.kind === "inline" ? Translation.tr("Reply")
                            : Translation.tr("Reply in %1").arg(cutIn.n?.appName || Translation.tr("the app"))
                        toggled: cutIn.replying
                        onClicked: {
                            if (cutIn.replyMethod?.kind === "inline") {
                                cutIn.replying = !cutIn.replying;
                                if (!cutIn.replying) keyTarget.forceActiveFocus();
                            } else {
                                Notifications.replyViaApp(cutIn.n.notificationId);
                                root.dismiss();
                            }
                        }
                    }
                    Repeater {
                        // The app's Reply action is the button above.
                        model: (cutIn.n?.actions ?? []).filter(a => a.identifier !== "default"
                            && a.identifier !== cutIn.replyMethod?.identifier).slice(0, 3)
                        delegate: CutInButton {
                            required property var modelData
                            maxWidth: actions.width
                            label: modelData.text
                            onClicked: {
                                Notifications.attemptInvokeAction(cutIn.n.notificationId, modelData.identifier);
                                root.dismiss();
                            }
                        }
                    }
                }

                // Inline reply: a slanted box under the actions.
                Item {
                    id: replyBox
                    visible: cutIn.replying
                    x: dialog.bx + 40
                    y: actions.y + actions.height + 16
                    width: dialog.bw - 40
                    height: Math.max(52, replyInput.contentHeight + 24)
                    rotation: -2
                    Rectangle {
                        x: 6; y: 6
                        width: parent.width; height: parent.height
                        color: Persona.shadowColor
                    }
                    Rectangle {
                        anchors.fill: parent
                        color: cutIn.spec.frame
                        border.width: 3
                        border.color: cutIn.spec.frameBorder
                    }
                    MouseArea { // keep clicks in the box from dismissing
                        anchors.fill: parent
                        cursorShape: Qt.IBeamCursor
                        onClicked: replyInput.forceActiveFocus()
                    }
                    TextInput {
                        id: replyInput
                        anchors { left: parent.left; right: sendHint.left; verticalCenter: parent.verticalCenter; leftMargin: 18; rightMargin: 12 }
                        color: cutIn.spec.ink
                        selectionColor: Persona.shadowColor
                        font.pixelSize: Appearance.font.pixelSize.larger
                        font.weight: Font.DemiBold
                        clip: true
                        Keys.onReturnPressed: cutIn.sendReply()
                        Keys.onEnterPressed: cutIn.sendReply()
                        Keys.onEscapePressed: {
                            cutIn.replying = false;
                            keyTarget.forceActiveFocus();
                        }
                        StyledText {
                            visible: replyInput.text.length === 0
                            anchors.verticalCenter: parent.verticalCenter
                            text: cutIn.n?.inlineReplyPlaceholder || Translation.tr("Reply…")
                            font: replyInput.font
                            color: cutIn.spec.ink
                            opacity: 0.45
                        }
                    }
                    StyledText {
                        id: sendHint
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter; rightMargin: 16 }
                        text: Translation.tr("Enter ↵").toUpperCase()
                        font.family: Persona.titleFont
                        font.weight: Font.Bold
                        color: cutIn.spec.ink
                        opacity: replyInput.text.length > 0 ? 1 : 0.4
                    }
                }
            }
        }
    }
}
