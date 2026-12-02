import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// `nixbook-shell ipc call anki review|sync|status|importDeck PATH|addDeck ID|offers`
// (services/Anki.qml; the reviewing is Anki's own).
Scope {
    IpcHandler {
        target: "anki"
        // Anki's review of the deck to study (Anki opened first when closed).
        function review(): void { Anki.study() }
        function sync(): void { Anki.syncNow() }
        function status(): string {
            return JSON.stringify({ enabled: Anki.enabled, connected: Anki.connected, deck: Anki.deck, counts: Anki.counts,
                user: Anki.account?.user ?? null, syncing: Anki.syncing, kanaDeck: Anki.kanaDeckExists, topDecks: Anki.topDecks });
        }
        // A shared deck (.apkg) into Anki.
        function importDeck(path: string): string {
            if (!Anki.enabled) return "error: Anki is off (Settings > Apps & accounts > Anki)";
            Anki.importPackage(path);
            return "importing";
        }
        // An offered deck (Anki.offers: kaishi, kanaAudio, numbers) in a click.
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
    }
}
