// Learning Japanese through Anki (src/modules/common/functions/
// anki_cards.js) under node: the kana deck in teaching order, the recap's
// words, a card's fields as plain text, today's counts and the deck
// searches. Run by japanese.sh.
"use strict";
const fs = require("fs");
const path = require("path");

const src = fs
  .readFileSync(
    path.join(__dirname, "../src/modules/common/functions/anki_cards.js"),
    "utf8",
  )
  .replace(/^\.pragma library/m, "");
const a = new Function(
  src +
    "\nreturn { kana, kanaNotes, kanaDeck, practiceDeck, deckQuery, parseWords, wordNote, wordEntry, WORD_FIELDS, cleanField, practiceCards, isKanaCard, deckCounts, statsDecks, lockCard, models, KANA_MODEL, WORD_MODEL }",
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

// The kana deck.
const k = a.kana();
const hira = k.filter((x) => x.script === "hiragana");
const kata = k.filter((x) => x.script === "katakana");
check(
  "105 hiragana, 106 katakana (ー too)",
  hira.length === 105 && kata.length === 106,
  [hira.length, kata.length],
);
check("46 basic hiragana", hira.filter((x) => x.basic).length === 46);
check(
  "taught in order: あ first, then the あ row, hiragana before katakana",
  k[0].kana === "あ" &&
    k[4].kana === "お" &&
    k[5].kana === "か" &&
    k.findIndex((x) => x.script === "katakana") === 105,
);
check(
  "katakana from hiragana",
  kata.some((x) => x.kana === "シャ" && x.romaji === "sha") &&
    kata.some((x) => x.kana === "ン" && x.basic),
);
check(
  "を is said o, typed wo",
  hira.find((x) => x.kana === "を").romaji === "o" &&
    /wo/.test(hira.find((x) => x.kana === "を").note),
);
check(
  "Hepburn romaji",
  ["し=shi", "ち=chi", "つ=tsu", "ふ=fu", "じゃ=ja"].every((p) => {
    const [kk, r] = p.split("=");
    return hira.find((x) => x.kana === kk).romaji === r;
  }),
);
const notes = a.kanaNotes("Japanese");
check(
  "kana notes: their decks under the user's, hiragana sorted first",
  notes[0].deckName === "Japanese::Kana::1 Hiragana" &&
    notes[notes.length - 1].deckName === "Japanese::Kana::2 Katakana" &&
    notes[0].modelName === a.KANA_MODEL &&
    notes[0].fields.Kana === "あ" &&
    notes[0].options.allowDuplicate === false,
  notes[0],
);
check(
  "the note types name the fields the notes use",
  a
    .models()
    .find((m) => m.modelName === a.KANA_MODEL)
    .inOrderFields.join() === Object.keys(notes[0].fields).join() &&
    a
      .models()
      .find((m) => m.modelName === a.WORD_MODEL)
      .inOrderFields.join() === a.WORD_FIELDS.join() &&
    a.WORD_FIELDS.slice(0, 3).join() === "Word,Reading,Meaning",
);

// The recap's words as JSON (DAI's recap now).
const wj = a.parseWords(
  JSON.stringify([
    {
      word: "旅行",
      reading: "りょこう",
      meaning: "trip",
      mnemonic: "a ryokan on a trip",
      kanji: "旅 journey + 行 go",
      sentence: "来月、旅行に行きます。",
      sentenceMeaning: "I'm going on a trip next month.",
      emoji: "✈️",
    },
    { word: "旅行", reading: "x" },
    { word: "" },
    { word: "猫" },
  ]),
);
check(
  "a JSON list: every field, duplicates and empty words once",
  wj.length === 2 &&
    wj[0].mn === "a ryokan on a trip" &&
    wj[0].k === "旅 journey + 行 go" &&
    wj[0].s === "来月、旅行に行きます。" &&
    wj[0].e === "✈️" &&
    wj[1].w === "猫" &&
    wj[1].r === "",
  wj,
);
check(
  "{words: [...]} too",
  a.parseWords('{"words":[{"word":"犬","reading":"いぬ"}]}')[0].r === "いぬ",
);
const we = a.wordEntry(wj[0]);
check(
  "a word for nixbook-anki-words",
  we.word === "旅行" &&
    we.sentenceMeaning === "I'm going on a trip next month." &&
    we.emoji === "✈️",
  we,
);
check(
  "a word note without the helper: DAI's text in its fields",
  a.wordNote(wj[0], "Japanese").fields.Mnemonic === "a ryokan on a trip" &&
    Object.keys(a.wordNote(wj[0], "Japanese").fields).every((f) =>
      a.WORD_FIELDS.includes(f),
    ),
);

// The recap's words.
const w = a.parseWords(
  "旅行|りょこう|trip; 準備|じゅんび|getting ready\n旅行|x|y",
);
check(
  "word|reading|meaning, ; or new lines, duplicates once",
  w.length === 2 &&
    w[0].w === "旅行" &&
    w[0].r === "りょこう" &&
    w[1].m === "getting ready",
  w,
);
check(
  "words alone (the older form)",
  JSON.stringify(a.parseWords("猫 犬、鳥").map((x) => x.w)) ===
    JSON.stringify(["猫", "犬", "鳥"]),
);
check("nothing", a.parseWords("  ").length === 0);
check(
  "a JSON list cut short: no card, never its pieces as words",
  a.parseWords('[{"word":"休み","reading":"やすみ","meaning":"day off, rest"')
    .length === 0 && a.parseWords('{"word":"休み"').length === 0,
);
check(
  "one word alone (a list whose brackets qs's command line took)",
  a.parseWords(
    '{"word":"休み","reading":"やすみ","meaning":"day off, rest"}',
  )[0].m === "day off, rest",
);
const wn = a.wordNote({ w: "<b>猫</b>", r: "ねこ", m: "cat" }, "Japanese");
check(
  "a word note: the practice deck, its text escaped",
  wn.deckName === "Japanese::DAI practice" &&
    wn.modelName === a.WORD_MODEL &&
    wn.fields.Word === "&lt;b&gt;猫&lt;/b&gt;",
  wn,
);

// A card's text.
check(
  "HTML, sounds and entities out",
  a.cleanField(
    "<div>猫&nbsp;<b>ねこ</b></div>[sound:neko.mp3]<br>cat &amp; dog",
  ) === "猫 ねこ cat & dog",
  a.cleanField(
    "<div>猫&nbsp;<b>ねこ</b></div>[sound:neko.mp3]<br>cat &amp; dog",
  ),
);
check(
  "Anki's furigana written 漢字(かんじ)",
  a.cleanField("日本[にほん]に 行[い]く") === "日本(にほん)に行(い)く",
  a.cleanField("日本[にほん]に 行[い]く"),
);
check(
  "other brackets stay: a programming or maths card",
  a.cleanField("array[i] = x[0] + [1]") === "array[i] = x[0] + [1]" &&
    a.cleanField("CO[2] reacts") === "CO[2] reacts",
  a.cleanField("array[i] = x[0] + [1]"),
);
const cloze = a.practiceCards(
  [
    {
      cardId: 9,
      interval: 2,
      fields: {
        Text: {
          value: "The capital of {{c1::France}} is {{c2::Paris::city}}",
          order: 0,
        },
        "Back Extra": { value: "Europe", order: 1 },
      },
    },
  ],
  5,
);
check(
  "a cloze card: deletions hidden in front, answers on the back",
  cloze[0].front === "The capital of […] is [city]" &&
    cloze[0].back === "France · Paris · Europe",
  cloze,
);
const infos = [
  {
    cardId: 1,
    interval: 30,
    fields: {
      Back: { value: "cat", order: 1 },
      Front: { value: "猫", order: 0 },
    },
  },
  {
    cardId: 2,
    interval: 1,
    fields: {
      Kana: { value: "か", order: 0 },
      Romaji: { value: "ka", order: 1 },
      Note: { value: "", order: 2 },
    },
  },
  { cardId: 3, interval: 5, fields: { Front: { value: "", order: 0 } } },
];
const pc = a.practiceCards(infos, 10);
check(
  "practice cards: fields in order, weakest first, empty ones out",
  pc.length === 2 &&
    pc[0].front === "か" &&
    pc[0].back === "ka" &&
    pc[1].front === "猫" &&
    pc[1].back === "cat",
  pc,
);
check(
  "a kana card is told apart",
  a.isKanaCard(pc[0]) &&
    !a.isKanaCard(pc[1]) &&
    a.isKanaCard({ front: "シャ" }),
);
check(
  "the lock screen's card changes each hour",
  a.lockCard(pc, 0) === pc[0] &&
    a.lockCard(pc, 3600000) === pc[1] &&
    a.lockCard([], 0) === null,
);

// Today's counts and the searches.
const stats = {
  1: { name: "Japanese", new_count: 5, learn_count: 2, review_count: 7 },
  2: { name: "Japanese::Kana", new_count: 5, learn_count: 2, review_count: 1 },
  3: { name: "French", new_count: 1, learn_count: 0, review_count: 3 },
};
const c = a.deckCounts(stats, "Japanese");
check(
  "a deck's counts (subdecks are in its own)",
  c.new === 5 && c.learn === 2 && c.review === 7 && c.found,
  c,
);
const all = a.deckCounts(stats, "");
check(
  "every deck: the top-level ones summed",
  all.new === 6 && all.review === 10,
  all,
);
check("a missing deck", !a.deckCounts(stats, "Korean").found);
check(
  "the decks asked for",
  a.statsDecks(["Japanese", "Japanese::Kana", "Default"], "").join() ===
    "Japanese,Default" &&
    a.statsDecks(["Japanese"], "Japanese").join() === "Japanese" &&
    a.statsDecks(["Default"], "Japanese").length === 0,
);
check(
  "deck searches, quotes escaped",
  a.deckQuery("Japanese") === '"deck:Japanese"' &&
    a.deckQuery('My "JP"') === '"deck:My \\"JP\\""' &&
    a.deckQuery("") === "deck:*",
  a.deckQuery('My "JP"'),
);
check(
  "decks under the user's (none set: Japanese)",
  a.kanaDeck("", "katakana") === "Japanese::Kana::2 Katakana" &&
    a.practiceDeck("JP") === "JP::DAI practice",
);

console.log(`${passed} passed, ${failed} failed`);
process.exit(failed ? 1 : 0);
