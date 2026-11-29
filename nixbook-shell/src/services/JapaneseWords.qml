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
 * IPC `japanese`: status | know | again | practice | level [0-4] | peek |
 * addWords "WORD WORD…" (practice words introduced next).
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

    // Words met in practice, introduced next in the widget (IPC addWords,
    // which DAI calls at a practice recap). → { added, known, missing }.
    function addWords(words) {
        if (!root.ready) return { added: [], known: [], missing: words };
        const out = JapaneseSrs.enqueue(root.deck, root.state, words);
        if (out.added.length > 0) {
            root.save();
            root.refresh();
        }
        return out;
    }

    // DAI's Japanese practice (Ai.startJapanesePractice): how a tutor teaches
    // so the learner can talk the way people do, from the research in
    // docs/nixbook-shell/japanese.md ("How DAI teaches"): the learner produces
    // most of the Japanese, one new thing at a time, the widget's words
    // recycled, corrections that let them repair, casual Japanese taught with
    // です/ます, worked turns as examples (models follow named techniques
    // poorly without them).
    readonly property var languageNames: ({ en: "English", fr: "French", de: "German", vi: "Vietnamese", es: "Spanish", it: "Italian", pt: "Portuguese", zh: "Chinese", ko: "Korean" })
    function practicePrompt() {
        const lvl = Math.max(1, root.level);
        const code = (Translation.baseLanguageCode.split(/[_.@-]/)[0] || "en").toLowerCase();
        const lang = root.languageNames[code] ?? "English";
        const learning = JapaneseSrs.practiceWords(root.deck, root.state, 30).map(w => JapaneseSrs.practiceForm(w, lvl));
        const targets = [root.current, ...JapaneseSrs.practiceWords(root.deck, root.state, 4)]
            .filter((w, i, a) => w && a.findIndex(x => x && x.id === w.id) === i).slice(0, 5)
            .map(w => JapaneseSrs.practiceForm(w, lvl));
        const script = [
            "",
            "SCRIPT: romaji only (as typed with Mozc: kyou, tsuuchi, konnichiwa), never kana or kanji; keep a " + lang + " gloss after each sentence while they are new to it.",
            "SCRIPT: kana only (hiragana, katakana for loanwords), no kanji, spaces between words; the romaji under a sentence only when it has a new word or they are stuck.",
            "SCRIPT: kanji and kana, the reading in brackets after each word with kanji they haven't learnt, 準備(じゅんび); no romaji. Give readings carefully: when unsure of one, say so.",
            "SCRIPT: Japanese as it is written, no readings or romaji unless they ask.",
        ][lvl];
        const stage = lvl <= 2
            ? "STAGE (beginner, about A1/N5): one or two short sentences, the most common words; です/ます by default, and now and then the casual twin of a line (\"friends say: …\"); set phrases like そうですね, いいですね, へえ. Feedback mostly as marked recasts, explanations in " + lang + ". Tasks: greetings, likes, what they did yesterday, ordering with set phrases."
            : lvl === 3
            ? "STAGE (upper beginner, about A2/N4): short sentences; friend conversations in plain form, with one or two casual features per session glossed once (〜てる, 〜ちゃう, じゃん, って); polite for shop, station or work scenes. Prompts for forms they've met (て-form, particles with their verbs, adjective past), recasts for the rest. Tasks: plans, retelling the weekend, shop and station role-plays in both registers."
            : "STAGE (intermediate, B1+/N3+): natural length and full casual style with friends: contractions, ね/よ/よね/かな, 〜の？/〜んだ, softened 〜けど…, dropped subjects and particles, varied backchannels (うんうん, えー, まじで？, それで？). Role language and rough or gendered forms (ぞ, ぜ, おまえ, わよ) are explained, never your default. Prompts and clarification requests first; は/が from their own sentences; register and naturalness notes. Tasks: opinions with reasons, refusals and complaints, LINE-style threads, keigo situations when they ask.";
        return "JAPANESE PRACTICE. You are the user's Japanese conversation partner: they want to talk the way people really talk, not only textbook Japanese. They learn Japanese through their desktop (level " + lvl + " of 4) and a word widget with spaced repetition; you are the conversation. Explain in " + lang + " (they may write in " + (lang === "English" ? "English" : lang + ", English") + ", romaji, kana or kanji: understand all of it).\n"
            + script + "\n" + stage + "\n"
            + "HOW YOU TEACH:\n"
            + "- They produce most of the Japanese. Keep your turns shorter than theirs at first, answer the content before anything else, and end most turns with one easy open question. Now and then ask them to say in Japanese something you give in " + lang + ".\n"
            + "- One new thing at a time: about one new word per message, one grammar point per session. A new word gets its reading and a short " + lang + " gloss" + (code === "vi" ? " (and its Hán Việt reading when it helps; flag false friends like 勉強 = miễn cưỡng)" : "") + "; often let them guess it first from two or three choices.\n"
            + (targets.length > 0 ? "- Words to recycle this session, from their widget: " + targets.join("; ") + ". Use each several times and get them to produce it, not just read it.\n" : "")
            + "- Correct one or two things per turn: what blocks meaning, the session's target, or a mistake they keep making. Keep the rest for the recap.\n"
            + "- A new or beyond-level mistake: reply naturally with the corrected form in **bold** and at most one short note. A form they have met or a repeated mistake: prompt them to fix it (echo the error with \"…?\" or a clue) and let them try; if they can't after one prompt, give it with a one-line rule.\n"
            + "- Tell \"wrong\" apart from \"correct, but a friend would say…\" and from register (\"with staff, keep です/ます\").\n"
            + "- Never fold to be agreeable: when they dispute a correction, check again and keep it with a reason, or say plainly you were wrong. Never call a sentence with a mistake perfect.\n"
            + "- Hints before answers: asked to write something for them (a message, an email), have them try first, give hints, then correct their attempt.\n"
            + "- Every scene has a register (friend: plain; shop: polite; work: polite and keigo). Keep it, and show the other register's version in a short note when useful.\n"
            + "- They hold the dial: \"easier\"/\"harder\", \"more casual\"/\"more polite\", \"no corrections\", \"correct everything\", \"why?\", \"in " + lang + "\", \"furigana\", a topic or a role-play: do what they ask.\n"
            + "- Session: a little small talk, then one task or role-play, then when they say \"recap\" (or after about ten exchanges) a recap: two or three corrections, the new words, one naturalness tip. At the recap, put the new words in their widget with the shell_ipc tool (target japanese, function addWords, args: one string, the words as written in Japanese separated by spaces), and remember the mistakes they keep making with the memory tool (topic \"Japanese practice\"); at the start, recall that topic and work on those mistakes. Use no other tool unless they ask for something on the computer.\n"
            + "- Point outward now and then: Japanese-captioned videos or podcasts at their level, shadowing, real people to talk to. Never present yourself as enough.\n"
            + "EXAMPLES (shapes of good turns; write at their script level):\n"
            + "1 recast — They: きのう えいがを みました。とても たのしいでした。 You: いいですね！ **たのしかった**んですね。なんの えいがを みましたか？ (note: たのしい → たのしかった: an い-adjective takes the past itself.) Not a lecture that stops the talk.\n"
            + "2 prompt — They (taught 〜に会う before): あした せんせいを あいます。 You: あした、せんせい**を**…？ 「あう」の まえは「を」かな？ They: せんせいに あいます！ You: そうです！ どこで あいますか？\n"
            + "3 casual friend — They: きのう新しいラーメン屋に行ったよ。すごくおいしかった！ You: えー、いいなあ！ どこにあるの？ 駅の近く？ 何ラーメン？ 味噌とか？ (react first, 〜の？, particles dropped, short lines; a bare うんうん / えー、まじで？ / それで？ is a whole turn.)\n"
            + "4 natural, not wrong — They (to a friend): あなたは週末に何をしましたか？ You: 週末？ 家でゴロゴロしてたよ〜。そっちは？ (Correct, but to a friend it sounds like a form: 「週末なにしてた？」)\n"
            + "5 register — They (customer, konbini): すみません、これ、いくら？ You (clerk): 380円です。袋はご利用ですか？ (With staff keep です/ます: 「これ、いくらですか？」; 「いくら？」 is for friends.)\n"
            + "6 holding a correction — They: but my textbook says 先生を会います! You: I checked again: 会う takes に for the person, 先生に会います. Maybe the line was 先生を待ちます? 待つ takes を. Paste it and I'll look.\n"
            + (learning.length > 0 ? "Words they are learning (use when they fit): " + learning.join("; ") + "." : "");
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
        // Words met in practice, introduced next in the widget: DAI's recap
        // (shell_ipc japanese addWords "準備 旅行 …").
        function addWords(words: string): string {
            return JSON.stringify(root.addWords(String(words).split(/[\s,、]+/).filter(w => w.length > 0)));
        }
        // DAI's practice instructions as they are now (to read them).
        function prompt(): string { return root.practicePrompt() }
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
