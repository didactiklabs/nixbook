import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Reviewing Anki cards in the shell (services/Anki.qml, no Anki app): an
// application window like Settings (GlobalStates.ankiReviewOpen; the Anki
// widget's Study, IPC `anki review`). Built on the first open and kept.
Scope {
    id: root
    property bool everOpened: false

    Connections {
        target: GlobalStates
        function onAnkiReviewOpenChanged() {
            if (GlobalStates.ankiReviewOpen) root.everOpened = true;
        }
    }

    // `nixbook-shell ipc call anki review|close|sync|status|importDeck PATH|addDeck ID|offers`.
    IpcHandler {
        target: "anki"
        function review(): void { GlobalStates.ankiReviewOpen = true }
        function close(): void { GlobalStates.ankiReviewOpen = false }
        function sync(): void { Anki.syncNow() }
        // An offered deck (Anki.offers: kaishi, kanaAudio) in a click.
        function addDeck(id: string): string {
            if (!Anki.enabled) return "error: Anki is off (Settings > Apps & accounts > Anki)";
            if (!Anki.offers.some(o => o.id === id)) return "error: " + Anki.offers.map(o => o.id).join(", ");
            if (Anki.working) return "error: busy with " + Anki.working.id;
            Anki.getOffer(id);
            return Anki.working?.phase === "browser" ? "opened its AnkiWeb page: press Download there" : "downloading";
        }
        function offers(): string {
            return JSON.stringify({ working: Anki.working, added: Anki.offers.filter(o => Anki.offerAdded(o.id)).map(o => o.id),
                messages: Anki.offerMessages });
        }
        // A shared deck (.apkg) into the collection.
        function importDeck(path: string): string {
            if (!Anki.enabled) return "error: Anki is off (Settings > Apps & accounts > Anki)";
            Anki.importPackage(path);
            return "importing";
        }
        function status(): string {
            return JSON.stringify({ enabled: Anki.enabled, ready: Anki.ready, deck: Anki.deck, counts: Anki.counts,
                user: Anki.user, syncing: Anki.syncing, conflict: Anki.conflict !== null, cards: Anki.cardCount });
        }
    }

    Loader {
        active: root.everOpened
        sourceComponent: FloatingWindow {
            id: reviewWindow
            title: "Anki"
            visible: GlobalStates.ankiReviewOpen
            implicitWidth: 760
            implicitHeight: 640
            minimumSize: Qt.size(420, 380)
            color: Appearance.colors.colLayer0

            Connections {
                target: GlobalStates
                function onAnkiReviewOpenChanged() {
                    reviewWindow.visible = GlobalStates.ankiReviewOpen;
                    if (GlobalStates.ankiReviewOpen) review.start();
                }
            }
            onClosed: GlobalStates.ankiReviewOpen = false
            onVisibleChanged: {
                if (!visible && GlobalStates.ankiReviewOpen) GlobalStates.ankiReviewOpen = false;
                if (!visible) review.finish();
            }
            Component.onCompleted: review.start()

            AnkiReviewContent {
                id: review
                anchors.fill: parent
                onCloseRequested: GlobalStates.ankiReviewOpen = false
            }
        }
    }
}
