.pragma library

// Learning Japanese through Anki (services/Anki.qml): what is sent to and
// read from AnkiConnect, plain code so tests/japanese.sh runs it under node.
// The schedule is Anki's own; nothing here decides when a card comes back.

// The kana in the order they are taught, a row per string: "かka" pairs.
// Anki shows new cards in the order they were added, so this is the order
// they are learnt in: hiragana row by row, the voiced ones, the
// combinations, then katakana the same way.
var HIRAGANA_ROWS = [
    "あa いi うu えe おo", "かka きki くku けke こko", "さsa しshi すsu せse そso",
    "たta ちchi つtsu てte とto", "なna にni ぬnu ねne のno", "はha ひhi ふfu へhe ほho",
    "まma みmi むmu めme もmo", "やya ゆyu よyo", "らra りri るru れre ろro", "わwa をo んn",
    "がga ぎgi ぐgu げge ごgo", "ざza じji ずzu ぜze ぞzo", "だda ぢji づzu でde どdo",
    "ばba びbi ぶbu べbe ぼbo", "ぱpa ぴpi ぷpu ぺpe ぽpo",
    "きゃkya きゅkyu きょkyo しゃsha しゅshu しょsho ちゃcha ちゅchu ちょcho",
    "にゃnya にゅnyu にょnyo ひゃhya ひゅhyu ひょhyo みゃmya みゅmyu みょmyo",
    "りゃrya りゅryu りょryo ぎゃgya ぎゅgyu ぎょgyo じゃja じゅju じょjo",
    "びゃbya びゅbyu びょbyo ぴゃpya ぴゅpyu ぴょpyo っ(pause)"
];
var BASIC_ROWS = 10; // あ … ん
var KANA_NOTE = {
    "を": "typed wo", "ぢ": "typed di", "づ": "typed du",
    "っ": "small tsu: doubles the next sound, きって kitte",
    "ヲ": "typed wo", "ヂ": "typed di", "ヅ": "typed du",
    "ッ": "small tsu: doubles the next sound, ベッド beddo",
    "ー": "long vowel: the sound before lasts, ケーキ keeki"
};

function toKatakana(text) {
    var out = "";
    for (var i = 0; i < text.length; i++) {
        var c = text.charCodeAt(i);
        out += c >= 0x3041 && c <= 0x3096 ? String.fromCharCode(c + 0x60) : text.charAt(i);
    }
    return out;
}

// → [{ kana, romaji, note, script: "hiragana"|"katakana", basic }]
function kana() {
    var list = [];
    ["hiragana", "katakana"].forEach(function (script) {
        for (var r = 0; r < HIRAGANA_ROWS.length; r++) {
            var pairs = HIRAGANA_ROWS[r].split(" ");
            for (var p = 0; p < pairs.length; p++) {
                var m = /^([ぁ-ゖ]+)(.*)$/.exec(pairs[p]);
                var k = script === "katakana" ? toKatakana(m[1]) : m[1];
                list.push({ kana: k, romaji: m[2], note: KANA_NOTE[k] || "", script: script, basic: r < BASIC_ROWS });
            }
            if (script === "katakana" && r === BASIC_ROWS - 1)
                list.push({ kana: "ー", romaji: "(longer)", note: KANA_NOTE["ー"], script: script, basic: true });
        }
    });
    return list;
}

// The note types the shell adds cards with (created when missing).
var KANA_MODEL = "nixbook Kana";
var WORD_MODEL = "nixbook Japanese word";
var CSS = ".card { font-family: 'Noto Sans CJK JP', sans-serif; font-size: 24px; text-align: center; }\n"
    + ".big { font-size: 72px; }\n.note { font-size: 16px; opacity: 0.7; }";

