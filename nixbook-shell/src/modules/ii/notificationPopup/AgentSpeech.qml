pragma ComponentBehavior: Bound

import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

/**
 * Claude speaking (services/Initiative.qml, `speaking`): not a notification
 * but the agent itself, on the left of the screen under the bar, a speech
 * bubble from the robot that is a small chat of its own: the user answers
 * in it (a field at the bottom, or a quick answer: Yes please, one click on
 * a reaction's Open, Summarize it…) and Claude answers there, saying what
 * it is doing meanwhile; the conversation goes to the side panel only when
 * asked (the expand button). Also how a chat of the side panel says it has
 * answered while the panel is closed (Initiative.chatDone), and what
 * Mod+C calls up to ask anything. Looks like the theme: a
 * Material card with a tail, a slanted Persona frame, a round pastel
 * Chiikawa bubble, a chamfered neon Cyberpunk panel, a paper Ghibli card.
 * Out of the way: once sent, the keys go back to your window (Mod+C takes
 * them again), and while it works with nobody at it, it is a small pill.
 * Left alone (not hovered, not typed in, someone at the computer: 25 s for a
 * word, 15 s for a reaction, 45 s and more after an answer) it fades away to the bar's bubble, its
 * conversation with it. Hovered, typed in or closed, it was read: the bar's
 * bubble then stays dark (Initiative.markRead).
 * Its other words come as small bubbles under it (Initiative.stacked), like
 * notifications: what it says while the bubble is taken, a word pushed aside,
 * its quiet words. A click opens one in the bubble; they fade away to the bar
 * after notifications.timeout, but for an offer waiting for a yes
 * (Initiative.stays).
 */
