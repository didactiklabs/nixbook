.pragma library

// Reading the user's Anki decks (services/Anki.qml): what comes back from
// the shell's Anki client (nixbook-anki) as text, counts and searches, plain
// code so tests/japanese.sh runs it under node. The decks are the user's
// own: nothing here makes cards, and nothing decides when one comes back
// (the schedule is Anki's).

// The search for a deck and what is under it; "" = every deck.
function deckQuery(deck) {
    if (!deck) return "deck:*";
    return "\"deck:" + String(deck).replace(/\\/g, "\\\\").replace(/"/g, "\\\"") + "\"";
}

// The kana deck as notes for the client (addNotes), in teaching order.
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

// A card that is a kana to read (a kana deck's, or any like it).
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