function models() {
    return [
        {
            modelName: KANA_MODEL,
            inOrderFields: ["Kana", "Romaji", "Note"],
            css: CSS,
            cardTemplates: [{
                Name: "Read it",
                Front: "<div class=big>{{Kana}}</div>",
                Back: "{{FrontSide}}<hr id=answer>{{Romaji}}{{#Note}}<div class=note>{{Note}}</div>{{/Note}}"
            }]
        },
        {
            // nixbook-anki-words (scripts/anki-words.py) fills every field
            // and rewrites these templates as its own; this is the type made
            // where it isn't installed (DAI's text only).
            modelName: WORD_MODEL,
            inOrderFields: WORD_FIELDS,
            css: CSS,
            cardTemplates: [{
                Name: "Recognise",
                Front: "<div class=big>{{Word}}</div>{{#Sentence}}<div>{{Sentence}}</div>{{/Sentence}}",
                Back: "{{FrontSide}}<hr id=answer>{{Reading}}<div>{{Meaning}}</div>"
                    + "{{#Sentence Meaning}}<div class=note>{{Sentence Meaning}}</div>{{/Sentence Meaning}}"
                    + "{{#Mnemonic}}<div class=note>💡 {{Mnemonic}}</div>{{/Mnemonic}}"
                    + "{{#Kanji}}<div class=note>{{Kanji}}</div>{{/Kanji}}"
            }]
        },
        {
            // DAI's grammar cards; nixbook-anki-words fills furigana,
            // romaji and audio and rewrites these templates as its own.
            modelName: GRAMMAR_MODEL,
            inOrderFields: GRAMMAR_FIELDS,
            css: CSS,
            cardTemplates: [{
                Name: "Practise",
                Front: "<div class=note>{{Kind}} · {{Point}}</div><div>{{Prompt}}</div>{{#Hint}}<div class=note>{{Hint}}</div>{{/Hint}}",
                Back: "{{FrontSide}}<hr id=answer><div>{{Sentence}}</div><div>{{Meaning}}</div>"
                    + "{{#Rule}}<div class=note>📐 {{Rule}}</div>{{/Rule}}"
            }]
        }
    ];
}
// The grammar cards' fields: the same list as anki-words.py's
// GRAMMAR_FIELDS (tests/anki-words.sh compares them).
var GRAMMAR_MODEL = "nixbook Japanese grammar";
var GRAMMAR_FIELDS = ["Point", "Kind", "Prompt", "Prompt Furigana", "Hint", "Sentence", "Sentence Furigana", "Sentence Romaji",
    "Meaning", "Answer", "Rule", "Audio", "Credit", "Key"];
var GAP = "＿＿";
function grammarDeck(base) {
    return (base || "Japanese") + "::Grammar";
}

// What DAI's recap sends for grammar: a JSON list of {kind "fix"|"fill",
// point, sentence (right), wrong (fix: as the learner wrote it), blank
// (fill: the part taken out), answer, hint, meaning, rule}. Items that
// can't make a card are left out. → [{k, p, s, w, b, a, h, m, r}]
function parseGrammar(text) {
    var list = null;
    try {
        list = JSON.parse(String(text || "").trim());
    } catch (e) {
        return [];
    }
    if (list && !Array.isArray(list)) list = list.items || (list.kind ? [list] : null);
    if (!Array.isArray(list)) return [];
    var out = [], seen = {};
    for (var i = 0; i < list.length; i++) {
        var o = list[i] || {};
        var k = String(o.kind || "").trim().toLowerCase();
        var item = {
            k: k, p: clip(o.point, 80), s: clip(o.sentence, 200), w: clip(o.wrong, 200), b: clip(o.blank, 80),
            a: clip(o.answer, 80), h: clip(o.hint, 160), m: clip(o.meaning, 300), r: clip(o.rule, 300)
        };
        if (!item.s || (k !== "fix" && k !== "fill")) continue;
        if (k === "fix" && (!item.w || item.w === item.s)) continue;
        if (k === "fill" && (!item.b || item.s.indexOf(item.b) === -1)) continue;
        var key = k + ":" + item.s;
        if (seen[key]) continue;
        seen[key] = true;
        out.push(item);
    }
    return out.slice(0, 20);
}

// For nixbook-anki-words grammar.
function grammarEntry(g) {
    return { kind: g.k, point: g.p, sentence: g.s, wrong: g.w, blank: g.b, answer: g.a, hint: g.h, meaning: g.m, rule: g.r };
}

