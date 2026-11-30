import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// The review itself: the deck list (no deck chosen, or Decks), then a card:
// Anki's own rendering of its question, Show answer (Space), then Again /
// Hard / Good / Easy (1-4; Space = Good) with the next intervals Anki gives,
// Undo (Ctrl+Z). Synced with AnkiWeb when the window opens and closes.
Item {
    id: root
    signal closeRequested()

    // "decks" | "loading" | "question" | "answer" | "done"
    property string phase: "loading"
    property string deckName: ""
    property var card: null
    property var counts: ({ "new": 0, learn: 0, review: 0 })
    property var decks: []
    property string message: ""
    property bool busy: false

    function start() {
        root.message = "";
        const go = () => (Anki.deck ? root.study(Anki.deck) : root.showDecks());
        root.phase = "loading";
        if (Anki.signedIn) Anki.syncNow(() => go());
        else go();
        keys.forceActiveFocus();
    }
    function finish() {
        sound.running = false;
        if (Anki.signedIn) Anki.syncNow();
        Anki.refresh();
    }
    function showDecks() {
        root.phase = "loading";
        Anki.call("decks", {}, (err, r) => {
            root.decks = err ? [] : r;
            root.message = err ?? "";
            root.phase = "decks";
        });
    }
    function show(err, r) {
        root.busy = false;
        if (err) { root.message = err; return; }
        root.counts = r.counts;
        root.deckName = r.deck ?? root.deckName;
        root.card = r.card;
        root.phase = r.card ? "question" : "done";
        if (r.card) root.playSounds(r.card.questionSounds);
        Anki.refresh();
    }
    function study(name) {
        root.deckName = name;
        root.phase = "loading";
        Anki.call("next", { deck: name }, root.show);
    }
    function reveal() {
        if (root.phase !== "question") return;
        root.phase = "answer";
        root.playSounds(root.card.answerSounds);
    }
    function answer(ease) {
        if (root.phase !== "answer" || root.busy) return;
        root.busy = true;
        Anki.call("answer", { deck: root.deckName, cardId: root.card.id, ease: ease }, root.show);
    }
    function undo() {
        if (root.busy) return;
        root.busy = true;
        Anki.call("undo", { deck: root.deckName }, root.show);
    }

    // A card's sounds, from the synced media folder, one after the other.
    property var soundQueue: []
    function playSounds(names) {
        root.soundQueue = (names ?? []).filter(n => n).slice();
        sound.running = false;
        root.playNext();
    }
    function playNext() {
        if (root.soundQueue.length === 0 || !Anki.mediaDir) return;
        sound.command = ["ffplay", "-nodisp", "-autoexit", "-loglevel", "quiet", `${Anki.mediaDir}/${root.soundQueue.shift()}`];
        sound.running = true;
    }
    Process {
        id: sound
        onExited: root.playNext()
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: (event) => {
            if (event.key === Qt.Key_Escape) { root.closeRequested(); event.accepted = true; return; }
            if (event.key === Qt.Key_Z && (event.modifiers & Qt.ControlModifier)) { root.undo(); event.accepted = true; return; }
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                if (root.phase === "question") root.reveal();
                else if (root.phase === "answer") root.answer(3);
                event.accepted = true;
                return;
            }
            // 1-4: the digit row or the numpad (Num Lock on: digits; off:
            // its keys say End, Down, Page Down, Left, flagged as keypad
            // keys, so the plain arrows stay free), or the AZERTY digit
            // row's & é " ' (no Shift).
            const azerty = { [Qt.Key_Ampersand]: 1, [Qt.Key_Eacute]: 2, [Qt.Key_QuoteDbl]: 3, [Qt.Key_Apostrophe]: 4 };
            const keypadOff = { [Qt.Key_End]: 1, [Qt.Key_Down]: 2, [Qt.Key_PageDown]: 3, [Qt.Key_Left]: 4 };
            const n = azerty[event.key]
                ?? ((event.modifiers & Qt.KeypadModifier) ? keypadOff[event.key] : undefined)
                ?? (event.key - Qt.Key_1 + 1);
            if (n >= 1 && n <= 4 && root.phase === "answer") { root.answer(n); event.accepted = true; }
        }
    }

    ColumnLayout {
        anchors { fill: parent; margins: 16 }
        spacing: 12

        // Header: the deck, today's counts, sync, decks.
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            MaterialSymbol {
                text: "style"
                iconSize: Appearance.font.pixelSize.huge
                color: Appearance.colors.colPrimary
            }
            StyledText {
                Layout.fillWidth: true
                text: root.phase === "decks" ? Translation.tr("Decks") : root.deckName
                font.pixelSize: Appearance.font.pixelSize.larger
                font.weight: Font.Medium
                elide: Text.ElideRight
                color: Appearance.colors.colOnLayer0
            }
            Row {
                visible: root.phase === "question" || root.phase === "answer" || root.phase === "done"
                spacing: 10
                StyledText { text: String(root.counts["new"]); color: "#4a90e2"; font.weight: Font.DemiBold }
                StyledText { text: String(root.counts.learn); color: "#e05d5d"; font.weight: Font.DemiBold }
                StyledText { text: String(root.counts.review); color: "#4caf50"; font.weight: Font.DemiBold }
            }
            HeaderButton {
                visible: Anki.signedIn
                symbol: "sync"
                spinning: Anki.syncing
                tip: Translation.tr("Sync with AnkiWeb (%1)").arg(Anki.user)
                onActivated: Anki.syncNow(err => root.message = err ? Translation.tr("Sync failed: %1").arg(err) : "")
            }
            HeaderButton {
                visible: root.phase !== "decks"
                symbol: "format_list_bulleted"
                tip: Translation.tr("Decks")
                onActivated: root.showDecks()
            }
            HeaderButton {
                visible: root.phase === "question" || root.phase === "answer" || root.phase === "done"
                symbol: "undo"
                tip: Translation.tr("Undo (Ctrl+Z)")
                onActivated: root.undo()
            }
        }

        // AnkiWeb and here both changed: which to keep.
        Rectangle {
            visible: Anki.conflict !== null
            Layout.fillWidth: true
            implicitHeight: conflictRow.implicitHeight + 20
            radius: Appearance.rounding.normal
            color: Appearance.colors.colErrorContainer
            RowLayout {
                id: conflictRow
                anchors { fill: parent; margins: 10 }
                spacing: 8
                StyledText {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    color: Appearance.colors.colOnErrorContainer
                    text: Translation.tr("Your cards here and on AnkiWeb both changed in a way that can't be merged. Keep which?")
                }
                RippleButtonWithIcon {
                    materialIcon: "cloud_download"
                    mainText: Translation.tr("AnkiWeb's")
                    onClicked: Anki.fullSync(false, () => root.start())
                }
                RippleButtonWithIcon {
                    materialIcon: "cloud_upload"
                    mainText: Translation.tr("This one")
                    onClicked: Anki.fullSync(true, () => root.start())
                }
            }
        }

        // The deck list.
        ListView {
            id: deckList
            visible: root.phase === "decks"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 2
            model: root.decks
            delegate: RippleButton {
                id: deckRow
                required property var modelData
                width: deckList.width
                implicitHeight: Math.max(40, deckRowContent.implicitHeight + 12)
                buttonRadius: Appearance.rounding.small
                colBackground: "transparent"
                releaseAction: () => root.study(deckRow.modelData.name)
                contentItem: RowLayout {
                    id: deckRowContent
                    anchors { fill: parent; leftMargin: 12 + deckRow.modelData.depth * 18; rightMargin: 12 }
                    spacing: 12
                    StyledText {
                        Layout.fillWidth: true
                        text: deckRow.modelData.name.split("::").pop()
                        elide: Text.ElideRight
                        color: Appearance.colors.colOnLayer0
                    }
                    StyledText { text: String(deckRow.modelData["new"]); color: deckRow.modelData["new"] ? "#4a90e2" : Appearance.colors.colSubtext }
                    StyledText { text: String(deckRow.modelData.learn); color: deckRow.modelData.learn ? "#e05d5d" : Appearance.colors.colSubtext }
                    StyledText { text: String(deckRow.modelData.review); color: deckRow.modelData.review ? "#4caf50" : Appearance.colors.colSubtext }
                }
            }
        }

        // The card.
        Rectangle {
            visible: root.phase === "question" || root.phase === "answer"
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Appearance.rounding.large
            color: Appearance.colors.colLayer1
            StyledFlickable {
                id: cardView
                anchors { fill: parent; margins: 20 }
                clip: true
                contentWidth: width
                contentHeight: cardText.implicitHeight
                Text {
                    id: cardText
                    width: cardView.width
                    textFormat: Text.RichText
                    wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignHCenter
                    baseUrl: Anki.mediaDir ? `file://${Anki.mediaDir}/` : ""
                    text: !root.card ? "" : root.phase === "answer" ? root.card.answer : root.card.question
                    font.family: Appearance.font.family.main
                    // A kana or a word big, as Anki draws them; longer cards
                    // at reading size. (The note type's own style isn't
                    // used: card styles often set dark text on white.)
                    font.pixelSize: root.card?.short ? 56 : Appearance.font.pixelSize.huge
                    color: Appearance.colors.colOnLayer1
                    linkColor: Appearance.colors.colPrimary
                    onLinkActivated: (link) => {
                        // ♪: a sound of the card, again.
                        const m = /^nixbook-play:(\d+)$/.exec(link);
                        if (!m) { AppLaunch.openUrl(link); return; }
                        const names = root.phase === "answer" ? root.card.answerSounds : root.card.questionSounds;
                        root.playSounds([names[Number(m[1])]]);
                    }
                    HoverHandler { cursorShape: cardText.hoveredLink ? Qt.PointingHandCursor : Qt.ArrowCursor }
                }
            }
        }

        // Nothing left, or loading.
        ColumnLayout {
            visible: root.phase === "done" || root.phase === "loading"
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 10
            Item { Layout.fillHeight: true }
            MaterialSymbol {
                Layout.alignment: Qt.AlignHCenter
                text: root.phase === "done" ? "task_alt" : "hourglass_empty"
                iconSize: 48
                color: Appearance.colors.colPrimary
            }
            StyledText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                font.pixelSize: Appearance.font.pixelSize.large
                color: Appearance.colors.colOnLayer0
                text: root.phase === "done" ? Translation.tr("No more cards in this deck for now") : Translation.tr("Loading…")
            }
            Item { Layout.fillHeight: true }
        }

        StyledText {
            visible: root.message.length > 0
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            color: Appearance.colors.colError
            text: root.message
        }

        // Show answer, then the four answers.
        RippleButtonWithIcon {
            visible: root.phase === "question"
            Layout.fillWidth: true
            Layout.preferredHeight: 48
            buttonRadius: Appearance.rounding.normal
            colBackground: Appearance.colors.colPrimaryContainer
            materialIcon: "visibility"
            mainText: Translation.tr("Show answer")
            onClicked: root.reveal()
        }
        RowLayout {
            visible: root.phase === "answer"
            Layout.fillWidth: true
            spacing: 8
            Repeater {
                model: [
                    { ease: 1, label: Translation.tr("Again"), tone: "#e05d5d" },
                    { ease: 2, label: Translation.tr("Hard"), tone: "#e0a050" },
                    { ease: 3, label: Translation.tr("Good"), tone: "#4caf50" },
                    { ease: 4, label: Translation.tr("Easy"), tone: "#4a90e2" },
                ]
                delegate: RippleButton {
                    id: answerButton
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: Math.max(56, answerColumn.implicitHeight + 14)
                    buttonRadius: Appearance.rounding.normal
                    colBackground: Appearance.colors.colLayer2
                    enabled: !root.busy
                    releaseAction: () => root.answer(answerButton.modelData.ease)
                    contentItem: ColumnLayout {
                        id: answerColumn
                        anchors.centerIn: parent
                        spacing: 2
                        StyledText {
                            Layout.alignment: Qt.AlignHCenter
                            text: root.card?.intervals?.[answerButton.modelData.ease - 1] ?? ""
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                        }
                        StyledText {
                            Layout.alignment: Qt.AlignHCenter
                            text: `${answerButton.modelData.ease}  ${answerButton.modelData.label}`
                            font.weight: Font.DemiBold
                            color: answerButton.modelData.tone
                        }
                    }
                }
            }
        }
    }

    component HeaderButton: RippleButton {
        id: hb
        property string symbol: ""
        property string tip: ""
        property bool spinning: false
        signal activated()
        implicitWidth: 34
        implicitHeight: 34
        buttonRadius: Appearance.rounding.full
        colBackground: "transparent"
        releaseAction: () => hb.activated()
        contentItem: MaterialSymbol {
            anchors.centerIn: parent
            text: hb.symbol
            iconSize: Appearance.font.pixelSize.larger
            color: Appearance.colors.colOnLayer0
            RotationAnimation on rotation {
                running: hb.spinning
                from: 0; to: 360; duration: 1000; loops: Animation.Infinite
            }
        }
        StyledToolTip { text: hb.tip }
    }
}
