pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.functions

/**
 * Learning Japanese words (the desktop widget `japaneseWord`, the lock
 * screen's word, DAI's practice): the deck is JMdict's common words in the
 * order a learner meets them, the ones in the shell's own menus first
 * (assets/japanese/words.json, made at build time by scripts/ja-ui-text.py);
 * what you know is kept in $XDG_STATE_HOME/nixbook-shell/japanese-words.json.
 * No AI: the schedule is plain code (JapaneseSrs, japanese_srs.js).
 *
 * IPC `japanese`: status | know | again | practice | level [0-4] | peek.
 */
Singleton {
    id: root

    readonly property string deckPath: Quickshell.shellPath("assets/japanese/words.json")
    readonly property string statePath: `${Quickshell.env("XDG_STATE_HOME") || `${Quickshell.env("HOME")}/.local/state`}/nixbook-shell/japanese-words.json`

    // The interface's level (Translation.japaneseLevel), which the word is
    // written at too: 1 romaji, 2 kana, 3 kanji with furigana, 4 kanji.
    readonly property int level: Math.max(0, Math.min(4, Config.options?.language?.japanese?.level ?? 0))
    readonly property int newPerDay: Math.max(1, Config.options?.language?.japanese?.newPerDay ?? 5)

    property var deck: []
    property var order: []
    property var byId: ({})
    property var state: JapaneseSrs.normalize(null)
    property bool stateLoaded: false
    readonly property bool ready: root.deck.length > 0 && root.stateLoaded

    // The word shown now ({ id, w, r, ro, m, p }) and whether it is new.
    property var current: null
    property string currentKind: "none"
    // The lock screen's word: the one to learn now, else the last one seen.
    readonly property var lockWord: {
        root.revision;
        return root.current ?? (JapaneseSrs.practiceWords(root.deck, root.state, 1)[0] ?? null);
    }
    // Bumped on every change, for bindings on the counts.
    property int revision: 0
    readonly property var counts: {
        root.revision;
        return JapaneseSrs.stats(root.state, Date.now());
    }

    FileView {
        id: deckFile
        path: root.deckPath
        printErrors: false
        onLoaded: {
            try {
                const words = JSON.parse(deckFile.text());
                const ids = {};
                for (const w of words) ids[w.id] = w;
                root.byId = ids;
                root.order = JapaneseSrs.learningOrder(words);
                root.deck = words;
            } catch (e) {
                console.log("[JapaneseWords] Can't read the deck:", e);
            }
            root.refresh();
        }
    }

    FileView {
        id: stateFile
        path: root.statePath
        printErrors: false
        onLoaded: {
            try {
                root.state = JapaneseSrs.normalize(JSON.parse(stateFile.text()));
            } catch (e) {
                root.state = JapaneseSrs.normalize(null);
            }
            root.stateLoaded = true;
            root.refresh();
        }
        onLoadFailed: {
            root.stateLoaded = true;
            root.refresh();
        }
    }

    function save() {
        Quickshell.execDetached(["bash", "-c", 'mkdir -p "${1%/*}" && printf "%s" "$2" >"$1.tmp" && mv -f "$1.tmp" "$1"',
            "japanese-words", root.statePath, JSON.stringify(root.state)]);
    }

    // Picks the word to show (the same one until it is answered).
    function refresh() {
        if (!root.ready) return;
        const now = Date.now();
        const p = JapaneseSrs.pick(root.deck, root.order, root.state, now, root.newPerDay);
        root.currentKind = p.kind;
        root.current = p.id ? root.byId[p.id] ?? null : null;
        if (p.id && root.state.current !== p.id) {
            root.state.current = p.id;
            root.save();
        }
        root.revision++;
        const wait = JapaneseSrs.nextDue(root.state, now);
        dueTimer.interval = wait > 0 ? Math.min(wait + 1000, 6 * 3600 * 1000) : 6 * 3600 * 1000;
        dueTimer.restart();
    }

    function answer(known) {
        if (!root.current) return;
        JapaneseSrs.grade(root.state, root.current.id, known, Date.now());
        root.save();
        root.refresh();
    }
    function know() { root.answer(true) }
    function again() { root.answer(false) }

    // The next word due, or midnight's new words.
    Timer {
        id: dueTimer
        repeat: false
        onTriggered: root.refresh()
    }

    // How a word is written at the current level: { main, ruby, sub }.
    function display(word) {
        return word ? JapaneseSrs.display(word, root.level) : { main: "", ruby: "", sub: "" };
    }

    // DAI's Japanese practice (Ai.startJapanesePractice): how it writes at
    // the user's level, the words they are learning, and how it corrects.
    function practicePrompt() {
        const lvl = Math.max(1, root.level);
        const words = JapaneseSrs.practiceWords(root.deck, root.state, 30).map(w => JapaneseSrs.practiceForm(w, lvl));
        const script = [
            "",
            "Write all Japanese in romaji (as typed in a Japanese input method: kyou, tsuuchi, konnichiwa), never in kana or kanji, each sentence followed by its English meaning in brackets.",
            "Write Japanese in kana only (hiragana; katakana for loanwords), no kanji, with spaces between words; put the romaji of each sentence under it, and the English only for a new word or when they are stuck.",
            "Write Japanese in kanji and kana, the reading in brackets after every word with kanji, like 今日(きょう)の予定(よてい); no romaji; English only when they ask or are stuck.",
            "Write natural Japanese as a Japanese person would, no readings and no romaji; explain in English only when they ask.",
        ][lvl];
        return "This conversation is the user's Japanese practice: they are learning Japanese (level "
            + lvl + " of 4 in their desktop). Talk with them in Japanese about everyday things, or what they bring up, in short turns of one to three simple sentences (beginner grammar and common words; a little above what they write), and end your turn with a question so the talk goes on. "
            + script
            + " They may write in English, romaji, kana or kanji: understand all of it, and answer in Japanese. When their Japanese has a mistake, answer first, then add a line starting with \"Correction:\" giving their sentence corrected and why in a few English words; nothing when it was right. When they ask what a word means or how to say something, tell them, then use it."
            + (words.length > 0 ? " Words they are learning, to use when they fit: " + words.join("; ") + "." : "")
            + " Don't use the desktop tools in this conversation unless they ask for something on the computer.";
    }

    IpcHandler {
        target: "japanese"
        function status(): string {
            const c = root.counts;
            const w = root.current;
            return JSON.stringify({
                level: root.level,
                word: w ? { w: w.w, r: w.r, ro: w.ro, m: w.m } : null,
                kind: root.currentKind,
                learning: c.learning,
                known: c.known,
                due: c.due,
                deck: root.deck.length,
            });
        }
        // The interface in your language for a moment, and back (Mod+Shift+J).
        function peek(): string {
            if (Translation.japaneseLevel === 0) return "error: not learning Japanese (level 0)";
            Translation.togglePeek();
            return Translation.peekActive ? "peeking" : "japanese";
        }
        function know(): void { root.know() }
        function again(): void { root.again() }
        function practice(): string { return Ai.startJapanesePractice() ? "ok" : "error: DAI isn't available (Claude Code not found, or AI off)" }
        function level(n: string): string {
            const v = parseInt(n);
            if (isNaN(v) || v < 0 || v > 4) return "error: 0 (off) to 4";
            if (NixManaged.isPinned("language.japanese.level")) return "error: set in Nix";
            Config.options.language.japanese.level = v;
            return "ok";
        }
    }
}