// A grammar note with DAI's text only (no helper: no furigana nor audio).
function grammarNote(g, base) {
    var fill = g.k === "fill";
    return {
        deckName: grammarDeck(base),
        modelName: GRAMMAR_MODEL,
        fields: {
            Point: escapeHtml(g.p), Kind: fill ? "Fill the gap" : "Fix it",
            Prompt: escapeHtml(fill ? g.s.replace(g.b, GAP) : g.w),
            Hint: escapeHtml(g.h || (fill ? g.m : "Fix the mistake")),
            Sentence: escapeHtml(g.s), Meaning: escapeHtml(g.m), Answer: escapeHtml(fill ? g.b : g.a),
            Rule: escapeHtml(g.r), Key: escapeHtml(g.k + ":" + g.s.replace(/\s+/g, ""))
        },
        options: { allowDuplicate: false, duplicateScope: "deck" },
        tags: ["nixbook", "dai-grammar"]
    };
}
// The word cards' fields: the same list as anki-words.py's FIELDS
// (tests/anki-words.sh compares them).
var WORD_FIELDS = ["Word", "Reading", "Meaning", "Romaji", "Furigana", "Pitch Accent", "Mnemonic", "Kanji",
    "Sentence", "Sentence Furigana", "Sentence Romaji", "Sentence Meaning",
    "Word Audio", "Sentence Audio", "Picture", "Credit"];

// The decks under the user's deck (language.japanese.ankiDeck).
function kanaDeck(base, script) {
    return (base || "Japanese") + "::Kana::" + (script === "katakana" ? "2 Katakana" : "1 Hiragana");
}
function practiceDeck(base) {
    return (base || "Japanese") + "::DAI practice";
}

// The search for a deck and what is under it; "" = every deck.
function deckQuery(deck) {
    if (!deck) return "deck:*";
    return "\"deck:" + String(deck).replace(/\\/g, "\\\\").replace(/"/g, "\\\"") + "\"";
}

// The kana deck as AnkiConnect notes, in teaching order.
function kanaNotes(base) {
    return kana().map(function (k) {
        return {
            deckName: kanaDeck(base, k.script),
            modelName: KANA_MODEL,
            fields: { Kana: k.kana, Romaji: k.romaji, Note: k.note },
            options: { allowDuplicate: false, duplicateScope: "deck" },
            tags: ["nixbook", "kana", k.script]
        };
    });
}

// What DAI's recap sends: a JSON list of {word, reading, meaning, mnemonic,
// kanji, sentence, sentenceMeaning, emoji}; the older
// "語|ご|language; 旅行|りょこう|travel" (reading and meaning optional) and
// "語 旅行" (words only) are read too.
// → [{ w, r, m, mn, k, s, sm, e }]
function clip(v, n) {
    return String(v === undefined || v === null ? "" : v).trim().slice(0, n);
}
function parseWords(text) {
    var s = String(text || "").trim();
    if (!s) return [];
    if (s.charAt(0) === "[" || s.charAt(0) === "{") {
        var list = null;
        try {
            list = JSON.parse(s);
        } catch (e) {
            list = null;
        }
        // One word alone ({"word": …}): a list's brackets lost on qs's
        // command line, or a caller sending one word.
        if (list && !Array.isArray(list)) list = list.words || (list.word ? [list] : null);
        if (Array.isArray(list)) {
            var outJ = [], seenJ = {};
            for (var j = 0; j < list.length; j++) {
                var o = list[j] || {};
                var w = clip(o.word, 80);
                if (!w || seenJ[w]) continue;
                seenJ[w] = true;
                var entry = {
                    w: w, r: clip(o.reading, 80), m: clip(o.meaning, 200), mn: clip(o.mnemonic, 400),
                    k: clip(o.kanji, 400), s: clip(o.sentence, 200), sm: clip(o.sentenceMeaning, 300), e: clip(o.emoji, 16)
                };
                var st = kanjiStories(o.stories);
                if (st) entry.st = st;
                outJ.push(entry);
            }
            return outJ.slice(0, 50);
        }
        // Text that starts like JSON but isn't (cut short, a piece of
        // it): never read as words, or each "field":"value" becomes a card.
        return [];
    }
    var parts = /[;\n|]/.test(s) ? s.split(/[;\n]+/) : s.split(/[\s,、]+/);
    var out = [], seen = {};
    for (var i = 0; i < parts.length; i++) {
        var f = parts[i].split("|").map(function (x) { return x.trim(); });
        if (!f[0] || seen[f[0]]) continue;
        seen[f[0]] = true;
        out.push({ w: f[0].slice(0, 80), r: (f[1] || "").slice(0, 80), m: (f[2] || "").slice(0, 200) });
    }
    return out.slice(0, 50);
}

