pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common
import qs.modules.common.functions

/**
 * Anki (anki.*): the Anki desktop widget's counts for anki.deck, opening
 * Anki to review it, a recent card on the lock screen, a shared deck's
 * import, and, only while learning Japanese, what that adds in its own deck
 * (language.japanese.ankiDeck): the kana deck, the offered decks with audio,
 * the cards DAI's practice uses and the words its recap adds. Talks
 * to the AnkiConnect add-on on 127.0.0.1:8765 (anki.enable set in Nix
 * installs Anki with it), which only answers while Anki is open: what has
 * to wait (the recap's words) waits in $XDG_STATE_HOME/nixbook-shell/
 * anki.json with the last cards read. The schedule is Anki's; no AI here.
 */
Singleton {
    id: root

    // AnkiConnect (NIXBOOK_ANKI_URL: another, for tests).
    readonly property string url: Quickshell.env("NIXBOOK_ANKI_URL") || "http://127.0.0.1:8765"
    readonly property string cachePath: `${Quickshell.env("XDG_STATE_HOME") || `${Quickshell.env("HOME")}/.local/state`}/nixbook-shell/anki.json`
    // Anki is on (anki.enable): nothing is asked of Anki while it is off.
    readonly property bool enabled: Config.options?.anki?.enable ?? false
    // The deck the widget counts and studies (its subdecks included);
    // "" = every deck.
    readonly property string deck: (Config.options?.anki?.deck ?? "").trim()
    // Japanese is learnt in this one: the kana and DAI's words go under it,
    // DAI's practice reads its cards.
    readonly property string japaneseDeck: (Config.options?.language?.japanese?.ankiDeck ?? "").trim() || "Japanese"
    readonly property bool learningJapanese: Translation.japaneseOn

    // `anki` on PATH (null: not known yet).
    property var installed: null
    // AnkiConnect answered the last request.
    property bool connected: false
    property bool starting: false
    property string error: ""
    // { new, learn, review, found } of the deck.
    property var counts: ({ "new": 0, learn: 0, review: 0, found: false })
    property bool kanaDeckExists: false
    // The counts came from the collection as Anki last saved it (Anki
    // closed: nixbook-anki-read on a snapshot), not from Anki itself.
    property bool fromFile: false
    // Reviews per day, today first: [[date, count]] (84 days: the widget's
    // heatmap), and what follows from it.
    property var history: []
    readonly property int reviewedToday: root.history.length > 0 ? root.history[0][1] : 0
    readonly property int streak: {
        let n = 0;
        for (let i = 0; i < root.history.length; i++) {
            if (root.history[i][1] > 0) n++;
            else if (i > 0) break; // today not studied yet doesn't break it
        }
        return n;
    }
    // The top-level decks (an offered deck counts as added while its deck
    // is there).
    property var topDecks: []
    // [{ id, front, back, interval }], weakest first, kept across restarts:
    // the deck's recent cards (the lock screen's; read again at most every
    // 30 minutes while Anki answers) and the Japanese deck's (DAI's
    // practice; read when a practice starts).
    property var recentCards: []
    property real recentAt: 0
    property var practiceCards: []
    // The AnkiWeb account, from the shell's Anki add-on (anki-addon/,
    // installed with anki.enable in Nix): { user: name or null, syncing }, or
    // null while not known; accountSupported false: an Anki without it (signs
    // in from its own Preferences; Sync now still works).
    property var account: null
    property bool accountSupported: false
    property bool syncing: false
    readonly property bool signedIn: !!(root.account && root.account.user !== null && root.account.user !== undefined)
    // Words DAI's recap gave while Anki was closed: [{ w, r, m }].
    property var pending: []
    // DAI's grammar cards waiting for Anki (AnkiCards.parseGrammar's items).
    property var pendingGrammar: []
    property bool cacheLoaded: false
    readonly property var lockCard: root.enabled && (Config.options?.anki?.lockScreen ?? true)
        ? AnkiCards.lockCard(root.recentCards, root.hourTick) : null
    property real hourTick: Date.now()

    // The widgets on screen: polled while one is. A widget coming back into
    // view (windows moved away, the screens on) refreshes at most once per
    // 30 s: that happens often, and the poll keeps it current anyway.
    property var viewers: []
    property real refreshedAt: 0
    function watch(item, on) {
        const rest = root.viewers.filter(v => v !== item);
        root.viewers = on ? [...rest, item] : rest;
        if (on && Date.now() - root.refreshedAt > 30000) root.refresh();
    }
    onEnabledChanged: if (root.enabled) root.refresh()

    // Not while locked: the widget isn't seen (the lock screen's card is
    // kept from the last read).
    Timer {
        interval: root.connected ? 30000 : 120000
        running: root.enabled && root.viewers.length > 0 && !GlobalStates.screenLocked
        repeat: true
        onTriggered: root.refresh()
    }

    // A value assigned only when it differs: these are var properties, which
    // tell every binding on each assignment, and the widget's heatmap (84
    // squares) is rebuilt from history each time, redrawing the wallpaper
    // layer for nothing.
    function same(a, b) {
        return JSON.stringify(a) === JSON.stringify(b);
    }
    Timer {
        interval: 3600000
        running: true
        repeat: true
        onTriggered: root.hourTick = Date.now()
    }

    Process {
        running: true
        command: ["sh", "-c", "command -v anki >/dev/null"]
        onExited: (code) => root.installed = code === 0
    }

    // ------------------------------------------------------------ requests

    // One AnkiConnect action → done(error or "", result). A request still
    // waiting after limitMs (8 s; a sync 2 min: Anki busy in a dialog) is
    // given up.
    property var inFlight: []
    function call(action, params, done, limitMs = 8000) {
        if (!root.enabled) { if (done) done("off", null); return; }
        const xhr = new XMLHttpRequest();
        const entry = { xhr: xhr, at: Date.now(), limit: limitMs, done: done, over: false };
        const finish = (err, result) => {
            if (entry.over) return;
            entry.over = true;
            root.inFlight = root.inFlight.filter(e => e !== entry);
            if (err === "unreachable") root.connected = false;
            else root.connected = true;
            if (done) done(err, result);
        };
        entry.finish = finish;
        xhr.onreadystatechange = () => {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            if (xhr.status !== 200) return finish("unreachable", null);
            try {
                const reply = JSON.parse(xhr.responseText);
                finish(reply.error ? String(reply.error) : "", reply.result);
            } catch (e) {
                finish("bad answer", null);
            }
        };
        xhr.open("POST", root.url);
        xhr.setRequestHeader("Content-Type", "application/json");
        root.inFlight = [...root.inFlight, entry];
        xhr.send(JSON.stringify({ action: action, version: 6, params: params ?? {} }));
    }
    Timer {
        interval: 1000
        running: root.inFlight.length > 0
        repeat: true
        onTriggered: {
            const now = Date.now();
            for (const e of root.inFlight.filter(e => now - e.at > e.limit)) {
                try { e.xhr.abort(); } catch (err) {}
                e.finish("unreachable", null);
            }
        }
    }
    // Several actions one after the other: steps = [[action, params], …]
    // (a function of the previous result also works) → done(err, results).
    function chain(steps, done, results = []) {
        if (steps.length === 0) return done("", results);
        let [action, params] = typeof steps[0] === "function" ? steps[0](results) : steps[0];
        if (!action) return root.chain(steps.slice(1), done, results);
        root.call(action, params, (err, result) => {
            if (err) return done(err, results);
            root.chain(steps.slice(1), done, [...results, result]);
        });
    }

    // ------------------------------------------------------------ state

    // Anki closed: the same from the collection as Anki last saved it
    // (nixbook-anki-read ACTION JSON, one at a time).
    property var readQueue: []
    function read(action, args, done) {
        root.readQueue = [...root.readQueue, { action: action, args: args ?? {}, done: done }];
        if (!reader.running) root.nextRead();
    }
    function nextRead() {
        // (A callback that reads starts the next one before onExited does.)
        if (reader.running || root.readQueue.length === 0) return;
        const job = root.readQueue[0];
        root.readQueue = root.readQueue.slice(1);
        reader.job = job;
        reader.command = ["nixbook-anki-read", job.action, JSON.stringify(job.args)];
        reader.running = true;
    }
    Process {
        id: reader
        property var job: null
        stdout: StdioCollector {
            onStreamFinished: {
                const job = reader.job;
                let r = null;
                try { r = JSON.parse(text); } catch (e) {}
                if (job?.done) job.done(r?.ok ? "" : (r?.error ?? "no answer"), r?.ok ? r.result : null);
            }
        }
        onExited: Qt.callLater(root.nextRead)
    }
    // A history answer ([[date, count]], AnkiConnect's or the reader's) as
    // the last 84 days, today first.
    // Anki's day starts at 4 a.m. (its usual setting): after midnight, what
    // is studied still counts for the day before.
    function ankiNow() {
        return new Date(Date.now() - 4 * 3600 * 1000);
    }
    function setHistory(rows) {
        const by = {};
        for (const r of rows ?? []) if (Array.isArray(r)) by[r[0]] = r[1];
        const out = [];
        const day = root.ankiNow();
        for (let i = 0; i < 84; i++) {
            const d = new Date(day.getFullYear(), day.getMonth(), day.getDate() - i);
            const key = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
            out.push([key, Number(by[key]) || 0]);
        }
        if (!root.same(root.history, out)) root.history = out;
    }
    function setCounts(counts) {
        if (!root.same(root.counts, counts)) root.counts = counts;
    }
    function setDecks(list) {
        root.kanaDeckExists = list.includes(AnkiCards.kanaDeck(root.japaneseDeck, "hiragana"));
        const top = list.filter(n => n.indexOf("::") < 0);
        if (!root.same(root.topDecks, top)) root.topDecks = top;
    }
    function recentDue() {
        return (Config.options?.anki?.lockScreen ?? true) && Date.now() - root.recentAt > 30 * 60000;
    }

    // Anki closed: the widget's last read of the saved collection is kept
    // while nothing it shows can have changed: the collection's file (and
    // its -wal) as they were then (`stat`, not Python opening the
    // collection with Anki's library) and before validUntil (the next
    // learning card due, the next day: nixbook-anki-read widget).
    property string collectionPath: ""
    property string fileStamp: ""
    property real fileValidUntil: 0
    function refreshFromFile(done) {
        const finish = () => { root.refreshing = false; if (done) done(); };
        if (!root.collectionPath || Date.now() >= root.fileValidUntil || stamper.running)
            return root.readWidget("", finish);
        root.stamp(s => {
            if (s && s === root.fileStamp) {
                root.fromFile = true;
                return finish();
            }
            root.readWidget(s, finish);
        });
    }
    // One reader run for counts, decks, history and, every 30 minutes, the
    // lock screen's cards. BEFORE: the file's stat taken just before (""
    // none: taken after, for the next time).
    function readWidget(before, finish) {
        const wantRecent = root.recentDue();
        const args = { deck: root.deck, days: 84 };
        if (wantRecent) args.recent = root.deck;
        root.read("widget", args, (err, r) => {
            if (err || !r) {
                root.fileValidUntil = 0;
                return finish();
            }
            root.fromFile = true;
            root.setCounts(r.counts);
            root.setDecks(r.decks ?? []);
            root.setHistory(r.history);
            if (wantRecent && Array.isArray(r.recent)) {
                const cards = AnkiCards.practiceCards(r.recent, 30);
                if (cards) {
                    if (!root.same(root.recentCards, cards)) root.recentCards = cards;
                    root.recentAt = Date.now();
                    root.saveCache();
                }
            }
            root.fileValidUntil = (Number(r.validUntil) || 0) * 1000;
            const path = String(r.collection ?? "");
            const changedPath = path !== root.collectionPath;
            root.collectionPath = path;
            if (before && !changedPath) root.fileStamp = before;
            else if (path && !stamper.running) root.stamp(s => root.fileStamp = s);
            else root.fileStamp = "";
            finish();
        });
    }
    // The collection file's and its -wal's mtime and size (a missing -wal
    // only leaves its line out) → then(text).
    function stamp(then) {
        stamper.after = then;
        stamper.command = ["stat", "-L", "-c", "%n %.9Y %s", root.collectionPath, root.collectionPath + "-wal"];
        stamper.running = true;
    }
    Process {
        id: stamper
        property var after: null
        stdout: StdioCollector {
            onStreamFinished: {
                const then = stamper.after;
                stamper.after = null;
                if (then) then(text.trim());
            }
        }
    }

    // Anki open: its answers. The account is asked once Anki is (again)
    // there, and after a sign-in, sign-out or sync; the reviews per day only
    // when today's count changed or the day did (it is a count over every
    // review ever made, on Anki's own thread).
    property bool liveSeen: false
    property int reviewedTodaySeen: -1
    property string historyDay: ""
    property bool refreshing: false
    function refresh(done) {
        if (root.refreshing) { if (done) done(); return; }
        root.refreshing = true;
        root.refreshedAt = Date.now();
        root.call("deckNames", {}, (err, names) => {
            if (err === "unreachable") {
                root.liveSeen = false;
                return root.refreshFromFile(done);
            }
            if (err) { root.refreshing = false; if (done) done(); return; }
            root.fromFile = false;
            if (!root.liveSeen) {
                root.liveSeen = true;
                root.reviewedTodaySeen = -1;
                // Back: what failed while it wasn't there is tried again now.
                root.wordsRetryAt = 0;
                root.grammarRetryAt = 0;
                root.refreshAccount();
            }
            root.refreshHistory();
            const list = names ?? [];
            root.setDecks(list);
            const decks = AnkiCards.statsDecks(list, root.deck);
            const after = () => {
                root.refreshing = false;
                if (root.pending.length > 0) root.flush();
                if (root.pendingGrammar.length > 0) root.flushGrammar();
                if (root.recentDue()) root.loadRecent();
                if (done) done();
            };
            if (decks.length === 0) {
                root.setCounts({ "new": 0, learn: 0, review: 0, found: false });
                return after();
            }
            root.call("getDeckStats", { decks: decks }, (err2, stats) => {
                if (!err2) root.setCounts(AnkiCards.deckCounts(stats ?? {}, root.deck));
                after();
            });
        });
    }
    function refreshHistory() {
        root.call("getNumCardsReviewedToday", {}, (e, today) => {
            if (e) return;
            const d = root.ankiNow();
            const day = `${d.getFullYear()}-${d.getMonth()}-${d.getDate()}`;
            if (Number(today) === root.reviewedTodaySeen && day === root.historyDay && root.history.length > 0) return;
            root.call("getNumCardsReviewedByDay", {}, (e2, rows) => {
                if (e2) return;
                root.reviewedTodaySeen = Number(today);
                root.historyDay = day;
                root.setHistory(rows);
            });
        });
    }

    // A deck's recent cards: the ones reviewed in the last two weeks, else
    // any studied, weakest first → done(cards or null).
    function loadCards(deck, done) {
        const q = AnkiCards.deckQuery(deck);
        const got = (err, infos) => done(!err && infos ? AnkiCards.practiceCards(infos, 30) : null);
        root.call("findCards", { query: `${q} rated:14 -is:suspended` }, (err, ids) => {
            // Closed: the same cards from the saved collection.
            if (err === "unreachable") return root.read("recent", { deck: deck }, got);
            if (err) return got(err, null);
            const pick = list => root.call("cardsInfo", { cards: list.slice(-120) }, got);
            if ((ids ?? []).length >= 5) return pick(ids);
            root.call("findCards", { query: `${q} -is:new -is:suspended` }, (err2, more) => {
                if (err2) return got(err2, null);
                pick([...(ids ?? []), ...(more ?? []).filter(i => !(ids ?? []).includes(i))]);
            });
        });
    }
    // The lock screen's cards (anki.deck), kept for when Anki is closed.
    function loadRecent(done) {
        root.loadCards(root.deck, cards => {
            if (cards) {
                if (!root.same(root.recentCards, cards)) root.recentCards = cards;
                root.recentAt = Date.now();
                root.saveCache();
            }
            if (done) done();
        });
    }
    // DAI's practice cards (the Japanese deck), kept likewise, and what you
    // can read (the kana and kanji you know).
    function loadPractice(done) {
        root.loadCards(root.japaneseDeck, cards => {
            if (cards) {
                root.practiceCards = cards;
                root.saveCache();
            }
            root.maskPractice(() => root.loadReading(() => { if (done) done(); }));
        });
    }

    // The practice cards as DAI's prompt gets them (JapaneseLearning's
    // practicePrompt): with the chat's privacy mask on
    // (ai.privacy.mask), through that same mask (`nixbook-desktop-mcp
    // privacy mask`: a name on a card, a grammar card holding your own
    // sentence), done once when a practice loads them and kept with them;
    // none while they couldn't be masked, as a message that can't be masked
    // isn't sent.
    property var practiceMasked: []
    property string practiceMaskedOf: ""
    readonly property bool maskOn: Config.options?.ai?.privacy?.mask ?? false
    readonly property var promptCards: root.maskOn
        ? (root.practiceMaskedOf === Qt.md5(JSON.stringify(root.practiceCards)) ? root.practiceMasked : [])
        : root.practiceCards
    function maskPractice(done) {
        const cards = root.practiceCards;
        const key = Qt.md5(JSON.stringify(cards));
        if (!root.maskOn || cards.length === 0 || root.practiceMaskedOf === key) return done();
        // A line each for a card's front and back (their own line breaks
        // made spaces), so the answer splits back the same way.
        const flat = s => String(s ?? "").replace(/[\r\n]+/g, " ");
        const lines = [];
        for (const c of cards) lines.push(flat(c.front), flat(c.back));
        DesktopHelper.run(["privacy", "mask"], lines.join("\n") + "\n", (code, out) => {
            const got = String(out ?? "").replace(/\n$/, "").split("\n");
            if (code === 0 && got.length === lines.length) {
                root.practiceMasked = cards.map((c, i) => Object.assign({}, c, { front: got[2 * i], back: got[2 * i + 1] }));
                root.practiceMaskedOf = key;
                root.saveCache();
            } else {
                console.warn("[Anki] the practice cards couldn't be masked: DAI gets none");
            }
            done();
        });
    }

    // What you can read, from your reviews (the add-on's
    // nixbookJapaneseStatus): { kana: {known: [..], learning: [..], cards},
    // kanji: {known, learning, cards}, readingHelp, decks }; kept for when
    // Anki is closed. null: never read (no add-on, Anki never open).
    property var reading: null
    function loadReading(done) {
        root.call("nixbookJapaneseStatus", {}, (err, r) => {
            if (!err && r && r.kana) {
                root.reading = r;
                root.saveCache();
            }
            if (done) done();
        });
    }
    // The decks made from your cards (Kana words, Kanji) up to date now;
    // STORIES {kanji: story} fill the Kanji cards' empty stories.
    function syncReadingDecks(stories) {
        root.call("nixbookJapaneseSync", { stories: stories ?? {} }, (err) => {
            if (!err) root.loadReading();
        });
    }

    // The shell's note types, made when missing; the word type of an older
    // shell (Word, Reading, Meaning) gets the fields notes now carry.
    function ensureModels(done) {
        root.call("modelNames", {}, (err, names) => {
            if (err) return done(err);
            const missing = AnkiCards.models().filter(m => !(names ?? []).includes(m.modelName));
            root.chain(missing.map(m => ["createModel", m]), err2 => {
                if (err2 || !(names ?? []).includes(AnkiCards.wordModel)) return done(err2);
                root.call("modelFieldNames", { modelName: AnkiCards.wordModel }, (err3, have) => {
                    if (err3) return done(err3);
                    const add = AnkiCards.wordFields().filter(f => !(have ?? []).includes(f));
                    root.chain(add.map((f, i) => ["modelFieldAdd", { modelName: AnkiCards.wordModel, fieldName: f, index: (have ?? []).length + i }]), err4 => done(err4));
                });
            });
        });
    }

    // New cards a day in a deck the shell makes: its own "This deck" limit,
    // since a new deck takes Anki's Default preset, which may allow none
    // (DAI's first recap went into a deck that looked empty).
    readonly property int newDeckNewCards: 20

    // The decks made (their parents too), each new one with its own new
    // cards limit → done(err).
    function ensureDecks(decks, done, newLimit) {
        root.call("deckNames", {}, (errNames, names) => {
            if (errNames) return done(errNames);
            const made = [];
            for (const d of decks) {
                const parts = d.split("::");
                for (let i = 1; i <= parts.length; i++) {
                    const name = parts.slice(0, i).join("::");
                    if (!(names ?? []).includes(name) && !made.includes(name)) made.push(name);
                }
            }
            root.chain(decks.map(d => ["createDeck", { deck: d }]), err => {
                if (err) return done(err);
                // Needs the shell's add-on: without it the deck keeps its preset's limit.
                root.chain(made.map(d => ["nixbookSetDeckOptions", { deck: d, deckLimits: { newLimit: newLimit ?? root.newDeckNewCards } }]), () => {});
                done("");
            });
        });
    }

    // Notes added, the duplicates and the ones Anki refuses left out.
    // → done(err, added, skipped)
    function addNotes(notes, decks, done, newLimit) {
        root.ensureModels(err => {
            if (err) return done(err, 0, 0);
            root.ensureDecks(decks, err1 => {
                if (err1) return done(err1, 0, 0);
                root.call("canAddNotesWithErrorDetail", { notes: notes }, (err2, verdicts) => {
                    if (err2) return done(err2, 0, 0);
                    const ok = notes.filter((n, i) => (verdicts ?? [])[i]?.canAdd);
                    if (ok.length === 0) return done("", 0, notes.length);
                    root.call("addNotes", { notes: ok }, (err3, ids) => {
                        if (err3) return done(err3, 0, notes.length);
                        done("", (ids ?? []).filter(i => i).length, notes.length - ok.length);
                    });
                });
            }, newLimit);
        });
    }

    // The kana deck (hiragana then katakana, in teaching order) under the
    // Japanese deck → done(message).
    function addKanaDeck(done) {
        const notes = AnkiCards.kanaNotes(root.japaneseDeck);
        const decks = [AnkiCards.kanaDeck(root.japaneseDeck, "hiragana"), AnkiCards.kanaDeck(root.japaneseDeck, "katakana")];
        root.addNotes(notes, decks, (err, added, skipped) => {
            if (err === "unreachable") { if (done) done(Translation.tr("Open Anki first")); return; }
            if (err) { root.error = err; if (done) done(err); return; }
            root.refresh();
            if (done) done(added > 0 ? Translation.tr("%1 kana cards added").arg(added) : Translation.tr("The kana deck is already there"));
        });
    }

    // Words from DAI's recap → the practice deck, now or once Anki is open.
    function addWords(words) {
        const known = new Set(root.pending.map(w => w.w));
        root.pending = [...root.pending, ...words.filter(w => !known.has(w.w))].slice(-200);
        root.saveCache();
        // New words: tried now, even after a failed batch.
        root.wordsRetryAt = 0;
        root.flush();
        return { queued: words.length, waiting: root.pending.length };
    }
    property bool flushing: false
    // nixbook-anki-words installed (jaCards: with learning Japanese set in
    // Nix): full cards with checked audio, furigana, romaji and a picture.
    property bool wordsHelper: false
    Process {
        running: true
        command: ["sh", "-c", "command -v nixbook-anki-words >/dev/null"]
        onExited: (code) => root.wordsHelper = code === 0
    }
    // What the last batch of words gave ({added, updated, failed, words:
    // [{word, audio, accent, picture, check…}]}).
    property var lastWords: null
    // nixbook-anki-words takes at most 50 words (20 grammar cards) a run:
    // the queue goes in batches of that size, each removed once sent, the
    // rest next (a whole queue sent at once lost every word past the 50th).
    readonly property int wordsBatch: 50
    readonly property int grammarBatch: 20
    // A batch that failed waits before it is tried again (1 min, doubling
    // up to 30), or until Anki is open again: each try may start VOICEVOX,
    // and the poll would otherwise try every 30 s.
    property real wordsRetryAt: 0
    property int wordsFailures: 0
    property real grammarRetryAt: 0
    property int grammarFailures: 0
    function retryDelay(failures) {
        return Math.min(30 * 60000, 60000 * Math.pow(2, Math.max(0, failures - 1)));
    }
    function flush() {
        if (root.flushing || root.pending.length === 0 || Date.now() < root.wordsRetryAt) return;
        root.flushing = true;
        const batch = root.pending.slice(0, root.wordsBatch);
        const failed = () => {
            root.wordsFailures++;
            root.wordsRetryAt = Date.now() + root.retryDelay(root.wordsFailures);
        };
        const sent = () => {
            root.wordsFailures = 0;
            root.wordsRetryAt = 0;
            const done = new Set(batch.map(w => w.w));
            root.pending = root.pending.filter(w => !done.has(w.w));
            root.saveCache();
            // The Kana words and Kanji decks made with them (the add-on),
            // DAI's kanji stories in.
            root.syncReadingDecks(AnkiCards.storiesOf(batch));
            root.refresh();
            // The next batch, if any.
            if (root.pending.length > 0) Qt.callLater(root.flush);
        };
        const deck = AnkiCards.practiceDeck(root.japaneseDeck);
        if (!root.wordsHelper) {
            root.addNotes(batch.map(w => AnkiCards.wordNote(w, root.japaneseDeck)), [deck], (err) => {
                root.flushing = false;
                if (!err) sent();
                else if (err !== "unreachable") failed();
            });
            return;
        }
        root.ensureDecks([deck], err => {
            if (err) { root.flushing = false; return; }
            wordsProc.batchDone = sent;
            wordsProc.batchFailed = failed;
            wordsProc.payload = JSON.stringify({ deck: deck, words: batch.map(w => AnkiCards.wordEntry(w)), tags: ["nixbook", "dai-practice"] });
            wordsProc.running = true;
        });
    }
    Process {
        id: wordsProc
        property string payload: ""
        property var batchDone: null
        property var batchFailed: null
        command: ["nixbook-anki-words", "add"]
        stdinEnabled: true
        stdout: StdioCollector { id: wordsOut }
        onRunningChanged: {
            if (!wordsProc.running) return;
            wordsProc.write(wordsProc.payload + "\n");
            wordsProc.stdinEnabled = false;
        }
        onExited: (code) => {
            wordsProc.stdinEnabled = true;
            root.flushing = false;
            let r = null;
            try { r = JSON.parse(wordsOut.text); } catch (e) {}
            if (code === 0 && r && !r.error) {
                root.lastWords = r;
                if (wordsProc.batchDone) wordsProc.batchDone();
            } else {
                console.warn(`[Anki] nixbook-anki-words: ${r?.error ?? `exit ${code}`}`);
                if (wordsProc.batchFailed) wordsProc.batchFailed();
            }
        }
    }

    // DAI's grammar cards from a lesson's recap (a sentence of theirs to
    // fix, a sentence with the lesson's form taken out) → the Grammar deck,
    // now or once Anki is open. 2 new a day there: grammar sentences are
    // slower cards than words.
    readonly property int grammarNewCards: 2
    function addGrammar(items) {
        const known = new Set(root.pendingGrammar.map(g => g.k + ":" + g.s));
        root.pendingGrammar = [...root.pendingGrammar, ...items.filter(g => !known.has(g.k + ":" + g.s))].slice(-100);
        root.saveCache();
        root.grammarRetryAt = 0;
        root.flushGrammar();
        return { queued: items.length, waiting: root.pendingGrammar.length };
    }
    property bool flushingGrammar: false
    property var lastGrammar: null
    function flushGrammar() {
        if (root.flushingGrammar || root.pendingGrammar.length === 0 || Date.now() < root.grammarRetryAt) return;
        root.flushingGrammar = true;
        const batch = root.pendingGrammar.slice(0, root.grammarBatch);
        const deck = AnkiCards.grammarDeck(root.japaneseDeck);
        const failed = () => {
            root.grammarFailures++;
            root.grammarRetryAt = Date.now() + root.retryDelay(root.grammarFailures);
        };
        const sent = () => {
            root.grammarFailures = 0;
            root.grammarRetryAt = 0;
            const done = new Set(batch.map(g => g.k + ":" + g.s));
            root.pendingGrammar = root.pendingGrammar.filter(g => !done.has(g.k + ":" + g.s));
            root.saveCache();
            root.refresh();
            if (root.pendingGrammar.length > 0) Qt.callLater(root.flushGrammar);
        };
        if (!root.wordsHelper) {
            root.addNotes(batch.map(g => AnkiCards.grammarNote(g, root.japaneseDeck)), [deck], (err) => {
                root.flushingGrammar = false;
                if (!err) sent();
                else if (err !== "unreachable") failed();
            }, root.grammarNewCards);
            return;
        }
        root.ensureDecks([deck], err => {
            if (err) { root.flushingGrammar = false; return; }
            grammarProc.batchDone = sent;
            grammarProc.batchFailed = failed;
            grammarProc.payload = JSON.stringify({ deck: deck, items: batch.map(g => AnkiCards.grammarEntry(g)), tags: ["nixbook", "dai-grammar"] });
            grammarProc.running = true;
        }, root.grammarNewCards);
    }
    Process {
        id: grammarProc
        property string payload: ""
        property var batchDone: null
        property var batchFailed: null
        command: ["nixbook-anki-words", "grammar"]
        stdinEnabled: true
        stdout: StdioCollector { id: grammarOut }
        onRunningChanged: {
            if (!grammarProc.running) return;
            grammarProc.write(grammarProc.payload + "\n");
            grammarProc.stdinEnabled = false;
        }
        onExited: (code) => {
            grammarProc.stdinEnabled = true;
            root.flushingGrammar = false;
            let r = null;
            try { r = JSON.parse(grammarOut.text); } catch (e) {}
            if (code === 0 && r && !r.error) {
                root.lastGrammar = r;
                if (grammarProc.batchDone) grammarProc.batchDone();
            } else {
                console.warn(`[Anki] nixbook-anki-words grammar: ${r?.error ?? `exit ${code}`}`);
                if (grammarProc.batchFailed) grammarProc.batchFailed();
            }
        }
    }

    // A deck someone shared (an .apkg: ankiweb.net/shared, GitHub…) into
    // the collection, with its sounds and pictures, synced after →
    // done(message, error).
    property bool importing: false
    property var lastImportDecks: []
    function importPackage(path, done) {
        if (root.importing) { if (done) done("", Translation.tr("An import is already running")); return; }
        root.importing = true;
        // In Anki (opened first when closed), by the shell's add-on: Anki's
        // current importer, cards new. (Without the add-on, AnkiConnect's
        // own import.)
        root.open(() => {
            root.call("nixbookImportPackage", { path: path }, (err, r) => {
                if (err && /unsupported action|has no attribute/i.test(err)) {
                    root.call("importPackage", { path: path }, (err2) => {
                        root.importing = false;
                        root.lastImportDecks = [];
                        if (!err2) root.refresh();
                        if (done) done(err2 ? "" : Translation.tr("Imported into Anki"), err2 ? root.errorText(err2) : "");
                    }, 600000);
                    return;
                }
                root.importing = false;
                root.lastImportDecks = r?.decks ?? [];
                if (!err) { root.refresh(); if (root.signedIn) root.syncNow(); }
                if (done) done(err ? "" : root.importText(r), err ? root.errorText(err) : "");
            }, 600000);
        });
    }
    function importText(r) {
        if (!r) return "";
        if (r.added === 0) return Translation.tr("Nothing new: those cards are already here");
        const deck = (r.decks ?? [])[0] ?? "";
        return deck ? Translation.tr("%1 cards added, in %2").arg(r.added).arg(deck)
            : Translation.tr("%1 cards added").arg(r.added);
    }
    // ------------------------------------------------------------ offered decks

    // Decks for learning Japanese, added in a click (Settings > General >
    // Language, while learning Japanese). A GitHub release is downloaded
    // directly (nixbook-anki-fetch); a deck only on AnkiWeb opens its page in
    // the browser, whose Download is the user's (AnkiWeb's terms allow only
    // a browser and Anki's own apps), and the file is imported when it lands
    // in ~/Downloads.
    readonly property var offers: [
        // `deck`: the top-level deck name it comes as (Anki's import, or the
        // same deck got some other way, from AnkiWeb or Anki's app).
        { id: "kanaAudio", name: "Japanese Kana (2x Audio)", page: "https://ankiweb.net/shared/info/1133476087",
          deck: /^Japanese Kana \(Hiragana, Katakana/,
          what: Translation.tr("Hiragana and katakana, each with a male and a female voice, mnemonics and stroke order (from AnkiWeb: press Download there)") },
        { id: "kaishi", name: "Kaishi 1.5k", repo: "donkuri/kaishi", deck: /^Kaishi 1\.5k/,
          what: Translation.tr("The first 1,500 words, each with its audio and an example sentence with audio (about 110 MB)") },
        // The best rated numbers deck on AnkiWeb, kept up to date (2026-11).
        { id: "numbers", name: "Japanese numbers, counters, time, age, days and more + AUDIO", page: "https://ankiweb.net/shared/info/1074716649",
          deck: /^Japanese numbers/i,
          what: Translation.tr("Numbers up to a trillion, counters (people, things, flat things…), time, dates and ages, with native audio; you type the answers (from AnkiWeb: press Download there)") },
    ]
    // id → { decks: [names], tag }: what each offer added.
    property var fetched: ({})
    // Added: a deck it brought is there, or one of that name (the deck was
    // already in the collection: the import adds nothing then).
    function offerAdded(id) {
        const decks = root.fetched[id]?.decks ?? [];
        const o = root.offers.find(x => x.id === id);
        return decks.some(d => root.topDecks.indexOf(d.split("::")[0]) >= 0)
            || (o?.deck ? root.topDecks.some(n => o.deck.test(n)) : false);
    }
    // An AnkiConnect error in words: "unreachable" is Anki closed, still
    // starting, or busy in a window (its first sync, a dialog) past the wait.
    function errorText(err) {
        return err === "unreachable" ? Translation.tr("Anki isn't open or is busy") : String(err ?? "");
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
        command: ["nixbook-pick-file", "--title", Translation.tr("Import an Anki deck"), "--getopenfilename",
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

    function refreshAccount(done) {
        root.call("nixbookAccount", {}, (err, r) => {
            if (err === "unreachable" || err === "off") { if (done) done(); return; }
            root.accountSupported = !err;
            const account = err ? null : r;
            if (!root.same(root.account, account)) root.account = account;
            if (done) done();
        });
    }
    // Anki's own sign-in window (the password typed there, never seen
    // here), then a sync; looked at every 2 s for 3 minutes until signed in.
    function signIn() {
        root.open(() => {
            if (!root.accountSupported) { root.raise(); return; }
            root.call("nixbookSignIn", {}, () => {
                Qt.callLater(root.raise);
                accountPoll.tries = 0;
                accountPoll.start();
            });
        });
    }
    function signOut(done) {
        root.call("nixbookSignOut", {}, (err) => {
            root.refreshAccount();
            if (done) done(err);
        });
    }
    // A sync with AnkiWeb now (AnkiConnect's sync, no window) → done(error).
    function syncNow(done) {
        root.syncing = true;
        root.call("sync", {}, (err) => {
            root.syncing = false;
            root.refreshAccount();
            // A sync may bring reviews made elsewhere, on other days too.
            root.reviewedTodaySeen = -1;
            root.refresh();
            if (done) done(err);
        }, 120000);
    }
    Timer {
        id: accountPoll
        property int tries: 0
        interval: 2000
        repeat: true
        onTriggered: {
            if (++tries > 90 || root.signedIn) { stop(); return; }
            root.refreshAccount();
        }
    }

    // ------------------------------------------------------------ Anki itself

    // Anki opened, then what to do once AnkiConnect answers (up to a minute:
    // its first start asks for a profile).
    property var whenOpen: null
    property int startTries: 0
    function open(then) {
        root.whenOpen = then ?? null;
        root.call("version", {}, err => {
            if (!err) return root.opened();
            if (root.installed === false) { root.error = Translation.tr("Anki isn't installed"); return; }
            AppLaunch.spawn(["anki"]);
            root.starting = true;
            root.startTries = 0;
            startTimer.restart();
        });
    }
    function opened() {
        root.starting = false;
        startTimer.stop();
        const then = root.whenOpen;
        root.whenOpen = null;
        root.refresh();
        if (then) then();
        else root.raise();
    }
    Timer {
        id: startTimer
        interval: 1500
        repeat: true
        onTriggered: {
            if (++root.startTries > 40) { stop(); root.starting = false; return; }
            root.call("version", {}, err => { if (!err && root.starting) root.opened(); });
        }
    }

    // Anki's window is open (AnkiConnect not answering then means it lacks
    // the add-on).
    readonly property bool windowOpen: (WM.windowList ?? []).some(w => /anki/i.test(w.appId ?? ""))
    // Anki's window in front.
    function raise() {
        const w = (WM.windowList ?? []).find(w => /anki/i.test(w.appId ?? ""));
        if (w) WM.focusWindow(w.id);
    }

    // Reviewing the deck in Anki (opened first when closed).
    function study() {
        root.open(() => {
            const done = () => Qt.callLater(root.raise);
            if (root.deck && root.counts.found) root.call("guiDeckReview", { name: root.deck }, done);
            else root.call("guiDeckBrowser", {}, done);
        });
    }

    // ------------------------------------------------------------ cache

    // Written by the FileView (atomically: a temporary file renamed over
    // it), never on a command line, where other users could read it in
    // /proc and a long one failed silently. Never before it was read: a
    // write then would replace the words still waiting with an empty list.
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
                root.practiceMasked = Array.isArray(c.practiceMasked) ? c.practiceMasked : [];
                root.practiceMaskedOf = typeof c.practiceMaskedOf === "string" ? c.practiceMaskedOf : "";
                if (c.reading && c.reading.kana) root.reading = c.reading;
                // Words given before the file was read are kept too.
                const pending = Array.isArray(c.pending) ? c.pending : [];
                const seen = new Set(pending.map(w => w.w));
                root.pending = [...pending, ...root.pending.filter(w => !seen.has(w.w))];
                const grammar = Array.isArray(c.pendingGrammar) ? c.pendingGrammar : [];
                const seenG = new Set(grammar.map(g => g.k + ":" + g.s));
                root.pendingGrammar = [...grammar, ...root.pendingGrammar.filter(g => !seenG.has(g.k + ":" + g.s))];
                root.fetched = c.fetched && typeof c.fetched === "object" ? c.fetched : ({});
            } catch (e) {}
            root.cacheLoaded = true;
        }
        onLoadFailed: root.cacheLoaded = true
    }
    onCacheLoadedChanged: if (root.cacheLoaded && root.cacheWanted) root.writeCache()
    // Several changes in a row are written once.
    property bool cacheWanted: false
    property bool cacheQueued: false
    function saveCache() {
        root.cacheWanted = true;
        if (!root.cacheLoaded || root.cacheQueued) return;
        root.cacheQueued = true;
        Qt.callLater(root.writeCache);
    }
    function writeCache() {
        root.cacheQueued = false;
        if (!root.cacheLoaded || !root.cacheWanted) return;
        root.cacheWanted = false;
        cacheFile.setText(JSON.stringify({ recent: root.recentCards, recentAt: root.recentAt, practice: root.practiceCards,
            practiceMasked: root.practiceMasked, practiceMaskedOf: root.practiceMaskedOf, reading: root.reading,
            pending: root.pending, pendingGrammar: root.pendingGrammar, fetched: root.fetched }));
    }
}
