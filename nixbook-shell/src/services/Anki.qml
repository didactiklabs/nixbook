pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common
import qs.modules.common.functions

/**
 * Anki in the shell, without the Anki app (anki.*): the shell's own client
 * `nixbook-anki` (scripts/anki-client.py: Anki's library, its scheduler, a
 * collection in $XDG_DATA_HOME/nixbook-shell/anki) synced with the user's
 * AnkiWeb account (or a self-hosted server, anki.server). Here: the Anki
 * widget's counts for anki.deck, the review window (AnkiReview.qml), a
 * recent card on the lock screen, the AnkiWeb account, and what learning
 * Japanese adds in its own deck (language.japanese.ankiDeck): the kana
 * deck, DAI's practice cards and its recap's words. No AI here: the
 * schedule is Anki's.
 */
Singleton {
    id: root

    readonly property bool enabled: Config.options?.anki?.enable ?? false
    // The deck the widget counts and studies (its subdecks included);
    // "" = every deck.
    readonly property string deck: (Config.options?.anki?.deck ?? "").trim()
    readonly property string server: (Config.options?.anki?.server ?? "").trim()
    readonly property string japaneseDeck: (Config.options?.language?.japanese?.ankiDeck ?? "").trim() || "Japanese"
    readonly property bool learningJapanese: Translation.japaneseOn

    // The client answered (the collection could be read).
    property bool ready: false
    property string error: ""
    // { new, learn, review, found } of the deck.
    property var counts: ({ "new": 0, learn: 0, review: 0, found: false })
    property int cardCount: 0
    property bool kanaDeckExists: false
    // The AnkiWeb account ("" while signed out).
    property string user: ""
    readonly property bool signedIn: root.user.length > 0
    property bool syncing: false
    property bool mediaSyncing: false
    property string lastSync: ""
    // A full sync both sides changed for: the user picks (fullSync).
    property var conflict: null
    property string mediaDir: ""
    // [{ id, front, back, interval }], weakest first, kept across restarts:
    // the deck's recent cards (the lock screen's) and the Japanese deck's
    // (DAI's practice).
    property var recentCards: []
    property real recentAt: 0
    property var practiceCards: []
    readonly property var lockCard: root.enabled && (Config.options?.anki?.lockScreen ?? true)
        ? AnkiCards.lockCard(root.recentCards, root.hourTick) : null
    property real hourTick: Date.now()

    // The widgets and settings on screen: refreshed while one is.
    property var viewers: []
    function watch(item, on) {
        const rest = root.viewers.filter(v => v !== item);
        root.viewers = on ? [...rest, item] : rest;
        if (on) root.refresh();
    }
    onEnabledChanged: if (root.enabled) root.refresh()
    onDeckChanged: root.refresh()

    Timer {
        interval: 60000
        running: root.enabled && root.viewers.length > 0
        repeat: true
        onTriggered: root.refresh()
    }
    // Synced every 30 minutes while signed in (the phone's reviews show up).
    Timer {
        interval: 30 * 60000
        running: root.enabled && root.signedIn
        repeat: true
        onTriggered: root.syncNow()
    }
    Timer {
        interval: 3600000
        running: true
        repeat: true
        onTriggered: root.hourTick = Date.now()
    }

    // ------------------------------------------------------------ the client

    // One request → done(error or "", result). The client is started on the
    // first and leaves by itself after ten idle minutes.
    property int nextId: 1
    property var waiting: ({})
    property var queue: []
    function call(cmd, params, done, secretLine) {
        if (!root.enabled) { if (done) done("off", null); return; }
        const id = root.nextId++;
        const req = Object.assign({ id: id, cmd: cmd }, params ?? {});
        root.waiting[id] = done ?? null;
        root.queue.push(JSON.stringify(req) + "\n" + (secretLine !== undefined ? secretLine + "\n" : ""));
        if (!client.running) client.running = true;
        else if (client.started) root.flush();
    }
    function flush() {
        while (root.queue.length > 0) client.write(root.queue.shift());
    }
    Process {
        id: client
        property bool started: false
        command: ["nixbook-anki", "serve"]
        stdinEnabled: true
        onStarted: { started = true; root.flush(); }
        onRunningChanged: if (!running) {
            started = false;
            // Requests the client left unanswered (it ended).
            const left = root.waiting;
            root.waiting = ({});
            for (const id in left) if (left[id]) left[id]("the Anki client stopped", null);
            if (root.queue.length > 0) client.running = true;
        }
        stdout: SplitParser {
            onRead: (line) => {
                let r;
                try { r = JSON.parse(line); } catch (e) { return; }
                const done = root.waiting[r.id];
                delete root.waiting[r.id];
                if (done) done(r.ok ? "" : String(r.error ?? "error"), r.ok ? r.result : null);
            }
        }
        stderr: SplitParser {
            onRead: (line) => console.log("[Anki]", line)
        }
    }

    // ------------------------------------------------------------ state

    property bool refreshing: false
    function refresh(done) {
        if (!root.enabled || root.refreshing) { if (done) done(); return; }
        root.refreshing = true;
        root.call("status", { deck: root.deck, japaneseDeck: root.japaneseDeck }, (err, r) => {
            root.refreshing = false;
            if (err) {
                root.ready = false;
                root.error = err;
            } else {
                root.ready = true;
                root.error = "";
                root.counts = r.counts;
                root.cardCount = r.cards;
                root.kanaDeckExists = r.kanaDeck;
                root.user = r.user ?? "";
                root.mediaSyncing = !!r.media?.active;
                root.mediaDir = r.mediaDir ?? "";
                if ((Config.options?.anki?.lockScreen ?? true) && Date.now() - root.recentAt > 30 * 60000)
                    root.loadRecent();
            }
            if (done) done();
        });
    }

    function loadCards(deck, done) {
        root.call("recent", { deck: deck }, (err, infos) => done(err ? null : AnkiCards.practiceCards(infos, 30)));
    }
    // The lock screen's cards (anki.deck), kept for a restart.
    function loadRecent(done) {
        root.loadCards(root.deck, cards => {
            if (cards) {
                root.recentCards = cards;
                root.recentAt = Date.now();
                root.saveCache();
            }
            if (done) done();
        });
    }
    // DAI's practice cards (the Japanese deck).
    function loadPractice(done) {
        root.loadCards(root.japaneseDeck, cards => {
            if (cards) {
                root.practiceCards = cards;
                root.saveCache();
            }
            if (done) done();
        });
    }

    // Notes into the collection (duplicates in their deck left out), synced
    // after → done(err, added, skipped).
    function addNotes(notes, done) {
        root.call("addNotes", { models: AnkiCards.models(), notes: notes }, (err, r) => {
            if (!err) { root.refresh(); if (root.signedIn) root.syncNow(); }
            if (done) done(err, r?.added ?? 0, r?.skipped ?? 0);
        });
    }
    // The kana deck (hiragana then katakana, in teaching order) under the
    // Japanese deck → done(message).
    function addKanaDeck(done) {
        root.addNotes(AnkiCards.kanaNotes(root.japaneseDeck), (err, added) => {
            if (done) done(err ? err : added > 0 ? Translation.tr("%1 kana cards added").arg(added) : Translation.tr("The kana deck is already there"));
        });
    }
    // Words from DAI's recap → the practice deck.
    function addWords(words) {
        root.addNotes(words.map(w => AnkiCards.wordNote(w, root.japaneseDeck)));
        return { queued: words.length };
    }

    // A deck someone shared (an .apkg: ankiweb.net/shared, GitHub…) into
    // the collection, with its sounds and pictures, synced after →
    // done(message, error).
    property bool importing: false
    function importPackage(path, done) {
        if (root.importing) { if (done) done("", Translation.tr("An import is already running")); return; }
        root.importing = true;
        root.call("importPackage", { path: path }, (err, r) => {
            root.importing = false;
            if (!err) { root.refresh(); if (root.signedIn) root.syncNow(); }
            if (done) done(err ? "" : root.importText(r), err);
        });
    }
    function importText(r) {
        if (!r) return "";
        if (r.added === 0) return Translation.tr("Nothing new: those cards are already here");
        const deck = (r.decks ?? [])[0] ?? "";
        return deck ? Translation.tr("%1 cards added, in %2").arg(r.cards).arg(deck)
            : Translation.tr("%1 cards added").arg(r.cards);
    }
    // Choose the file, then import it (Settings > Apps & accounts > Anki).
    property var pickDone: null
    function pickAndImport(done) {
        if (picker.running || root.importing) return;
        root.pickDone = done ?? null;
        picker.running = true;
    }
    Process {
        id: picker
        command: ["kdialog", "--title", Translation.tr("Import an Anki deck"), "--getopenfilename",
            `${Quickshell.env("HOME")}/Downloads`, "*.apkg | Anki deck (*.apkg)"]
        stdout: StdioCollector {
            onStreamFinished: {
                const path = text.trim();
                const done = root.pickDone;
                root.pickDone = null;
                if (path) root.importPackage(path, done);
            }
        }
    }

    // ------------------------------------------------------------ AnkiWeb

    // The password goes to the client on its own line (never in a request,
    // never kept); the client keeps AnkiWeb's sync key in the keyring.
    // Signed in, it syncs (a first sync downloads your collection).
    function signIn(email, password, done) {
        root.call("login", { user: email, endpoint: root.server }, (err, r) => {
            if (!err) {
                root.user = r.user;
                root.syncNow(done);
            } else if (done) done(err);
        }, password.replace(/\n/g, ""));
    }
    function signOut(done) {
        root.call("logout", {}, (err) => {
            root.user = "";
            if (done) done(err);
        });
    }
    function syncNow(done) {
        if (!root.signedIn || root.syncing) { if (done) done(root.signedIn ? "" : "not signed in"); return; }
        root.syncing = true;
        root.call("sync", {}, (err, r) => {
            root.syncing = false;
            if (!err && r?.conflict) root.conflict = r;
            else if (!err) { root.conflict = null; root.lastSync = DateTime.time; }
            root.refresh();
            if (done) done(err, r);
        });
    }
    // Both sides changed: keep AnkiWeb's (download) or this one's (upload).
    function fullSync(upload, done) {
        const usn = root.conflict?.serverMediaUsn ?? null;
        root.syncing = true;
        root.call("fullSync", { upload: upload, serverMediaUsn: usn }, (err) => {
            root.syncing = false;
            if (!err) { root.conflict = null; root.lastSync = DateTime.time; }
            root.refresh();
            if (done) done(err);
        });
    }

    // Reviewing: the review window (AnkiReview.qml).
    function study() {
        GlobalStates.ankiReviewOpen = true;
    }

    // ------------------------------------------------------------ cache

    readonly property string cachePath: `${Quickshell.env("XDG_STATE_HOME") || `${Quickshell.env("HOME")}/.local/state`}/nixbook-shell/anki.json`
    FileView {
        id: cacheFile
        path: root.cachePath
        printErrors: false
        onLoaded: {
            try {
                const c = JSON.parse(cacheFile.text());
                root.recentCards = Array.isArray(c.recent) ? c.recent : [];
                root.recentAt = Number(c.recentAt) || 0;
                root.practiceCards = Array.isArray(c.practice) ? c.practice : [];
            } catch (e) {}
        }
    }
    function saveCache() {
        Quickshell.execDetached(["bash", "-c", 'mkdir -p "${1%/*}" && printf "%s" "$2" >"$1.tmp" && mv -f "$1.tmp" "$1"',
            "anki-cache", root.cachePath, JSON.stringify({ recent: root.recentCards, recentAt: root.recentAt, practice: root.practiceCards })]);
    }
}
