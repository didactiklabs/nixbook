.pragma library

// The word widget's spaced repetition (services/JapaneseWords.qml), plain
// code so tests/japanese.sh runs it under node. A Leitner schedule: a word
// you know waits longer each time (box 1 → 1 day, 2 → 3 days … 7 → 180),
// one you missed comes back 10 minutes later in box 1. New words come in the
// deck's learning order, newPerDay a day at most.
//
// state = { version: 1, day: "YYYY-MM-DD", newToday: N, current: id,
//           cards: { id: { b: box, due: ms, ok: N, again: N, seen: ms } },
//           queue: [id…] }  (words met in DAI's practice: introduced first)
// deck  = [{ id, w, r, ro, m, p, f, u }]  (assets/japanese/words.json)

var INTERVALS = [0, 1, 3, 7, 16, 35, 90, 180];
var AGAIN_MS = 10 * 60 * 1000;
var DAY_MS = 24 * 60 * 60 * 1000;
var QUEUE_MAX = 50;

function dayKey(ms) {
    var d = new Date(ms);
    var m = d.getMonth() + 1, day = d.getDate();
    return d.getFullYear() + "-" + (m < 10 ? "0" : "") + m + "-" + (day < 10 ? "0" : "") + day;
}

function startOfDay(ms) {
    var d = new Date(ms);
    d.setHours(0, 0, 0, 0);
    return d.getTime();
}

// The order new words come in: how often a word is written (f, its rank in
// wordfreq) brought forward by how often it is in the shell's own menus (u),
// so the words you see every day come early (表示, 設定, 保存…).
function learningOrder(deck) {
    var order = [];
    for (var i = 0; i < deck.length; i++) order.push(i);
    order.sort(function (a, b) {
        var ka = deck[a].f / (1 + (deck[a].u || 0)), kb = deck[b].f / (1 + (deck[b].u || 0));
        return ka - kb || deck[a].f - deck[b].f;
    });
    return order;
}

function fresh() {
    return { version: 1, day: "", newToday: 0, current: "", cards: {}, queue: [] };
}

// A state read from disk, made whole (a missing or older file).
function normalize(state) {
    var s = fresh();
    if (!state || typeof state !== "object") return s;
    s.day = typeof state.day === "string" ? state.day : "";
    s.newToday = Number(state.newToday) || 0;
    s.current = typeof state.current === "string" ? state.current : "";
    if (Array.isArray(state.queue))
        s.queue = state.queue.filter(function (id) { return typeof id === "string"; }).slice(0, QUEUE_MAX);
    var cards = state.cards && typeof state.cards === "object" ? state.cards : {};
    for (var id in cards) {
        var c = cards[id];
        if (!c || typeof c !== "object") continue;
        s.cards[id] = {
            b: Math.max(0, Math.min(INTERVALS.length - 1, Number(c.b) || 0)),
            due: Number(c.due) || 0,
            ok: Number(c.ok) || 0,
            again: Number(c.again) || 0,
            seen: Number(c.seen) || 0
        };
    }
    return s;
}

// A new day resets the new-word count.
function rollDay(state, now) {
    var today = dayKey(now);
    if (state.day !== today) {
        state.day = today;
        state.newToday = 0;
    }
    return state;
}

// The word to show: the current one while it is still due (a restart shows
// the same word), else the review due longest, else the next new word while
// today's new words aren't all used. → { id, kind: "review"|"new"|"none" }.
function pick(deck, order, state, now, newPerDay) {
    rollDay(state, now);
    var byId = {};
    for (var i = 0; i < deck.length; i++) byId[deck[i].id] = true;
    var cur = state.current && byId[state.current] ? state.cards[state.current] : null;
    if (state.current && byId[state.current] && (!cur || cur.due <= now))
        return { id: state.current, kind: cur ? "review" : "new" };
    var best = null;
    for (var id in state.cards) {
        var c = state.cards[id];
        if (!byId[id] || c.due > now) continue;
        if (!best || c.due < state.cards[best].due || (c.due === state.cards[best].due && c.b < state.cards[best].b)) best = id;
    }
    if (best) return { id: best, kind: "review" };
    if (state.newToday < newPerDay) {
        // Words DAI used in a practice conversation come before the deck's.
        for (var q = 0; q < state.queue.length; q++) {
            if (byId[state.queue[q]] && !state.cards[state.queue[q]]) return { id: state.queue[q], kind: "new" };
        }
        for (var j = 0; j < order.length; j++) {
            var w = deck[order[j]];
            if (!state.cards[w.id]) return { id: w.id, kind: "new" };
        }
    }
    return { id: "", kind: "none" };
}