function escapeHtml(t) {
    return String(t).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
}

function wordNote(word, base) {
    return {
        deckName: practiceDeck(base),
        modelName: WORD_MODEL,
        fields: {
            Word: escapeHtml(word.w), Reading: escapeHtml(word.r), Meaning: escapeHtml(word.m),
            Furigana: escapeHtml(word.w), Mnemonic: escapeHtml(word.mn || ""), Kanji: escapeHtml(word.k || ""),
            Sentence: escapeHtml(word.s || ""), "Sentence Meaning": escapeHtml(word.sm || "")
        },
        options: { allowDuplicate: false, duplicateScope: "deck" },
        tags: ["nixbook", "dai-practice"]
    };
}
// The same word for nixbook-anki-words (its JSON input).
// DAI's story for each kanji of a word ({"休": "a person leaning on a
// tree"}): one kanji per key, a short line each; null when none.
function kanjiStories(o) {
    if (!o || typeof o !== "object" || Array.isArray(o)) return null;
    var out = {}, any = false;
    for (var key in o) {
        if (!Object.prototype.hasOwnProperty.call(o, key)) continue;
        if (!/^[\u3400-\u9fff\uf900-\ufaff]$/.test(key)) continue;
        var v = clip(o[key], 300);
        if (!v) continue;
        out[key] = v;
        any = true;
    }
    return any ? out : null;
}

// The stories of a batch of words, for the Kanji deck (the add-on's
// nixbookJapaneseSync).
function storiesOf(words) {
    var out = {};
    for (var i = 0; i < (words || []).length; i++) {
        var st = (words[i] || {}).st;
        if (!st) continue;
        for (var key in st)
            if (Object.prototype.hasOwnProperty.call(st, key) && !out[key]) out[key] = st[key];
    }
    return out;
}

function wordEntry(word) {
    return {
        word: word.w, reading: word.r || "", meaning: word.m || "", mnemonic: word.mn || "", kanji: word.k || "",
        sentence: word.s || "", sentenceMeaning: word.sm || "", emoji: word.e || ""
    };
}

// A field as plain text, whatever the deck is about: no HTML, no
// [sound:…]; Anki's furigana (漢字[かんじ]: kana in brackets right after a
// word with kanji) written 漢字(かんじ), any other brackets left as they
// are (array[i], [1]).
function cleanField(html) {
    var t = String(html || "");
    t = t.replace(/\[sound:[^\]]*\]/g, " ");
    t = t.replace(/<br\s*\/?>|<\/div>|<\/p>|<\/li>/gi, " ");
    t = t.replace(/<(style|script)[^>]*>[\s\S]*?<\/\1>/gi, " ");
    t = t.replace(/<[^>]*>/g, "");
    t = t.replace(/&nbsp;/g, " ").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"")
        .replace(/&#39;|&apos;/g, "'").replace(/&amp;/g, "&");
    t = t.replace(/ ?([^\s\[\]]*[\u3400-\u9fff\uf900-\ufaff々][^\s\[\]]*)\[([\u3040-\u30ffー]+)\]/g, function (m, base, reading) {
        return base + "(" + reading + ")";
    });
    return t.replace(/\s+/g, " ").trim();
}

// Cloze deletions ({{c1::answer::hint}}): the question hides them ([…] or
// [hint]), the answer lists them.
var CLOZE = /\{\{c\d+::([\s\S]*?)(?:::([\s\S]*?))?\}\}/g;
function clozeQuestion(t) {
    return t.replace(CLOZE, function (m, answer, hint) { return "[" + (hint || "…") + "]"; });
}
function clozeAnswers(t) {
    var out = [], m;
    CLOZE.lastIndex = 0;
    while ((m = CLOZE.exec(t)) !== null) out.push(m[1]);
    return out;
}

