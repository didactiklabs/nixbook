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
    property var topDecks: []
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
                root.topDecks = r.topDecks ?? [];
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
    property var lastImportDecks: []
    function importPackage(path, done) {
        if (root.importing) { if (done) done("", Translation.tr("An import is already running")); return; }
        root.importing = true;
        root.call("importPackage", { path: path }, (err, r) => {
            root.importing = false;
            root.lastImportDecks = r?.decks ?? [];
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
    // ------------------------------------------------------------ offered decks

    // Decks for learning Japanese, added in a click (Settings > General >
    // Language, while learning Japanese). A GitHub release is downloaded
    // directly (nixbook-anki-fetch); a deck only on AnkiWeb opens its page in
    // the browser, whose Download is the user's (AnkiWeb's terms allow only
    // a browser and Anki's own apps), and the file is imported when it lands
    // in ~/Downloads.
    readonly property var offers: [
        { id: "kanaAudio", name: "Japanese Kana (2x Audio)", page: "https://ankiweb.net/shared/info/1133476087",
          what: Translation.tr("Hiragana and katakana, each with a male and a female voice, mnemonics and stroke order (from AnkiWeb: press Download there)") },
        { id: "kaishi", name: "Kaishi 1.5k", repo: "donkuri/kaishi",
          what: Translation.tr("The first 1,500 words, each with its audio and an example sentence with audio (about 110 MB)") },
    ]
    // id → { decks: [names], tag }: what each offer added.
    property var fetched: ({})
    function offerAdded(id) {
        const decks = root.fetched[id]?.decks ?? [];
        return decks.some(d => root.topDecks.indexOf(d.split("::")[0]) >= 0);
    }
    // The offer at work: { id, phase: "download"|"browser"|"import", done, total }.
    property var working: null
    property var offerMessages: ({})
    function say(id, text) {
        const m = Object.assign({}, root.offerMessages);
        m[id] = text;
        root.offerMessages = m;
    }
    function getOffer(id) {
        const o = root.offers.find(x => x.id === id);
        if (!o || root.working) return;
        root.say(id, "");
        if (o.repo) {
            root.working = { id: id, phase: "download", done: 0, total: 0 };
            fetchProc.offer = id;
            fetchProc.command = ["nixbook-anki-fetch", o.repo, `${root.downloadDir}/${id}.apkg`];
            fetchProc.running = true;
        } else {
            root.working = { id: id, phase: "browser", done: 0, total: 0 };
            downloadWatch.since = Math.floor(Date.now() / 1000) - 5;
            downloadWatch.until = Date.now() + 20 * 60000;
            downloadWatch.sizes = ({});
            AppLaunch.openUrl(o.page);
        }
    }
    function cancelOffer() {
        if (!root.working) return;
        if (fetchProc.running) fetchProc.running = false;
        root.say(root.working.id, Translation.tr("Cancelled"));
        root.working = null;
    }
    readonly property string downloadDir: `${Quickshell.env("XDG_CACHE_HOME") || `${Quickshell.env("HOME")}/.cache`}/nixbook-shell/anki-decks`
    function importOffer(id, path, tag, removeAfter) {
        root.working = { id: id, phase: "import", done: 0, total: 0 };
        root.importPackage(path, (msg, err) => {
            root.working = null;
            if (removeAfter) Quickshell.execDetached(["rm", "-f", path]);
            if (err) { root.say(id, err); return; }
            const f = Object.assign({}, root.fetched);
            f[id] = { decks: root.lastImportDecks, tag: tag ?? "" };
            root.fetched = f;
            root.saveCache();
            root.say(id, msg);
        });
    }
    Process {
        id: fetchProc
        property string offer: ""
        property string tag: ""
        property string failure: ""
        property string file: ""
        onRunningChanged: if (running) { fetchProc.failure = ""; fetchProc.file = ""; }
        stdout: SplitParser {
            onRead: (line) => {
                const w = root.working;
                if (line.startsWith("INFO ")) {
                    const p = line.split(" ");
                    fetchProc.tag = p[2] ?? "";
                    if (w) root.working = Object.assign({}, w, { total: Number(p[1]) || 0 });
                } else if (line.startsWith("SIZE ")) {
                    if (w) root.working = Object.assign({}, w, { done: Number(line.slice(5)) || 0 });
                } else if (line.startsWith("DONE ")) {
                    fetchProc.file = line.slice(5);
                } else if (line.startsWith("ERROR ")) {
                    fetchProc.failure = line.slice(6);
                }
            }
        }
        onExited: (code) => {
            if (!root.working || root.working.id !== fetchProc.offer) return; // cancelled
            if (code === 0 && fetchProc.file) root.importOffer(fetchProc.offer, fetchProc.file, fetchProc.tag, true);
            else {
                root.say(fetchProc.offer, fetchProc.failure || Translation.tr("The download failed"));
                root.working = null;
            }
        }
    }
    // The AnkiWeb route: a new .apkg in ~/Downloads (finished: the browser
    // writes a .part first) whose size held for one look, within 20 minutes.
    Timer {
        id: downloadWatch
        property int since: 0
        property real until: 0
        property var sizes: ({})
        interval: 2000
        repeat: true
        running: root.working?.phase === "browser"
        onTriggered: {
            if (Date.now() > until) {
                root.say(root.working.id, Translation.tr("No deck arrived in Downloads"));
                root.working = null;
                return;
            }
            if (!downloadLook.running) downloadLook.running = true;
        }
    }
    Process {
        id: downloadLook
        command: ["find", `${Quickshell.env("HOME")}/Downloads`, "-maxdepth", "1", "-type", "f", "-iname", "*.apkg",
            "-newermt", `@${downloadWatch.since}`, "-printf", "%s %p\n"]
        stdout: StdioCollector {
            onStreamFinished: {
                const w = root.working;
                if (!w || w.phase !== "browser") return;
                const seen = {};
                for (const line of text.split("\n")) {
                    const i = line.indexOf(" ");
                    if (i < 1) continue;
                    const size = Number(line.slice(0, i)), path = line.slice(i + 1);
                    seen[path] = size;
                    if (size > 0 && downloadWatch.sizes[path] === size) {
                        root.importOffer(w.id, path, "", false);
                        return;
                    }
                }
                downloadWatch.sizes = seen;
            }
        }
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
                root.fetched = c.fetched && typeof c.fetched === "object" ? c.fetched : ({});
            } catch (e) {}
        }
    }
    function saveCache() {
        Quickshell.execDetached(["bash", "-c", 'mkdir -p "${1%/*}" && printf "%s" "$2" >"$1.tmp" && mv -f "$1.tmp" "$1"',
            "anki-cache", root.cachePath, JSON.stringify({ recent: root.recentCards, recentAt: root.recentAt, practice: root.practiceCards, fetched: root.fetched })]);
    }
}
