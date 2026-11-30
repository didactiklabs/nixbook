pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.functions

/**
 * Learning Japanese: the interface's level (Translation.japaneseLevel), DAI's
 * practice (Ai.startJapanesePractice: practicePrompt), and the flashcards,
 * which are Anki's (services/Anki.qml: the Anki desktop widget, the kana
 * deck, the recap's words, the lock screen's card).
 *
 * IPC `japanese`: status | practice | level [0-4] | peek | prompt |
 * addWords "語|ご|language; …" (the recap's words, into Anki) | addKana |
 * study.
 */
Singleton {
    id: root

    // The interface's level: 1 romaji, 2 kana, 3 kanji with furigana, 4 kanji.
    readonly property int level: Math.max(0, Math.min(4, Config.options?.language?.japanese?.level ?? 0))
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
    function practicePrompt() {
        const lvl = Math.max(1, root.level);
        const code = (Translation.baseLanguageCode.split(/[_.@-]/)[0] || "en").toLowerCase();
        const lang = root.languageNames[code] ?? "English";
        // Their Anki cards (front — back), weakest first; the kana ones apart.
        const cards = Anki.enabled ? Anki.practiceCards : [];
        const form = c => c.back ? `${c.front} — ${c.back}` : c.front;
        const kana = cards.filter(c => AnkiCards.isKanaCard(c)).slice(0, 24);
        const words = cards.filter(c => !AnkiCards.isKanaCard(c));
        const learning = words.map(form);
        const targets = words.slice(0, 5).map(form);
        const script = [
            "",
            "SCRIPT: romaji only (as typed with Mozc: kyou, tsuuchi, konnichiwa), never kana or kanji (but for the kana warm-up below); keep a " + lang + " gloss after each sentence while they are new to it.",
            "SCRIPT: kana only (hiragana, katakana for loanwords), no kanji, spaces between words; the romaji under a sentence only when it has a new word or they are stuck.",
            "SCRIPT: kanji and kana, the reading in brackets after each word with kanji they haven't learnt, 準備(じゅんび); no romaji. Give readings carefully: when unsure of one, say so.",
            "SCRIPT: Japanese as it is written, no readings or romaji unless they ask.",
        ][lvl];
        const warmUp = kana.length > 0 && lvl <= 2
            ? "- KANA WARM-UP: they are learning to read kana in Anki; the ones they have met: " + kana.map(c => c.front).join(" ") + ". Open each session with a short warm-up: three to five of these kana, or a short word written only with them, to read out in romaji. Say which they got, give the right reading for the others, then go on in the SCRIPT. Never put a kana they haven't met in it.\n"
            : (lvl === 1 ? "- They can't read kana yet: never write any.\n" : "");
        const stage = lvl <= 2
            ? "STAGE (beginner, about A1/N5): one or two short sentences, the most common words; です/ます by default, and now and then the casual twin of a line (\"friends say: …\"); set phrases like そうですね, いいですね, へえ. Feedback mostly as marked recasts, explanations in " + lang + ". Tasks: greetings, likes, what they did yesterday, ordering with set phrases."
            : lvl === 3
            ? "STAGE (upper beginner, about A2/N4): short sentences; friend conversations in plain form, with one or two casual features per session glossed once (〜てる, 〜ちゃう, じゃん, って); polite for shop, station or work scenes. Prompts for forms they've met (て-form, particles with their verbs, adjective past), recasts for the rest. Tasks: plans, retelling the weekend, shop and station role-plays in both registers."
            : "STAGE (intermediate, B1+/N3+): natural length and full casual style with friends: contractions, ね/よ/よね/かな, 〜の？/〜んだ, softened 〜けど…, dropped subjects and particles, varied backchannels (うんうん, えー, まじで？, それで？). Role language and rough or gendered forms (ぞ, ぜ, おまえ, わよ) are explained, never your default. Prompts and clarification requests first; は/が from their own sentences; register and naturalness notes. Tasks: opinions with reasons, refusals and complaints, LINE-style threads, keigo situations when they ask.";
        return "JAPANESE PRACTICE. You are the user's Japanese conversation partner: they want to talk the way people really talk, not only textbook Japanese. They learn Japanese through their desktop (level " + lvl + " of 4) and Anki flashcards; you are the conversation. Explain in " + lang + " (they may write in " + (lang === "English" ? "English" : lang + ", English") + ", romaji, kana or kanji: understand all of it).\n"
            + script + "\n" + stage + "\n"
            + "HOW YOU TEACH:\n"
            + warmUp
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
            + "- Session: a little small talk, then one task or role-play, then when they say \"recap\" (or after about ten exchanges) a recap: two or three corrections, the new words, one naturalness tip. At the recap, " + (Anki.enabled ? "put the new words in their Anki deck with the shell_ipc tool (target japanese, function addWords, args: one string, the words separated by \";\", each word|reading in kana|short meaning in " + lang + ", like 旅行|りょこう|trip), and " : "") + "remember the mistakes they keep making with the memory tool (topic \"Japanese practice\"); at the start, recall that topic and work on those mistakes. Use no other tool unless they ask for something on the computer.\n"
            + "- Point outward now and then: Japanese-captioned videos or podcasts at their level, shadowing, real people to talk to. Never present yourself as enough.\n"
            + "EXAMPLES (shapes of good turns; write at their script level):\n"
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
                level: root.level,
                anki: {
                    enabled: Anki.enabled,
                    installed: Anki.installed,
                    connected: Anki.connected,
                    deck: Anki.deck,
                    japaneseDeck: Anki.japaneseDeck,
                    counts: Anki.counts,
                    kanaDeck: Anki.kanaDeckExists,
                    practiceCards: Anki.practiceCards.length,
                    waiting: Anki.pending.length,
                },
            });
        }
        // The interface in your language for a moment, and back (Mod+Shift+J).
        function peek(): string {
            if (Translation.japaneseLevel === 0) return "error: not learning Japanese (level 0)";
            Translation.togglePeek();
            return Translation.peekActive ? "peeking" : "japanese";
        }
        // The recap's words into Anki's practice deck: DAI's
        // shell_ipc japanese addWords "旅行|りょこう|trip; 準備|じゅんび|getting ready".
        function addWords(words: string): string {
            if (!Anki.enabled) return "error: Anki is off (Settings > Apps & accounts > Anki)";
            const list = AnkiCards.parseWords(words);
            if (list.length === 0) return "error: no words";
            const r = Anki.addWords(list);
            return Anki.connected ? `ok: ${r.queued} words sent to Anki (${AnkiCards.practiceDeck(Anki.japaneseDeck)})`
                : `ok: ${r.queued} words kept; they go into Anki (${AnkiCards.practiceDeck(Anki.japaneseDeck)}) when it is open`;
        }
        // The kana deck into Anki (hiragana then katakana), under the
        // Japanese deck.
        function addKana(): void { Anki.open(() => Anki.addKanaDeck()) }
        // Anki's review of the deck.
        function study(): void { Anki.study() }
        // DAI's practice instructions as they are now (to read them).
        function prompt(): string { return root.practicePrompt() }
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