// A card from cardsInfo as { id, front, back, interval }: its note's fields
// in their order, the first as the front (a cloze note: the text with its
// deletions hidden, and the answers first on the back).
function cardText(info) {
    var fields = info && info.fields ? info.fields : {};
    var list = Object.keys(fields).map(function (k) { return fields[k]; })
        .sort(function (a, b) { return (a.order || 0) - (b.order || 0); });
    var first = list[0] ? String(list[0].value || "") : "";
    var answers = clozeAnswers(first).map(cleanField).filter(function (x) { return x; });
    var front = cleanField(answers.length ? clozeQuestion(first) : first);
    var back = answers.concat(list.slice(1).map(function (f) { return cleanField(f.value); }))
        .filter(function (x) { return x; }).join(" · ");
    return { id: info.cardId, front: front.slice(0, 80), back: back.slice(0, 120), interval: Number(info.interval) || 0 };
}

// A card that is a kana to read (the kana deck's, or any like it).
function isKanaCard(card) {
    return /^[ぁ-ゖァ-ヺー]{1,2}$/.test(card.front);
}

// The cards to practise with: weakest first (shortest interval), at most
// count, empty fronts left out.
function practiceCards(infos, count) {
    var cards = (infos || []).map(cardText).filter(function (c) { return c.front; });
    cards.sort(function (a, b) { return a.interval - b.interval; });
    return cards.slice(0, count);
}

// getDeckStats → { new, learn, review } for a deck (its subdecks
// included); "" sums the top-level decks.
function deckCounts(stats, deck) {
    var out = { "new": 0, learn: 0, review: 0, found: false };
    for (var id in stats) {
        var d = stats[id];
        var top = d.name.indexOf("::") < 0;
        if (deck ? d.name === deck : top) {
            out["new"] += d.new_count || 0;
            out.learn += d.learn_count || 0;
            out.review += d.review_count || 0;
            out.found = true;
        }
    }
    return out;
}

// The decks to ask getDeckStats for.
function statsDecks(names, deck) {
    if (deck) return names.indexOf(deck) >= 0 ? [deck] : [];
    return names.filter(function (n) { return n.indexOf("::") < 0; });
}

// The card the lock screen shows: one of the practice cards, another each
// hour.
function lockCard(cards, now) {
    if (!cards || cards.length === 0) return null;
    return cards[Math.floor(now / 3600000) % cards.length];
}


// Where the learner is in reading, from what their Anki says they know
// (Anki.reading, the add-on's nixbookJapaneseStatus):
//   romaji: the basic hiragana aren't all known yet: DAI writes romaji
//           first;
//   kana:   hiragana known, not yet all the basic katakana;
//   kanji:  both known: kanji they know written as kanji, the others in
//           kana.
// "" when Anki said nothing (no add-on, never open).
var BASIC_HIRAGANA = "あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわをん";
function toKatakanaChar(c) {
    var code = c.charCodeAt(0);
    return code >= 0x3041 && code <= 0x3096 ? String.fromCharCode(code + 0x60) : c;
}
function readingStage(reading) {
    if (!reading || !reading.kana || !Array.isArray(reading.kana.known) || !(reading.kana.cards > 0))
        return { stage: "", hiragana: 0, katakana: 0, knownKana: [], learningKana: [], knownKanji: [] };
    var known = {};
    for (var i = 0; i < reading.kana.known.length; i++) known[reading.kana.known[i]] = true;
    var h = 0, k = 0;
    for (var j = 0; j < BASIC_HIRAGANA.length; j++) {
        var c = BASIC_HIRAGANA.charAt(j);
        if (known[c]) h++;
        if (known[toKatakanaChar(c)]) k++;
    }
    var total = BASIC_HIRAGANA.length;
    var kanji = (reading.kanji && Array.isArray(reading.kanji.known)) ? reading.kanji.known : [];
    return {
        stage: h < total ? "romaji" : k < total ? "kana" : "kanji",
        hiragana: h, katakana: k, total: total,
        knownKana: reading.kana.known.slice(),
        learningKana: Array.isArray(reading.kana.learning) ? reading.kana.learning.slice() : [],
        knownKanji: kanji.slice()
    };
}