// The answer for a word: known moves it a box up, missed back to box 1.
function grade(state, id, known, now) {
    rollDay(state, now);
    var c = state.cards[id];
    if (!c) {
        c = state.cards[id] = { b: 0, due: 0, ok: 0, again: 0, seen: 0 };
        state.newToday += 1;
    }
    c.seen = now;
    if (known) {
        c.b = Math.min(INTERVALS.length - 1, c.b + 1);
        c.ok += 1;
        c.due = startOfDay(now) + INTERVALS[c.b] * DAY_MS;
    } else {
        c.b = 1;
        c.again += 1;
        c.due = now + AGAIN_MS;
    }
    if (state.current === id) state.current = "";
    state.queue = state.queue.filter(function (q) { return q !== id; });
    return state;
}

// Words met in practice (by how they are written or read), queued to be
// introduced next; ones already learning or unknown to the deck are left
// out. → { added: [word…], known: [word…], missing: [word…] }
function enqueue(deck, state, words) {
    var byForm = {};
    for (var i = 0; i < deck.length; i++) {
        if (!byForm[deck[i].w]) byForm[deck[i].w] = deck[i];
        if (!byForm[deck[i].r]) byForm[deck[i].r] = deck[i];
    }
    var out = { added: [], known: [], missing: [] };
    for (var j = 0; j < words.length; j++) {
        var form = String(words[j]).trim();
        if (!form) continue;
        var w = byForm[form];
        if (!w) { out.missing.push(form); continue; }
        if (state.cards[w.id] || state.queue.indexOf(w.id) >= 0) { out.known.push(form); continue; }
        state.queue.push(w.id);
        out.added.push(w.w);
    }
    if (state.queue.length > QUEUE_MAX) state.queue = state.queue.slice(state.queue.length - QUEUE_MAX);
    return out;
}

// The time until the next word is due (ms), for a timer; -1: none waits.
function nextDue(state, now) {
    var best = -1;
    for (var id in state.cards) {
        var d = state.cards[id].due - now;
        if (d > 0 && (best < 0 || d < best)) best = d;
    }
    return best;
}

function stats(state, now) {
    var learning = 0, known = 0, due = 0;
    for (var id in state.cards) {
        var c = state.cards[id];
        if (c.b >= 4) known++; else learning++;
        if (c.due <= now) due++;
    }
    return { learning: learning, known: known, due: due };
}

// The words to practise with: the ones being learnt, most recently seen
// first (box 1–5), then the ones known.
function practiceWords(deck, state, count) {
    var byId = {};
    for (var i = 0; i < deck.length; i++) byId[deck[i].id] = deck[i];
    var ids = Object.keys(state.cards).filter(function (id) { return byId[id]; });
    ids.sort(function (a, b) {
        var ca = state.cards[a], cb = state.cards[b];
        var la = ca.b >= 6 ? 1 : 0, lb = cb.b >= 6 ? 1 : 0;
        return la - lb || cb.seen - ca.seen;
    });
    return ids.slice(0, count).map(function (id) { return byId[id]; });
}

// How a word is written at an interface level (language.japanese.level):
// { main, ruby, sub } — main large, ruby above it (furigana), sub under it.
function display(word, level) {
    var hasKanji = /[㐀-鿿々]/.test(word.w);
    switch (level) {
    case 1: return { main: word.ro, ruby: "", sub: word.r };
    case 2: return { main: word.r, ruby: "", sub: word.ro };
    case 3: return { main: word.w, ruby: hasKanji ? word.r : "", sub: word.ro };
    case 4: return { main: word.w, ruby: "", sub: "" };
    default: return { main: word.w, ruby: hasKanji ? word.r : "", sub: word.ro };
    }
}

// The word as said in a practice prompt, at the user's level.
function practiceForm(word, level) {
    if (level <= 1) return word.ro + " (" + word.m + ")";
    if (level === 2) return word.r + " (" + word.m + ")";
    var hasKanji = /[㐀-鿿々]/.test(word.w);
    return (hasKanji ? word.w + "(" + word.r + ")" : word.w) + " (" + word.m + ")";
}