Scope {
    id: root

    readonly property var item: Initiative.speaking
    readonly property var chat: Initiative.chat
    readonly property bool conversing: Initiative.conversing
    readonly property bool responding: root.chat?.responding ?? false
    readonly property string style: Persona.enabled ? "persona" : Chiikawa.enabled ? "chiikawa"
        : Cyberpunk.enabled ? "cyberpunk" : Ghibli.enabled ? "ghibli" : "material"

    readonly property color bg: root.style === "persona" ? Persona.frameColor
        : root.style === "chiikawa" ? (Chiikawa.spec.background ?? "#fff6f8")
        : root.style === "cyberpunk" ? Cyberpunk.panel
        : root.style === "ghibli" ? Ghibli.paper
        : Appearance.colors.colPrimaryContainer
    readonly property color fg: root.style === "persona" ? Appearance.colors.colOnLayer1
        : root.style === "chiikawa" ? (Chiikawa.spec.ink ?? "#4a3a3f")
        : root.style === "cyberpunk" ? Cyberpunk.ink
        : root.style === "ghibli" ? Ghibli.ink
        : Appearance.colors.colOnPrimaryContainer
    readonly property color accent: root.style === "persona" ? Persona.stripeColor
        : root.style === "chiikawa" ? (Chiikawa.spec.accent ?? "#f29bb2")
        : root.style === "cyberpunk" ? Cyberpunk.glitchColor
        : root.style === "ghibli" ? Ghibli.accent
        : Appearance.colors.colPrimary
    readonly property color edge: root.style === "chiikawa" ? (Chiikawa.spec.line ?? "#7a5560")
        : root.style === "cyberpunk" ? Cyberpunk.accent
        : root.style === "ghibli" ? Ghibli.warm
        : root.accent
    readonly property string font: root.style === "cyberpunk" ? Cyberpunk.font
        : root.style === "ghibli" ? Ghibli.titleFont : Appearance.font.family.main
    readonly property bool square: root.style === "cyberpunk" || root.style === "persona"
    readonly property real radius: root.style === "chiikawa" ? 28 : root.style === "ghibli" ? 16
        : root.style === "material" ? Appearance.rounding.large : 0

    // The conversation, the last messages (their AiMessageData). The
    // messages themselves, not copies of their text: a streamed chunk then
    // re-reads only its own line, instead of every line being rebuilt.
    readonly property var lines: {
        if (!root.conversing || !root.chat) return []
        const out = []
        for (const id of root.chat.messageIDs) {
            const m = root.chat.messageByID[id]
            if (!m || (m.role !== "user" && m.role !== "assistant") || m.visibleToUser === false) continue
            out.push(m)
        }
        return out.slice(-8)
    }
    // While there is nothing to read yet: what it is doing, else thinking.
    readonly property string status: root.chat?.working ? (root.chat.doing || Translation.tr("Thinking…")) : ""
    // Its last answer, as it wrote it, without what it thought and did.
    readonly property string answer: {
        const m = root.lines[root.lines.length - 1]
        return m?.role === "assistant" ? m.content.replace(/<think>[\s\S]*?(<\/think>|$)/g, "").trim() : ""
    }
    // What it says when nothing is said yet in the bubble.
    readonly property bool asks: /[?？]\s*$/.test(root.item?.text ?? "")
    // Quick answers under what it said: {label, main, run}.
    readonly property var chips: {
        // The trust ladder (Trust.qml): a step of the bubble's DAI waiting
        // for the user's OK, before anything else; then the offer to stop
        // asking about a kind.
        const ap = root.chat?.approval ?? null
        if (ap) {
            const asked = [{ label: Translation.tr("Allow"), main: true, run: () => root.chat.approve(true) }]
            if (ap.class) asked.push({ label: Translation.tr("Always"), main: false, run: () => root.chat.approve(true, true) })
            asked.push({ label: Translation.tr("No"), main: false, run: () => root.chat.approve(false) })
            return asked
        }
        const sug = root.chat?.trustSuggestion ?? null
        if (sug) return [
            { label: Translation.tr("Stop asking"), main: true, run: () => root.chat.answerSuggestion(true) },
            { label: Translation.tr("Keep asking"), main: false, run: () => root.chat.answerSuggestion(false) }]
        const it = root.item
        if (!it || root.conversing) return []
        const out = []
        // Called up, nothing typed yet: what it is asked most, in one click.
        if (it.kind === "ask") return window.writing || !Initiative.online ? [] : [
            [Translation.tr("What's on my screen?"), Translation.trSaid("What's on my screen?")],
            [Translation.tr("What did I miss?"), Translation.trSaid("What did I miss?")],
        ].map(([label, said]) => ({ label, main: false, run: () => { window.release(); Initiative.reply(said) } }))
        if (it.accept) out.push({ label: Translation.tr("Yes, do it"), main: true, run: () => Initiative.accept() })
        else if ((it.actions ?? []).length > 0)
            for (const [i, a] of it.actions.entries())
                out.push({ label: a.label, main: i === 0, run: () => Initiative.act(a) })
        else if (root.asks && !Initiative.isAsk(it) && Initiative.online) {
            out.push({ label: Translation.tr("Yes, please"), main: true, run: () => Initiative.reply(Translation.tr("Yes, please.")) })
            out.push({ label: Translation.tr("No thanks"), main: false, run: () => Initiative.hush("dismissed") })
        }
        // A watch the user asked for: seen, nothing to silence.
        if (it.id && it.kind === "watch")
            out.push({ label: Translation.tr("OK"), main: out.length === 0, run: () => Initiative.hush("later") })
        else if (it.id) {
            out.push({ label: Translation.tr("Not now"), main: false, run: () => Initiative.hush("later") })
            out.push({ label: Translation.tr("Don't tell me this"), main: false, run: () => Initiative.hush("never") })
        }
        return out
    }

    // What the chips above are about, when they don't say it: a step waiting
    // for a yes, a kind of step to stop asking for.
    readonly property string question: {
        const ap = root.chat?.approval ?? null
        if (ap) return Translation.tr("DAI asks before: %1").arg((ap.server && ap.server !== "desktop" ? ap.server + ": " : "") + ap.summary)
        const sug = root.chat?.trustSuggestion ?? null
        return sug ? Translation.tr("Stop asking before: %1?").arg(sug.summary) : ""
    }

    PanelWindow {
        id: window
        visible: (root.item !== null || Initiative.stacked.length > 0) && !GlobalStates.screenLocked
        // Something is being written in the field: text, or a word still
        // being composed by the input method (Mozc, Lotus: not in `text` until
        // committed). It holds the bubble, its keyboard and its screen; the
        // composing part used to count for nothing, so the bubble faded away
        // in the middle of a word and took the text with it.
        readonly property bool writing: input.text.length > 0 || input.preeditText.length > 0
            || input.inputMethodComposing
        // On the focused monitor, but not moved while something is being
        // written: moving a layer surface remaps it.
        readonly property var focusedScreen: Quickshell.screens.find(s => s.name === WM.focusedMonitor?.name) ?? null
        property var shownScreen: null
        function followFocus() {
            if (!window.writing || window.shownScreen === null) window.shownScreen = window.focusedScreen
        }
        onFocusedScreenChanged: window.followFocus()
        onWritingChanged: window.followFocus()
        Component.onCompleted: window.followFocus()
        screen: window.shownScreen

        WlrLayershell.namespace: "quickshell:agentSpeech"
        WlrLayershell.layer: WlrLayer.Overlay
        // The keys when called up with them (Mod+C), until put
        // away (Escape, close, expand) or an agent starts acting (its keys
        // and clicks go to the apps then, the field only once clicked into);
        // else none, but while the pointer is over the bubble (niri picks
        // the keyboard on the press itself, so a click into the field still
        // types at once) or something was typed in it. It used to be
        // OnDemand all the time: niri handed it the keyboard when another
        // surface let go of it (a screenshot's region selector closing), its
        // field then counted as typing and it never faded.
        property bool grab: false
        readonly property bool wantsKeys: hover.hovered || window.writing
        // Sent: the keys go back to the window you were in, while DAI works
        // (they stayed here until Escape, which puts the bubble away).
        // Mod+C takes them again to answer (Initiative.key), a click too.
        function release() {
            window.grab = false
            if (!hover.hovered) input.focus = false
        }
        // The user is at it: the pointer over it, its keys, something written.
        readonly property bool attended: hover.hovered || window.grab || window.writing
        Binding { target: Initiative; property: "attended"; value: window.visible && window.attended }
        Binding { target: Initiative; property: "holdsKeys"; value: window.visible && card.activeFocus }
        // At work for a while and nobody at it: a small pill, out of the way
        // of what is under it, until there is something to read or to answer.
        // The pointer over it opens it again.
        property bool workedLong: false
        readonly property bool compactable: (root.chat?.working ?? false) && root.conversing && root.chips.length === 0
            && !window.attended && !threadList.shown
        onCompactableChanged: window.workedLong = false
        readonly property bool compact: window.compactable && window.workedLong
        Timer {
            interval: 4000
            running: window.compactable && !window.workedLong
            onTriggered: window.workedLong = true
        }
        // Nobody at the computer: nothing fades away unread.
        IdleMonitor {
            id: away
            enabled: root.item !== null
            timeout: 60
            respectInhibitors: false
        }
        WlrLayershell.keyboardFocus: MakeWay.active || GlobalStates.chatSnipping ? WlrKeyboardFocus.None
            : window.grab ? WlrKeyboardFocus.Exclusive : window.wantsKeys ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        // Only the card takes clicks; none while an agent works underneath.
        mask: MakeWay.active || GlobalStates.chatSnipping ? noInput : cardRegion
        Region {
            id: cardRegion
            item: root.item ? card : null
            Region { item: stackColumn }
        }
        Region { id: noInput }
        exclusiveZone: 0
        color: "transparent"
        anchors { top: true; left: true }
        readonly property bool barTop: !(Config.options.bar.bottom ?? false) && !(Config.options.bar.vertical ?? false)
        readonly property bool barLeft: (Config.options.bar.vertical ?? false) && !(Config.options.bar.bottom ?? false)
        margins {
            top: window.barTop ? Appearance.sizes.barHeight + 6 : 12
            left: window.barLeft ? Appearance.sizes.verticalBarWidth + 6 : 12
        }
        implicitWidth: window.cardWidth + 28
        readonly property real cardWidth: 376 * Math.max(1, Appearance.textScale)
        implicitHeight: stackColumn.y + stackColumn.implicitHeight + 24
        // Hidden (locked, put away): what was written stays, as a draft for
        // when it shows again (it is cleared once sent).
        onVisibleChanged: if (!visible) {
            window.grab = false
            input.focus = false
        }

        Connections {
            target: MakeWay
            function onActiveChanged() { if (MakeWay.active) window.grab = false }
        }
        Connections {
            target: Initiative
            function onFocusWanted() {
                window.grab = true
                focusLater.restart()
            }
        }
        Timer {
            id: focusLater
            interval: 60
            onTriggered: input.forceActiveFocus()
        }

        // An agent working underneath (services/MakeWay.qml): faded, and gone
        // from its screenshots.
        Item {
            anchors.fill: parent
            opacity: GlobalStates.chatSnipping ? 0 : MakeWay.fade(0.85, "speechBubble")
            // Slides in from the left, a little bounce (a snap in Persona).
            FocusScope {
                id: card
                visible: root.item !== null
                x: 12
                y: 14
                width: window.compact ? Math.min(window.cardWidth, pill.implicitWidth + 24) : window.cardWidth
                implicitHeight: window.compact ? pill.implicitHeight + 16 : body.implicitHeight + 28
                height: implicitHeight
                Behavior on width {
                    enabled: !Appearance.still
                    animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                }
                opacity: 0
                transform: Translate { id: slide; x: -60 }
                // What holds it on screen, and takes it back from fading.
                // Held: hovered, answering, something typed in it, or called up
                // with the keys (Mod+C). A field merely focused doesn't hold it.
                readonly property bool held: hover.hovered || root.responding || MakeWay.active
                    || window.writing || window.grab || GlobalStates.chatSnipping || away.isIdle
                onHeldChanged: if (held) card.stayOn()
                function stayOn() {
                    if (!leave.running) return
                    leave.stop()
                    card.opacity = 1
                    slide.x = 0
                    if (!card.held) unanswered.restart()
                }
                Connections {
                    target: root
                    function onItemChanged() {
                        leave.stop()
                        if (root.item) {
                            enter.restart()
                            if (window.visible) unanswered.restart()
                        }
                    }
                    function onLinesChanged() {
                        card.stayOn()
                        if (unanswered.running) unanswered.restart()
                    }
                }
                Component.onCompleted: if (root.item) enter.restart()
                ParallelAnimation {
                    id: enter
                    NumberAnimation { target: card; property: "opacity"; from: 0; to: 1; duration: root.style === "persona" ? 120 : 260 }
                    NumberAnimation { target: slide; property: "x"; from: -60; to: 0; duration: root.style === "persona" ? 140 : 420
                                      easing.type: root.style === "persona" ? Easing.OutQuart : Easing.OutBack }
                }
                ParallelAnimation {
                    id: leave
                    NumberAnimation { target: card; property: "opacity"; to: 0; duration: root.style === "persona" ? 160 : 420 }
                    NumberAnimation { target: slide; property: "x"; to: -24; duration: root.style === "persona" ? 160 : 420; easing.type: Easing.InCubic }
                    onFinished: Initiative.hush("wait")
                }

                // The tail, pointing up to the bar's robot.
                Rectangle {
                    visible: root.style !== "persona" && root.style !== "cyberpunk"
                    x: 26
                    y: -7
                    width: 16
                    height: 16
                    rotation: 45
                    color: root.bg
                    border.color: root.edge
                    border.width: root.style === "material" ? 0 : 2
                }
                PersonaFrame {
                    visible: root.style === "persona"
                    anchors.fill: parent
                }
                Rectangle {
                    visible: root.style !== "persona"
                    anchors.fill: parent
                    radius: Math.min(root.radius, height / 2)
                    color: root.bg
                    border.color: root.edge
                    border.width: root.style === "material" ? 0 : root.style === "cyberpunk" ? 2 : 3
                    // Covers the tail's base, so the bubble and the tail are one.
                    Rectangle {
                        visible: root.style !== "cyberpunk"
                        x: 22
                        y: root.style === "material" ? 0 : 3
                        width: 24
                        height: 8
                        color: root.bg
                    }
                }
                // Cyberpunk: a notched corner and a neon stripe.
                Item {
                    visible: root.style === "cyberpunk"
                    anchors { top: parent.top; right: parent.right }
                    width: Cyberpunk.chamfer * 0.7
                    height: width
                    clip: true
                    Rectangle {
                        width: parent.width * 1.42
                        height: width
                        x: parent.width - width / 2
                        y: -height / 2
                        rotation: 45
                        color: Cyberpunk.accent
                    }
                }
                Rectangle {
                    visible: root.style === "cyberpunk"
                    width: 4
                    anchors { top: parent.top; bottom: parent.bottom; left: parent.left; margins: 6 }
                    color: root.accent
                }

                // A file dropped anywhere on it goes with the next message.
                DropArea {
                    id: drop
                    anchors.fill: parent
                    enabled: Initiative.online && !(root.item?.accept)
                    keys: ["text/uri-list"]
                    onDropped: event => {
                        if (attacher.dropped(event)) event.acceptProposedAction()
                    }
                }
                HoverHandler {
                    id: hover
                    onHoveredChanged: if (hovered) Initiative.markRead()
                }

                component HeaderButton: MaterialSymbol {
                    id: headerButton
                    signal clicked()
                    property string tip: ""
                    iconSize: Appearance.font.pixelSize.normal
                    color: root.fg
                    opacity: headerMouse.containsMouse ? 1 : 0.6
                    MouseArea {
                        id: headerMouse
                        anchors.fill: parent
                        anchors.margins: -4
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: headerButton.clicked()
                    }
                    StyledToolTip {
                        text: headerButton.tip
                        extraVisibleCondition: headerMouse.containsMouse && headerButton.tip.length > 0
                    }
                }

                // At work: what it does, and a stop.
                RowLayout {
                    id: pill
                    visible: window.compact
                    anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 12 }
                    spacing: 8
                    MaterialSymbol {
                        text: "smart_toy"
                        fill: 1
                        iconSize: 17
                        color: root.accent
                    }
                    StyledText {
                        Layout.maximumWidth: window.cardWidth - 80
                        elide: Text.ElideRight
                        text: root.status
                        font.family: root.font
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: root.fg
                    }
                    HeaderButton {
                        text: "stop_circle"
                        tip: Translation.tr("Stop")
                        onClicked: root.chat?.stopResponse()
                    }
                }

                ColumnLayout {
                    id: body
                    visible: !window.compact
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14; leftMargin: root.style === "cyberpunk" ? 20 : 14 }
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Rectangle {
                            implicitWidth: 26
                            implicitHeight: 26
                            radius: root.square ? 0 : 13
                            color: root.accent
                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: "smart_toy"
                                fill: 1
                                iconSize: 17
                                color: root.bg
                                // Bobs while it thinks.
                                transform: Translate { id: bob }
                                SequentialAnimation {
                                    running: root.responding
                                    loops: Animation.Infinite
                                    NumberAnimation { target: bob; property: "y"; to: -2; duration: 260; easing.type: Easing.OutSine }
                                    NumberAnimation { target: bob; property: "y"; to: 1; duration: 260; easing.type: Easing.InOutSine }
                                    NumberAnimation { target: bob; property: "y"; to: 0; duration: 200; easing.type: Easing.InSine }
                                    PauseAnimation { duration: 240 }
                                    onRunningChanged: if (!running) bob.y = 0
                                }
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            StyledText {
                                Layout.fillWidth: true
                                text: root.style === "cyberpunk" ? "DAI //" : "DAI"
                                font.family: root.font
                                font.weight: Font.Bold
                                font.pixelSize: Appearance.font.pixelSize.normal
                                color: root.style === "persona" ? root.accent : root.fg
                            }
                            StyledText {
                                Layout.fillWidth: true
                                visible: text.length > 0
                                elide: Text.ElideRight
                                // What it is doing, or the chat window's tab it speaks for.
                                text: root.status || (root.item?.kind === "done" ? (root.item?.title ?? "") : "")
                                font.family: root.font
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: root.fg
                                opacity: 0.7
                            }
                        }
                        HeaderButton {
                            visible: Ai.history.length > 0 && !(root.item?.accept)
                            text: "forum"
                            color: threadList.visible ? root.accent : root.fg
                            // (It would lie over the search.)
                            tip: threadList.shown ? "" : Translation.tr("Earlier conversations")
                            onClicked: threadList.toggle()
                        }
                        HeaderButton {
                            id: copyAnswer
                            property bool copied: false
                            visible: root.conversing && !root.responding && root.answer.length > 0
                            text: copied ? "inventory" : "content_copy"
                            tip: Translation.tr("Copy the answer")
                            onClicked: {
                                Clipboard.copy(root.answer)
                                copied = true
                                copiedReset.restart()
                            }
                            Timer { id: copiedReset; interval: 1500; onTriggered: copyAnswer.copied = false }
                        }
                        HeaderButton {
                            visible: root.conversing
                            text: "add_comment"
                            tip: Translation.tr("New conversation (this one stays in the history)")
                            onClicked: Initiative.fresh()
                        }
                        HeaderButton {
                            visible: !(root.item?.accept)
                            text: "open_in_full"
                            tip: Translation.tr("Continue in a window")
                            onClicked: Initiative.expand()
                        }
                        HeaderButton {
                            text: "close"
                            tip: root.conversing ? Translation.tr("Put away (the robot's bubble brings it back)") : Translation.tr("Not now")
                            onClicked: Initiative.hush("later")
                        }
                    }

                    // The earlier conversations, searched by their titles:
                    // one clicked (or Enter) comes back here.
                    ColumnLayout {
                        id: threadList
                        property bool shown: false
                        property int at: 0
                        readonly property var found: threadList.shown ? Initiative.findThreads(threadSearch.text) : []
                        onFoundChanged: threadList.at = 0
                        Layout.fillWidth: true
                        visible: shown
                        spacing: 4
                        function toggle() {
                            threadList.shown = !threadList.shown
                            threadSearch.text = ""
                            window.grab = true
                            if (threadList.shown) Qt.callLater(() => threadSearch.forceActiveFocus())
                            else input.forceActiveFocus()
                        }
                        function open(thread) {
                            if (!thread) return
                            threadList.shown = false
                            Initiative.openThread(thread.id)
                            input.forceActiveFocus()
                        }
                        Connections {
                            target: root
                            function onItemChanged() { threadList.shown = false }
                        }
                        ToolbarTextField {
                            id: threadSearch
                            Layout.fillWidth: true
                            Layout.fillHeight: false
                            implicitHeight: 32
                            padding: 8
                            colBackground: Qt.alpha(root.fg, 0.08)
                            color: root.fg
                            font.family: root.font
                            placeholderTextColor: Qt.alpha(root.fg, 0.5)
                            placeholderText: Translation.tr("Search conversations")
                            Keys.onPressed: event => {
                                const step = event.key === Qt.Key_Down ? 1 : event.key === Qt.Key_Up ? -1 : 0
                                if (step !== 0) {
                                    threadList.at = Math.max(0, Math.min(threadList.found.length - 1, threadList.at + step))
                                    threadView.positionViewAtIndex(threadList.at, ListView.Contain)
                                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) threadList.open(threadList.found[threadList.at])
                                else if (event.key === Qt.Key_Escape) threadList.toggle()
                                else return
                                event.accepted = true
                            }
                        }
                        StyledText {
                            visible: threadList.found.length === 0
                            text: Translation.tr("No conversation matches.")
                            font.family: root.font
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: root.fg
                            opacity: 0.7
                        }
                        ListView {
                            id: threadView
                            Layout.fillWidth: true
                            implicitHeight: Math.min(contentHeight, 300)
                            clip: true
                            spacing: 2
                            boundsBehavior: Flickable.StopAtBounds
                            model: threadList.found
                            delegate: Rectangle {
                                id: threadRow
                                required property var modelData
                                required property int index
                                readonly property bool current: modelData.id === (root.chat?.chatId ?? "")
                                width: ListView.view.width
                                height: 28
                                radius: root.square ? 0 : 8
                                color: threadRow.current ? Qt.alpha(root.accent, 0.22)
                                    : threadMouse.containsMouse || threadRow.index === threadList.at ? Qt.alpha(root.accent, 0.12) : "transparent"
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    spacing: 6
                                    MaterialSymbol {
                                        visible: threadRow.modelData.pinned ?? false
                                        text: "push_pin"
                                        fill: 1
                                        iconSize: Appearance.font.pixelSize.smaller
                                        color: root.accent
                                    }
                                    Rectangle { // not answered yet
                                        visible: (threadRow.modelData.turns ?? 0) <= 1
                                        implicitWidth: 6
                                        implicitHeight: 6
                                        radius: 3
                                        color: root.accent
                                    }
                                    StyledText {
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        textFormat: Text.PlainText
                                        text: threadRow.modelData.title
                                        font.family: root.font
                                        font.pixelSize: Appearance.font.pixelSize.small
                                        color: root.fg
                                    }
                                    StyledText {
                                        text: Translation.locale.toString(new Date(threadRow.modelData.updated ?? 0),
                                            new Date(threadRow.modelData.updated ?? 0).toDateString() === new Date().toDateString() ? "hh:mm" : "d MMM")
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                        color: root.fg
                                        opacity: 0.6
                                    }
                                }
                                MouseArea {
                                    id: threadMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: threadList.open(threadRow.modelData)
                                }
                            }
                        }
                    }

                    // What it said, before any answer.
                    StyledText {
                        Layout.fillWidth: true
                        visible: !root.conversing && !threadList.visible && text.length > 0
                        wrapMode: Text.WordWrap
                        textFormat: Text.PlainText // its words may quote third-party text
                        text: root.item?.text ?? ""
                        font.family: root.font
                        font.pixelSize: Appearance.font.pixelSize.normal
                        color: root.fg
                    }

                    // The conversation. While DAI answers it scrolls until your
                    // question is at the top, then stays: the answer is read
                    // from its start, nothing moves under your eyes. Scrolled
                    // by hand, it is left there.
                    Flickable {
                        id: talk
                        Layout.fillWidth: true
                        visible: root.conversing && !threadList.visible
                        // (A little over the height: shown whole, not cut for a line.)
                        implicitHeight: lines.implicitHeight <= talk.maxHeight + 60 ? lines.implicitHeight : talk.maxHeight
                        readonly property real maxHeight: Math.max(300, Math.min(560, (window.screen?.height ?? 900) * 0.5))
                        contentHeight: lines.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        property bool follow: true
                        function settle() {
                            if (!talk.follow) return
                            let asked = 0
                            for (const line of lines.children)
                                if (line.mine === true) asked = line.y
                            talk.contentY = Math.max(0, Math.min(asked, talk.contentHeight - talk.height))
                        }
                        onContentHeightChanged: Qt.callLater(talk.settle)
                        onHeightChanged: Qt.callLater(talk.settle)
                        onMovementStarted: talk.follow = false
                        ScrollBar.vertical: ScrollBar {
                            policy: talk.contentHeight > talk.height + 1 && hover.hovered ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
                        }
                        Connections {
                            target: root.chat
                            // A question asked: followed again.
                            function onAnsweringChanged() { if (root.chat.answering) talk.follow = true }
                        }
                        // Typing after selecting some of it goes to the field.
                        Keys.onPressed: event => {
                            if (event.text.length > 0 && event.text >= " " && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
                                input.forceActiveFocus()
                                input.insert(input.cursorPosition, event.text)
                                event.accepted = true
                            }
                        }
                        ColumnLayout {
                            id: lines
                            width: talk.width
                            spacing: 8
                            Repeater {
                                model: ScriptModel { values: root.lines }
                                delegate: BubbleMessage {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    message: modelData
                                    fg: root.fg
                                    accent: root.accent
                                    fontFamily: root.font
                                    square: root.square
                                }
                            }
                            // Thinking: three dots.
                            Row {
                                visible: root.chat?.working ?? false
                                spacing: 4
                                Repeater {
                                    model: 3
                                    delegate: Rectangle {
                                        id: dot
                                        required property int index
                                        width: 6
                                        height: 6
                                        radius: root.square ? 0 : 3
                                        color: root.fg
                                        SequentialAnimation on opacity {
                                            running: root.responding && !window.compact
                                            loops: Animation.Infinite
                                            PauseAnimation { duration: dot.index * 160 }
                                            NumberAnimation { from: 0.25; to: 1; duration: 320 }
                                            NumberAnimation { from: 1; to: 0.25; duration: 320 }
                                            PauseAnimation { duration: (2 - dot.index) * 160 }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    // More below: a page further.
                    MaterialSymbol {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: -6
                        Layout.bottomMargin: -6
                        visible: talk.visible && talk.contentHeight - talk.height - talk.contentY > 4
                        text: "keyboard_arrow_down"
                        iconSize: Appearance.font.pixelSize.huge
                        color: root.accent
                        MouseArea {
                            anchors.fill: parent
                            anchors.leftMargin: -40
                            anchors.rightMargin: -40
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                talk.follow = false
                                talk.contentY = Math.min(talk.contentHeight - talk.height, talk.contentY + talk.height * 0.85)
                            }
                        }
                    }

                    // What a question asked here takes along (RecentContext):
                    // said, its text on hover, and × leaves it out.
                    RowLayout {
                        id: context
                        Layout.fillWidth: true
                        visible: Initiative.isAsk(root.item) && !root.conversing && RecentContext.enabled
                            && RecentContext.text.length > 0
                        spacing: 6
                        opacity: Initiative.skipContext ? 0.5 : 0.8
                        MaterialSymbol {
                            text: Initiative.skipContext ? "visibility_off" : "history"
                            iconSize: Appearance.font.pixelSize.normal
                            color: root.accent
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: Initiative.skipContext ? Translation.tr("Not sending what you were just doing")
                                : Translation.tr("Knows what you were just doing")
                            font.family: root.font
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            font.strikeout: Initiative.skipContext
                            color: root.fg
                            HoverHandler { id: contextHover }
                            StyledToolTip {
                                text: RecentContext.text
                                extraVisibleCondition: contextHover.hovered
                            }
                        }
                        MaterialSymbol {
                            text: Initiative.skipContext ? "undo" : "close"
                            iconSize: Appearance.font.pixelSize.normal
                            color: root.fg
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -4
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Initiative.skipContext = !Initiative.skipContext
                            }
                        }
                    }

                    // What DAI did this turn without asking (the trust
                    // ladder's "tell" steps, Trust.qml).
                    StyledText {
                        Layout.fillWidth: true
                        visible: (root.chat?.toldSteps ?? []).length > 0
                        wrapMode: Text.Wrap
                        textFormat: Text.PlainText
                        text: Translation.tr("Did: %1").arg((root.chat?.toldSteps ?? []).map(t => t.summary).join(" · "))
                        font.family: root.font
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: root.fg
                        opacity: 0.75
                    }

                    StyledText {
                        Layout.fillWidth: true
                        visible: root.question.length > 0
                        wrapMode: Text.Wrap
                        textFormat: Text.PlainText
                        text: root.question
                        font.family: root.font
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: root.fg
                    }

                    // Quick answers. Wraps when the labels don't fit on one line.
                    // Tab from the field goes through them, Enter takes one.
                    Flow {
                        Layout.fillWidth: true
                        visible: root.chips.length > 0
                        spacing: 6
                        Repeater {
                            id: chipRepeater
                            model: root.chips
                            delegate: Rectangle {
                                id: button
                                required property var modelData
                                required property int index
                                implicitWidth: Math.min(label.implicitWidth + 22, body.width)
                                Keys.onPressed: event => {
                                    const step = event.key === Qt.Key_Tab || event.key === Qt.Key_Right ? 1
                                        : event.key === Qt.Key_Backtab || event.key === Qt.Key_Left ? -1 : 0
                                    if (step !== 0) (chipRepeater.itemAt(button.index + step) ?? input).forceActiveFocus()
                                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                                        input.forceActiveFocus()
                                        button.modelData.run()
                                    } else if (event.key === Qt.Key_Escape) input.forceActiveFocus()
                                    else return
                                    event.accepted = true
                                }
                                implicitHeight: 28
                                radius: root.square ? 0 : 14
                                color: button.modelData.main ? (mouse.containsMouse ? Qt.lighter(root.accent, 1.1) : root.accent)
                                    : (mouse.containsMouse || button.activeFocus ? Qt.alpha(root.accent, 0.18) : "transparent")
                                border.color: button.activeFocus ? root.fg : root.accent
                                border.width: button.activeFocus ? 2 : button.modelData.main ? 0 : 1
                                StyledText {
                                    id: label
                                    anchors.centerIn: parent
                                    width: Math.min(implicitWidth, button.width - 22)
                                    elide: Text.ElideRight
                                    textFormat: Text.PlainText
                                    text: button.modelData.label
                                    font.family: root.font
                                    font.pixelSize: Appearance.font.pixelSize.small
                                    font.weight: button.modelData.main ? Font.Bold : Font.Normal
                                    color: button.modelData.main ? root.bg : root.fg
                                }
                                MouseArea {
                                    id: mouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: button.modelData.run()
                                }
                            }
                        }
                    }

                    // The image or file to go with the answer, on the bubble's
                    // chat: still there when the talk is expanded to the window.
                    AttachedFileIndicator {
                        Layout.fillWidth: true
                        highlight: false
                        maxHeight: 72
                        color: Qt.alpha(root.fg, 0.06)
                        filePath: root.chat?.pendingFilePath ?? ""
                        onRemove: root.chat?.attachFile("")
                    }

                    ChatAttacher {
                        id: attacher
                        visible: false // no space in the layout
                        onAttached: path => {
                            Initiative.prepare()
                            root.chat?.attachFile(path)
                            input.forceActiveFocus()
                        }
                        onSnipDone: {
                            window.grab = true
                            focusLater.restart()
                        }
                    }

                    // The commands left running in the background.
                    ChatJobs {
                        Layout.fillWidth: true
                        chat: root.chat
                        fg: root.fg
                        accent: root.accent
                        fontFamily: root.font
                        color: Qt.alpha(root.fg, 0.06)
                    }

                    // Written while it answers: sent once it is done.
                    ChatQueue {
                        Layout.fillWidth: true
                        chat: root.chat
                        fg: root.fg
                        accent: root.accent
                        fontFamily: root.font
                        onEdit: (text, file) => {
                            input.text = text
                            if (file.length > 0) root.chat?.attachFile(file)
                            input.forceActiveFocus()
                            input.cursorPosition = input.text.length
                        }
                    }

                    // The answer, typed: Enter sends (Shift+Enter: a new line;
                    // while it answers: once it is done, Ctrl+Enter: now),
                    // Escape puts it away. Not for a routine to say yes to.
                    // Ctrl+V of an image, a file dropped, the clip button or a
                    // part of the screen goes along (ChatAttacher, as in the
                    // chat window).
                    Rectangle {
                        Layout.fillWidth: true
                        visible: !(root.item?.accept) && Initiative.online
                        implicitHeight: Math.max(34, Math.min(input.implicitHeight, 96))
                        radius: root.square ? 0 : 17
                        color: Qt.alpha(root.fg, input.activeFocus || drop.containsDrag ? 0.10 : 0.06)
                        border.color: input.activeFocus || drop.containsDrag ? root.accent : "transparent"
                        border.width: 1
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 4
                            anchors.rightMargin: 4
                            spacing: 2
                            HeaderButton {
                                Layout.leftMargin: 6
                                text: "attach_file"
                                iconSize: Appearance.font.pixelSize.larger
                                tip: Translation.tr("Attach a file or a picture")
                                onClicked: attacher.pick()
                            }
                            HeaderButton {
                                Layout.leftMargin: 6
                                text: "screenshot_region"
                                iconSize: Appearance.font.pixelSize.larger
                                tip: Translation.tr("Show DAI a part of the screen")
                                onClicked: {
                                    window.grab = false
                                    attacher.snip()
                                }
                            }
                            ScrollView {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                StyledTextArea {
                                    id: input
                                    wrapMode: TextArea.Wrap
                                    padding: 8
                                    background: null
                                    color: root.fg
                                    placeholderTextColor: Qt.alpha(root.fg, 0.5)
                                    font.family: root.font
                                    placeholderText: !card.activeFocus && !hover.hovered ? Translation.tr("Mod+C to write")
                                        : root.conversing || Initiative.isAsk(root.item) ? Translation.tr("Message DAI…")
                                        : Translation.tr("Answer DAI…")
                                    onActiveFocusChanged: {
                                        Initiative.typing = activeFocus || window.writing
                                        if (activeFocus) {
                                            Initiative.markRead()
                                            Initiative.prepare()
                                        }
                                    }
                                    onTextChanged: Initiative.typing = activeFocus || window.writing
                                    onPreeditTextChanged: Initiative.typing = activeFocus || window.writing
                                    Keys.onPressed: event => {
                                        if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)) {
                                            event.accepted = true
                                            root.send((event.modifiers & Qt.ControlModifier) !== 0)
                                        } else if (event.key === Qt.Key_Tab && chipRepeater.count > 0) {
                                            event.accepted = true
                                            chipRepeater.itemAt(0).forceActiveFocus()
                                        } else if (event.key === Qt.Key_Up && input.text.length === 0) {
                                            // What you wrote last, to change and send again.
                                            const last = root.lines.filter(m => m.role === "user").pop()
                                            if (!last) return
                                            event.accepted = true
                                            input.text = last.rawContent
                                            input.cursorPosition = input.text.length
                                        } else if (event.key === Qt.Key_V && event.modifiers === Qt.ControlModifier && attacher.paste(input)) {
                                            event.accepted = true
                                        } else if (event.key === Qt.Key_Escape) {
                                            event.accepted = true
                                            window.grab = false
                                            input.focus = false
                                            Initiative.markRead()
                                            Initiative.hush("wait")
                                        }
                                    }
                                }
                            }
                            MaterialSymbol {
                                readonly property bool stop: root.responding && input.text.trim().length === 0
                                Layout.alignment: Qt.AlignVCenter
                                Layout.rightMargin: 6
                                text: stop ? "stop_circle" : "send"
                                fill: 1
                                iconSize: Appearance.font.pixelSize.larger
                                color: root.accent
                                opacity: stop || input.text.trim().length > 0 ? 1 : 0.4
                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -4
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: parent.stop ? root.chat?.stopResponse() : root.send()
                                }
                            }
                        }
                    }
                }

                // Left alone: fades away to the bar's bubble, a conversation
                // with it (the timer waits while `held`, and while hidden).
                Timer {
                    id: unanswered
                    // What it just did for a command: a glance, then gone. An
                    // answer: the time to read it.
                    interval: root.conversing ? Math.min(240000, 45000 + root.answer.length * 50) : root.item?.kind === "quick" ? 5000 : root.item?.kind === "react" ? 15000 : 25000
                    running: root.item !== null && window.visible && !card.held
                    onTriggered: leave.start()
                }
            }

            // Its other words (Initiative.stacked), small, under the bubble:
            // like notifications. A click opens one in the bubble (the
            // conversation there is put away to the bar); they fade away to
            // the bar, but for an offer waiting for a yes.
            Column {
                id: stackColumn
                x: 12
                y: root.item ? card.y + card.implicitHeight + 10 : 14
                width: window.cardWidth
                spacing: 8
                Repeater {
                    model: ScriptModel { values: Initiative.stacked; objectProp: "id" }
                    delegate: Item {
                        id: small
                        required property var modelData
                        readonly property bool waits: Initiative.waits(small.modelData)
                        readonly property bool stays: Initiative.stays(small.modelData)
                        readonly property var chips: {
                            const it = small.modelData
                            if (it.accept) return [{ label: Translation.tr("Yes, do it"), run: () => Initiative.accept(it) }]
                            const acts = (it.actions ?? []).slice(0, 2).map(a => ({ label: a.label, run: () => Initiative.act(a, it) }))
                            if (acts.length > 0) return acts
                            return small.waits && Initiative.online ? [{ label: Translation.tr("Reply"), run: () => { Initiative.open(it); Initiative.focusWanted() } }] : []
                        }
                        width: stackColumn.width
                        implicitHeight: smallBody.implicitHeight + 20
                        opacity: 0
                        transform: Translate { id: smallSlide; x: -40 }
                        Component.onCompleted: smallEnter.start()
                        ParallelAnimation {
                            id: smallEnter
                            NumberAnimation { target: small; property: "opacity"; to: 1; duration: 220 }
                            NumberAnimation { target: smallSlide; property: "x"; to: 0; duration: root.style === "persona" ? 140 : 320
                                              easing.type: root.style === "persona" ? Easing.OutQuart : Easing.OutCubic }
                        }
                        // As long as a notification (hovering holds it),
                        // then fades away to the bar.
                        Timer {
                            interval: Config.options?.notifications?.timeout ?? 7000
                            running: !small.stays && window.visible && !smallHover.hovered && !MakeWay.active
                            onTriggered: smallLeave.start()
                        }
                        ParallelAnimation {
                            id: smallLeave
                            NumberAnimation { target: small; property: "opacity"; to: 0; duration: root.style === "persona" ? 160 : 420 }
                            NumberAnimation { target: smallSlide; property: "x"; to: -24; duration: root.style === "persona" ? 160 : 420; easing.type: Easing.InCubic }
                            onFinished: Initiative.unstack(small.modelData)
                        }
                        HoverHandler {
                            id: smallHover
                            onHoveredChanged: if (hovered) {
                                Initiative.markRead(small.modelData)
                                smallLeave.stop()
                                small.opacity = 1
                                smallSlide.x = 0
                            }
                        }
                        Rectangle {
                            anchors.fill: parent
                            radius: root.square ? 0 : Math.min(root.radius, 16)
                            color: root.bg
                            border.color: root.edge
                            border.width: root.style === "material" ? 0 : 2
                        }
                        Rectangle {
                            visible: root.style === "cyberpunk" || root.style === "persona"
                            width: 3
                            anchors { top: parent.top; bottom: parent.bottom; left: parent.left; margins: 5 }
                            color: root.accent
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Initiative.open(small.modelData)
                        }
                        ColumnLayout {
                            id: smallBody
                            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10; leftMargin: 14 }
                            spacing: 6
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                MaterialSymbol {
                                    text: small.waits ? "chat_bubble" : "smart_toy"
                                    fill: 1
                                    iconSize: 15
                                    color: root.accent
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    textFormat: Text.PlainText // its words may quote third-party text
                                    text: small.modelData.text ?? ""
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 3
                                    elide: Text.ElideRight
                                    font.family: root.font
                                    font.pixelSize: Appearance.font.pixelSize.small
                                    color: root.fg
                                }
                                MaterialSymbol {
                                    Layout.alignment: Qt.AlignTop
                                    text: "close"
                                    iconSize: Appearance.font.pixelSize.normal
                                    color: root.fg
                                    opacity: smallClose.containsMouse ? 1 : 0.6
                                    MouseArea {
                                        id: smallClose
                                        anchors.fill: parent
                                        anchors.margins: -4
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Initiative.dismissStacked(small.modelData, "later")
                                    }
                                }
                            }
                            Flow {
                                Layout.fillWidth: true
                                Layout.leftMargin: 23
                                visible: small.chips.length > 0
                                spacing: 6
                                Repeater {
                                    model: small.chips
                                    delegate: Rectangle {
                                        id: smallChip
                                        required property var modelData
                                        required property int index
                                        implicitWidth: smallLabel.implicitWidth + 18
                                        implicitHeight: 24
                                        radius: root.square ? 0 : 12
                                        color: smallChip.index === 0 ? (smallChipMouse.containsMouse ? Qt.lighter(root.accent, 1.1) : root.accent)
                                            : (smallChipMouse.containsMouse ? Qt.alpha(root.accent, 0.18) : "transparent")
                                        border.color: root.accent
                                        border.width: smallChip.index === 0 ? 0 : 1
                                        StyledText {
                                            id: smallLabel
                                            anchors.centerIn: parent
                                            text: smallChip.modelData.label
                                            font.family: root.font
                                            font.pixelSize: Appearance.font.pixelSize.smaller
                                            font.weight: smallChip.index === 0 ? Font.Bold : Font.Normal
                                            color: smallChip.index === 0 ? root.bg : root.fg
                                        }
                                        MouseArea {
                                            id: smallChipMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: smallChip.modelData.run()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // `now`: what DAI is doing stops for it, else it waits its turn.
    function send(now) {
        const text = input.text.trim()
        if (text.length === 0) return
        input.text = ""
        window.release()
        // A new conversation, typed.
        if (/^\/(new|clear)$/i.test(text)) {
            Initiative.fresh()
            return
        }
        Initiative.reply(text, root.chat?.pendingFilePath ?? "")
        const waiting = root.chat?.queue ?? []
        if (now && waiting.length > 0) root.chat.sendQueuedNow(waiting[waiting.length - 1].id)
    }
}
