// The word widget's spaced repetition (src/modules/common/functions/
// japanese_srs.js) under node: the learning order (menu words early), the
// schedule (a known word waits longer each time, a missed one comes back in
// 10 minutes), new words per day, the same word after a restart, and how a
// word is written at each level. Run by japanese.sh.
"use strict";
const fs = require("fs");
const path = require("path");

const src = fs
  .readFileSync(
    path.join(__dirname, "../src/modules/common/functions/japanese_srs.js"),
    "utf8",
  )
  .replace(/^\.pragma library/m, "");
const s = new Function(
  src +
    "\nreturn { INTERVALS, learningOrder, normalize, pick, grade, nextDue, stats, practiceWords, display, practiceForm, dayKey, enqueue }",
)();

let failed = 0,
  passed = 0;
function check(name, ok, detail) {
  if (ok) passed++;
  else {
    failed++;
    console.error(
      `FAIL - ${name}${detail !== undefined ? `\n       ${JSON.stringify(detail)}` : ""}`,
    );
  }
}

const deck = [
  {
    id: "1",
    w: "する",
    r: "する",
    ro: "suru",
    m: "to do",
    p: "verb",
    f: 2,
    u: 0,
  },
  {
    id: "2",
    w: "設定",
    r: "せってい",
    ro: "settei",
    m: "settings",
    p: "noun",
    f: 500,
    u: 100,
  },
  {
    id: "3",
    w: "今日",
    r: "きょう",
    ro: "kyou",
    m: "today",
    p: "noun",
    f: 40,
    u: 0,
  },
  {
    id: "4",
    w: "壁紙",
    r: "かべがみ",
    ro: "kabegami",
    m: "wallpaper",
    p: "noun",
    f: 9000,
    u: 40,
  },
  {
    id: "5",
    w: "猫",
    r: "ねこ",
    ro: "neko",
    m: "cat",
    p: "noun",
    f: 800,
    u: 0,
  },
];
const order = s.learningOrder(deck);
const ids = order.map((i) => deck[i].id);
check(
  "menu words come early (設定 before 今日)",
  ids.indexOf("2") < ids.indexOf("3"),
  ids,
);
check("a frequent word stays early (する first)", ids[0] === "1", ids);

const t0 = new Date(2026, 10, 29, 9, 0, 0).getTime();
const DAY = 86400000;
let st = s.normalize(null);
let p = s.pick(deck, order, st, t0, 2);
check("first pick is a new word", p.kind === "new" && p.id === ids[0], p);

// The same word until it is answered (a restart reads `current`).
st.current = p.id;
let again = s.pick(
  deck,
  order,
  s.normalize(JSON.parse(JSON.stringify(st))),
  t0 + 1000,
  2,
);
check("the same word after a restart", again.id === p.id, again);

s.grade(st, p.id, true, t0);
check(
  "known: box 1, due tomorrow",
  st.cards[p.id].b === 1 &&
    st.cards[p.id].due === new Date(2026, 10, 30).getTime(),
  st.cards[p.id],
);
check("one new word today", st.newToday === 1);

let p2 = s.pick(deck, order, st, t0 + 1000, 2);
check("then the next new word", p2.kind === "new" && p2.id === ids[1], p2);
s.grade(st, p2.id, false, t0 + 1000);
check(
  "missed: back in 10 minutes",
  st.cards[p2.id].due === t0 + 1000 + 600000 && st.cards[p2.id].b === 1,
);

let p3 = s.pick(deck, order, st, t0 + 2000, 2);
check("new words stop at newPerDay", p3.kind === "none", p3);
let p4 = s.pick(deck, order, st, t0 + 1000 + 600001, 2);
check(
  "the missed word comes back",
  p4.kind === "review" && p4.id === p2.id,
  p4,
);

// The next day: reviews first, then new words again.
const t1 = t0 + DAY;
let p5 = s.pick(deck, order, st, t1, 2);
check("next day: a review first", p5.kind === "review", p5);
check(
  "next day: the new-word count reset",
  st.newToday === 0 && st.day === s.dayKey(t1),
);

// A word known again and again waits longer each time.
let st2 = s.normalize(null);
let due = [];
let t = t0;
for (let i = 0; i < 4; i++) {
  s.grade(st2, "5", true, t);
  due.push(
    Math.round(
      (st2.cards["5"].due -
        new Date(new Date(t).setHours(0, 0, 0, 0)).getTime()) /
        DAY,
    ),
  );
  t = st2.cards["5"].due + 3600000;
}
check(
  "intervals grow 1, 3, 7, 16 days",
  JSON.stringify(due) === "[1,3,7,16]",
  due,
);
check(
  "four times known: counted as known",
  s.stats(st2, t).known === 1 && s.stats(st2, t).learning === 0,
);
check("nextDue is in the future", s.nextDue(st2, t0) > 0);

// A broken state file comes back whole.
const n = s.normalize({ cards: { x: { b: 99, due: "a" } }, newToday: "2" });
check(
  "normalize clamps and fills",
  n.cards.x.b === s.INTERVALS.length - 1 &&
    n.cards.x.due === 0 &&
    n.newToday === 2,
  n,
);

// Writing at each level.
const w = deck[1];
const d = [0, 1, 2, 3, 4].map((l) => s.display(w, l));
check(
  "level 1: romaji, kana under",
  d[1].main === "settei" && d[1].sub === "せってい",
);
check(
  "level 2: kana, romaji under",
  d[2].main === "せってい" && d[2].sub === "settei",
);
check(
  "level 3: kanji with furigana",
  d[3].main === "設定" && d[3].ruby === "せってい",
);
check(
  "level 4: kanji alone",
  d[4].main === "設定" && d[4].ruby === "" && d[4].sub === "",
);
check("a kana word has no furigana", s.display(deck[0], 3).ruby === "");
check(
  "practice form at level 3",
  s.practiceForm(w, 3) === "設定(せってい) (settings)",
  s.practiceForm(w, 3),
);
check("practice form at level 1", s.practiceForm(w, 1) === "settei (settings)");

const pw = s.practiceWords(deck, st, 10);
check(
  "practice words are the ones seen",
  pw.length === 2 && pw.every((x) => st.cards[x.id]),
  pw,
);

// Words met in DAI's practice come before the deck's next ones.
let st3 = s.normalize(null);
const q = s.enqueue(deck, st3, ["ねこ", "設定", "存在しない", ""]);
check(
  "enqueue finds by reading or writing",
  JSON.stringify(q.added) === JSON.stringify(["猫", "設定"]) &&
    q.missing[0] === "存在しない",
  q,
);
check(
  "a queued word is picked first",
  s.pick(deck, order, st3, t0, 5).id === "5",
);
s.grade(st3, "5", true, t0);
check(
  "answered: out of the queue",
  st3.queue.indexOf("5") < 0 && st3.queue.indexOf("2") >= 0,
);
const q2 = s.enqueue(deck, st3, ["猫"]);
check(
  "a word already learning isn't queued again",
  q2.known[0] === "猫" && q2.added.length === 0,
  q2,
);
check(
  "the queue survives a reload",
  s.normalize(JSON.parse(JSON.stringify(st3))).queue.join() ===
    st3.queue.join(),
);

console.log(`${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
