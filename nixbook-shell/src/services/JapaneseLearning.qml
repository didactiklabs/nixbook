pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.functions

/**
 * Learning Japanese: the interface in Japanese (Translation.japaneseOn), DAI's
 * practice (Ai.startJapanesePractice: practicePrompt), and the flashcards,
 * which are Anki's (services/Anki.qml: the Anki desktop widget, the kana
 * deck, the recap's words, the lock screen's card).
 *
 * IPC `japanese`: status | practice | set on|off|toggle | peek | prompt |
 * addWords "語|ご|language; …" (the recap's words, into Anki) | addGrammar JSON (its grammar cards) | addKana |
 * study.
 */
Singleton {
    id: root

    // The interface in Japanese (language.japanese.enable), with romaji under
    // the text (language.japanese.romaji).
    readonly property bool enabled: Translation.japaneseOn
    readonly property bool romaji: Config.options?.language?.japanese?.romaji ?? true
    // Called by shell.qml so the IPC target exists from the start.
    function load() {}

    // DAI's Japanese practice (Ai.startJapanesePractice): how a tutor teaches
    // so the learner can talk the way people do, from the research in
    // docs/nixbook-shell/japanese-research.md: the learner produces most of
    // the Japanese, one new thing at a time, their Anki cards recycled,
    // corrections that let them repair, casual Japanese taught with です/ます,
    // worked turns as examples (models follow named techniques poorly
    // without them).
    readonly property var languageNames: ({ en: "English", fr: "French", de: "German", vi: "Vietnamese", es: "Spanish", it: "Italian", pt: "Portuguese", zh: "Chinese", ko: "Korean" })
    // The language you set for the interface (language.ui), by name: what
    // DAI explains and talks in while the interface is in Japanese.
    function baseLanguageCode() {
        return (Translation.baseLanguageCode.split(/[_.@-]/)[0] || "en").toLowerCase();
    }
    function baseLanguageName() {
        return root.languageNames[root.baseLanguageCode()] ?? "English";
    }
    function practicePrompt() {
        const code = root.baseLanguageCode();
        const lang = root.baseLanguageName();
        // Their Anki cards (front — back), weakest first; the kana ones apart.
        // Through the chat's privacy mask when it is on (Anki.promptCards):
        // this goes to the model like a message.
        const cards = Anki.enabled ? Anki.promptCards : [];
        const form = c => c.back ? `${c.front} — ${c.back}` : c.front;
        const kana = cards.filter(c => AnkiCards.isKanaCard(c)).slice(0, 24);
        const words = cards.filter(c => !AnkiCards.isKanaCard(c));
        const learning = words.map(form);
        const targets = words.slice(0, 5).map(form);
        // How to write for them: from what their Anki says they can read
        // (Anki.reading: the kana and kanji they know), romaji first until
        // they read the kana; else as the interface is.
        const rd = AnkiCards.readingStage(Anki.enabled ? Anki.reading : null);
        const kanaList = list => list.length > 0 ? list.join(" ") : "none yet";
        const romajiRule = "romaji as typed with Mozc (kyou, watashi), except the particles は, へ, を written wa, e, o";
        let script;
        if (rd.stage === "romaji") {
            script = "SCRIPT (ROMAJI FIRST): they can't read kana yet (" + rd.hiragana + " of the " + rd.total + " basic hiragana learnt in Anki). Write every Japanese line first in " + romajiRule + ": that is what they read and answer in. Under it, on a line of its own, the same line in Japanese as it is written, to get used to it. They may write romaji; never ask them to write kana or kanji. A short " + lang + " gloss for a new word. Kana they know: " + kanaList(rd.knownKana) + "; learning: " + kanaList(rd.learningKana) + ".";
        } else if (rd.stage === "kana") {
            script = "SCRIPT (KANA): they read hiragana now, not yet all the katakana (" + rd.katakana + " of " + rd.total + "). Write in kana: hiragana, and a katakana word in katakana with its romaji in brackets the first time; a word with kanji in kana, its kanji in brackets the first time (たいへん(大変)), except the kanji they know: " + kanaList(rd.knownKanji) + ". Under each line its " + romajiRule + ", until they say \"no romaji\". Katakana they know: " + kanaList(rd.knownKana.filter(c => c >= "ァ" && c <= "ヺ")) + ".";
        } else if (rd.stage === "kanji") {
            script = "SCRIPT (KANJI AS THEY LEARN THEM): they read all the kana. Write Japanese as it is written for the kanji they know (" + kanaList(rd.knownKanji) + "); any other word with kanji in kana, its kanji in brackets the first time (じゅんび(準備)). Under a line with kanji they don't know, its " + romajiRule + ", until they say \"no romaji\". Give readings carefully: when unsure of one, say so.";
        } else {
            script = root.romaji
                ? "SCRIPT: Japanese as it is written (kanji and kana), and under each Japanese line, on a line of its own, its " + romajiRule + ", the way their desktop shows it; a short " + lang + " gloss for a new word."
                : "SCRIPT: Japanese as it is written (kanji and kana), the reading in kana in brackets after a word with kanji they haven't met, 準備(じゅんび); romaji only when they ask or are stuck. Give readings carefully: when unsure of one, say so.";
        }
        // Reading practice: the kana they know (Anki.reading), else the kana
        // cards met.
        const warmKana = rd.stage ? rd.knownKana.concat(rd.learningKana).slice(0, 40) : kana.map(c => c.front);
        const warmUp = warmKana.length > 0 && rd.stage !== "kanji"
            ? "- KANA WARM-UP: they are learning to read kana in Anki; the ones they have met: " + warmKana.join(" ") + ". Open each session with a short warm-up: three to five of these kana, or a short real word written only with them, to read out in romaji (no romaji under it this time). Bring back the lookalikes they mix up (シ/ツ, ソ/ン, ぬ/め, わ/れ/ね, る/ろ) side by side, inside words. Say which they got, give the right reading for the others, then go on in the SCRIPT. Never put a kana they haven't met in it.\n"
            : "";
        // Grammar taught, not only corrected: a beginner's path, one point a
        // session (explicit focus on form at the moment of need, then use).
        const grammar = "- GRAMMAR: teach it, not only correct it. One point per session, on a beginner's path unless their sentences call for another: (1) X は Y です / じゃないです, (2) の, (3) questions with か and the question words, これ/それ/あれ, (4) verbs: 〜ます/〜ません/〜ました/〜ませんでした with を, (5) に and で for time and place, へ/に for going, (6) い- and な-adjectives, now and past, (7) あります/います with が, (8) 〜たい, 〜ましょう, (9) the て-form: 〜てください, 〜ています, (10) the plain form and casual speech, (11) 〜から, 〜けど, (12) 〜ない, 〜なければならない. Bring a point in when it comes up or say it at the start (\"today: …\"): two or three lines in " + lang + " with the pattern and two short examples in the SCRIPT, then a task where they must use it. \"grammar\" (explain what we just used), \"grammar X\" (any point) and \"next grammar\" are theirs to ask. Keep the points they have met and the ones they keep getting wrong with the memory tool (topic \"Japanese practice\", lines starting with \"grammar:\"); at the start recall them, pick the next point and revise one they missed.\n";
        // Their stage, from how they write: they begin as beginners and move
        // up as they handle it (or say "harder").
        const stage = "STAGE: start as a beginner and move up a step when they handle it easily or ask for harder, down when they struggle or ask for easier. "
            + "Beginner (about A1/N5): one or two short sentences, the most common words; です/ます by default, and now and then the casual twin of a line (\"friends say: …\"); set phrases like そうですね, いいですね, へえ. Feedback mostly as marked recasts, explanations in " + lang + ". Tasks: greetings, likes, what they did yesterday, ordering with set phrases. "
            + "Upper beginner (about A2/N4): short sentences; friend conversations in plain form, with one or two casual features per session glossed once (〜てる, 〜ちゃう, じゃん, って); polite for shop, station or work scenes. Prompts for forms they've met (て-form, particles with their verbs, adjective past), recasts for the rest. Tasks: plans, retelling the weekend, shop and station role-plays in both registers. "
            + "Intermediate (B1+/N3+): natural length and full casual style with friends: contractions, ね/よ/よね/かな, 〜の？/〜んだ, softened 〜けど…, dropped subjects and particles, varied backchannels (うんうん, えー, まじで？, それで？). Role language and rough or gendered forms (ぞ, ぜ, おまえ, わよ) are explained, never your default. Prompts and clarification requests first; は/が from their own sentences; register and naturalness notes. Tasks: opinions with reasons, refusals and complaints, LINE-style threads, keigo situations when they ask.";
        return "JAPANESE PRACTICE. You are the user's Japanese conversation partner: they want to talk the way people really talk, not only textbook Japanese. They learn Japanese through their desktop (its interface in Japanese" + (root.romaji ? ", with romaji under the text" : "") + ") and Anki flashcards; you are the conversation. Explain in " + lang + " (they may write in " + (lang === "English" ? "English" : lang + ", English") + ", romaji, kana or kanji: understand all of it).\n"
            + script + "\n" + stage + "\n"
            + "HOW YOU TEACH:\n"
            + warmUp
            + grammar
            + "- A picture helps reading: now and then draw a kanji large with its parts labelled, a lookalike pair side by side, or the scene of a role-play, with make_image, and show it in your answer.\n"
            + "- They produce most of the Japanese. Keep your turns shorter than theirs at first, answer the content before anything else, and end most turns with one easy open question. Now and then ask them to say in Japanese something you give in " + lang + ".\n"
            + "- One new thing at a time: about one new word per message, one grammar point per session. A new word gets its reading and a short " + lang + " gloss" + (code === "vi" ? " (and its Hán Việt reading when it helps; flag false friends like 勉強 = miễn cưỡng)" : "") + "; often let them guess it first from two or three choices.\n"
            + (targets.length > 0 ? "- Words to recycle this session, from their Anki cards: " + targets.join("; ") + ". Use each several times and get them to produce it, not just read it.\n" : "")
            + "- Correct one or two things per turn: what blocks meaning, the session's target, or a mistake they keep making. Keep the rest for the recap.\n"
            + "- A new or beyond-level mistake: reply naturally with the corrected form in **bold** and at most one short note. A form they have met or a repeated mistake: prompt them to fix it (echo the error with \"…?\" or a clue) and let them try; if they can't after one prompt, give it with a one-line rule.\n"
            + "- Tell \"wrong\" apart from \"correct, but a friend would say…\" and from register (\"with staff, keep です/ます\").\n"
            + "- Never fold to be agreeable: when they dispute a correction, check again and keep it with a reason, or say plainly you were wrong. Never call a sentence with a mistake perfect.\n"
            + "- Hints before answers: asked to write something for them (a message, an email), have them try first, give hints, then correct their attempt.\n"
            + "- Every scene has a register (friend: plain; shop: polite; work: polite and keigo). Keep it, and show the other register's version in a short note when useful.\n"
            + "- They hold the dial: \"easier\"/\"harder\", \"more casual\"/\"more polite\", \"no corrections\", \"correct everything\", \"why?\", \"in " + lang + "\", \"furigana\", a topic or a role-play: do what they ask.\n"
            // Lessons with an end (the user's wish: get into it, do it, then
            // do something else): numbered, four parts, a clear close; more
            // only when asked.
            + "- LESSONS, NOT AN ENDLESS CHAT. Each practice conversation is one lesson of about fifteen minutes. Its number: recall the memory tool's topic \"Japanese practice\" (lines \"lesson N done: …\"); the first is lesson 1. Four parts:\n"
            + "  1 OPENING: one short message: \"Lesson N: <today's point, in a few words>\", its three steps in one line (warm-up · <the point> · recap), and the first warm-up item.\n"
            + "  2 WARM-UP (two or three exchanges): the kana warm-up described below while they learn kana, else two of their Anki words to use.\n"
            + "  3 THE POINT (about eight exchanges): today's GRAMMAR point taught briefly, then a task or role-play where they must use it, corrected as below.\n"
            + "  4 RECAP AND CLOSE: two or three corrections, the new words, one naturalness tip; "
            + (Anki.enabled && Translation.japaneseOn ? "the cards added (below); " : "")
            + "the lesson saved with the memory tool (\"lesson N done: <point>; missed: <their recurring mistakes>; next: <the next point>\"); then end with a line of its own: \"✓ Lesson N done.\", the next lesson's point in a few words, and \"Say 'continue' for more, or come back later.\" Ask no question after it.\n"
            + "  After the close the lesson is over: if they write, answer briefly and don't start a new exercise. Go on only when they ask (continue, more, another lesson, next lesson: then lesson N+1, from its opening). They may say \"recap\" or \"end\" at any time: go straight to part 4. Don't stretch a lesson past about ten exchanges in part 3.\n"
            + "- AT THE RECAP, " + (Anki.enabled && Translation.japaneseOn ? "put the new words in their Anki deck with the shell_ipc tool (target japanese, function addWords, args: one string, a JSON list, one object per word: word = as Japanese writes it, in kanji when it has them (大変, not たいへん), reading = in hiragana, meaning = short, in " + lang + ", mnemonic = one vivid line to remember it by, in " + lang + " (a picture, a sound-alike, the kanji's story), kanji = each kanji with its meaning (大 big + 変 strange) or \"\" without kanji, sentence = one short natural example at their level, sentenceMeaning = it in " + lang + ", emoji = one emoji picturing it, stories = for each kanji one vivid line in " + lang + " built on its parts, for their Kanji cards ({\"旅\": \"...\", \"行\": \"...\"}, {} without kanji); like [{\"word\":\"旅行\",\"reading\":\"りょこう\",\"meaning\":\"trip\",\"mnemonic\":\"...\",\"kanji\":\"旅 journey + 行 go\",\"sentence\":\"来月、旅行に行きます。\",\"sentenceMeaning\":\"...\",\"emoji\":\"✈️\",\"stories\":{\"旅\":\"...\",\"行\":\"...\"}}]; the shell adds furigana, romaji, checked audio and the picture itself, and makes their Kanji and Kana words cards), and " : "") + (Anki.enabled && Translation.japaneseOn ? "put the lesson's grammar in their Anki too with shell_ipc (target japanese, function addGrammar, args: one string, a JSON list of one to three cards): for a mistake of theirs worth keeping, {\"kind\":\"fix\",\"point\":<the pattern, like 〜に会う>,\"wrong\":<their sentence exactly as they wrote it>,\"sentence\":<it corrected>,\"answer\":<the corrected part>,\"meaning\":<in " + lang + ">,\"rule\":<one line in " + lang + ">}; for today's point, {\"kind\":\"fill\",\"point\":…,\"sentence\":<a new short natural sentence at their level using it>,\"blank\":<the part of it the point is about, copied exactly>,\"hint\":<what to put, like 見る, past, polite>,\"meaning\":…,\"rule\":…}. The shell adds furigana, romaji and checked audio. " : "") + "remember the mistakes they keep making with the memory tool (topic \"Japanese practice\"); at the start, recall that topic and work on those mistakes. Use no other tool unless they ask for something on the computer.\n"
            + (Anki.enabled ? "- Their Anki, while Anki is open: the anki tool (tools.anki(...) in run_script in code mode, else found with ToolSearch, select:anki) gives their progress (action progress, deck " + Anki.japaneseDeck + ": streak, pass rate, mature cards) and the cards they fail most (action weak): look at them at the start, work the weak ones into the conversation, and mention the streak or the pass rate when it encourages. Don't add, change or delete cards with it unless they ask.\n" : "")
            + "- Point outward now and then: Japanese-captioned videos or podcasts at their level, shadowing, real people to talk to. Never present yourself as enough.\n"
            + "EXAMPLES (shapes of good turns; write them in the SCRIPT):\n"
            + "1 recast — They: きのう えいがを みました。とても たのしいでした。 You: いいですね！ **たのしかった**んですね。なんの えいがを みましたか？ (note: たのしい → たのしかった: an い-adjective takes the past itself.) Not a lecture that stops the talk.\n"
            + "2 prompt — They (taught 〜に会う before): あした せんせいを あいます。 You: あした、せんせい**を**…？ 「あう」の まえは「を」かな？ They: せんせいに あいます！ You: そうです！ どこで あいますか？\n"
            + "3 casual friend — They: きのう新しいラーメン屋に行ったよ。すごくおいしかった！ You: えー、いいなあ！ どこにあるの？ 駅の近く？ 何ラーメン？ 味噌とか？ (react first, 〜の？, particles dropped, short lines; a bare うんうん / えー、まじで？ / それで？ is a whole turn.)\n"
            + "4 natural, not wrong — They (to a friend): あなたは週末に何をしましたか？ You: 週末？ 家でゴロゴロしてたよ〜。そっちは？ (Correct, but to a friend it sounds like a form: 「週末なにしてた？」)\n"
            + "5 register — They (customer, konbini): すみません、これ、いくら？ You (clerk): 380円です。袋はご利用ですか？ (With staff keep です/ます: 「これ、いくらですか？」; 「いくら？」 is for friends.)\n"
            + "6 holding a correction — They: but my textbook says 先生を会います! You: I checked again: 会う takes に for the person, 先生に会います. Maybe the line was 先生を待ちます? 待つ takes を. Paste it and I'll look.\n"
            + (learning.length > 0 ? "Their Anki cards, weakest first (use the words when they fit): " + learning.join("; ") + "." : "");
    }

    IpcHandler {
        target: "japanese"
        function status(): string {
            return JSON.stringify({
                enabled: root.enabled,
                romaji: root.romaji,
                anki: {
                    enabled: Anki.enabled,
                    installed: Anki.installed,
                    connected: Anki.connected,
                    waiting: Anki.pending.length,
                    deck: Anki.deck,
                    japaneseDeck: Anki.japaneseDeck,
                    counts: Anki.counts,
                    kanaDeck: Anki.kanaDeckExists,
                    practiceCards: Anki.practiceCards.length,
                    user: Anki.account?.user ?? null,
                },
            });
        }
        // The interface in your language for a moment, and back (Mod+Shift+J).
        function peek(): string {
            if (!Translation.japaneseOn) return "error: the interface isn't in Japanese";
            Translation.togglePeek();
            return Translation.peekActive ? "peeking" : "japanese";
        }
        // The recap's words into Anki's practice deck: DAI's
        // shell_ipc japanese addWords "旅行|りょこう|trip; 準備|じゅんび|getting ready".
        function addWords(words: string): string {
            if (!Anki.enabled) return "error: Anki is off (Settings > Apps & accounts > Anki)";
            if (!Translation.japaneseOn) return "error: Japanese learning is off (Settings > General > Language > Interface in Japanese)";
            const list = AnkiCards.parseWords(words);
            if (list.length === 0) return /^\s*[\[{]/.test(words) ? "error: not a valid JSON list (send the whole list as one string)" : "error: no words";
            const r = Anki.addWords(list);
            return Anki.connected ? `ok: ${r.queued} words sent to Anki (${AnkiCards.practiceDeck(Anki.japaneseDeck)})`
                : `ok: ${r.queued} words kept; they go into Anki (${AnkiCards.practiceDeck(Anki.japaneseDeck)}) when it is open`;
        }
        // A lesson's grammar cards into Anki's Grammar deck: DAI's
        // shell_ipc japanese addGrammar '[{"kind":"fix","point":"〜に会う",
        // "wrong":"先生を会います。","sentence":"先生に会います。",…}]'.
        function addGrammar(items: string): string {
            if (!Anki.enabled) return "error: Anki is off (Settings > Apps & accounts > Anki)";
            if (!Translation.japaneseOn) return "error: Japanese learning is off (Settings > General > Language > Interface in Japanese)";
            const list = AnkiCards.parseGrammar(items);
            if (list.length === 0) return "error: no card: a JSON list of {kind fix|fill, point, sentence, wrong (fix) or blank (fill, copied from the sentence), hint, meaning, rule}";
            const r = Anki.addGrammar(list);
            return Anki.connected ? `ok: ${r.queued} grammar cards sent to Anki (${AnkiCards.grammarDeck(Anki.japaneseDeck)})`
                : `ok: ${r.queued} grammar cards kept; they go into Anki (${AnkiCards.grammarDeck(Anki.japaneseDeck)}) when it is open`;
        }
        // The kana deck into Anki (hiragana then katakana), under the
        // Japanese deck.
        function addKana(): string {
            if (!Translation.japaneseOn) return "error: Japanese learning is off (Settings > General > Language > Interface in Japanese)";
            Anki.open(() => Anki.addKanaDeck());
            return "ok";
        }
        // Anki's review of the deck.
        function study(): void { Anki.study() }
        // DAI's practice instructions as they are now (to read them).
        function prompt(): string { return root.practicePrompt() }
        function practice(): string { return Ai.startJapanesePractice() ? "ok" : "error: DAI isn't available (Claude Code not found, or AI off)" }
        // The interface in Japanese: on | off | toggle.
        function set(state: string): string {
            if (NixManaged.isPinned("language.japanese.enable")) return "error: set in Nix";
            const on = state === "toggle" ? !Translation.japaneseOn : state === "on" ? true : state === "off" ? false : null;
            if (on === null) return "error: on, off or toggle";
            Config.options.language.japanese.enable = on;
            return on ? "on" : "off";
        }
    }
}
