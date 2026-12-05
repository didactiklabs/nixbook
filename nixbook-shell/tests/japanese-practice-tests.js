// DAI's Japanese practice prompt (JapaneseLearning.qml's practicePrompt and
// the language helpers, run here under node with stand-ins for the shell's
// singletons): it builds for every interface language, explains in the
// user's own one, and uses their Anki cards. A name it uses that isn't
// defined throws here (it did once: the practice then never started).
// Run by japanese.sh.
"use strict";
const fs = require("fs");
const path = require("path");
const src = fs.readFileSync(
  path.join(__dirname, "../src/services/JapaneseLearning.qml"),
  "utf8",
);
const start = src.indexOf("    readonly property var languageNames");
const end = src.indexOf("    IpcHandler {");
if (start < 0 || end < start)
  throw new Error("JapaneseLearning.qml: practicePrompt not found");
let body = src.slice(start, end);
body = body.replace(/^ {4}(?:readonly )?property \w+ (\w+):/gm, "root.$1 =");
body = body.replace(/^ {4}function (\w+)\(/gm, "root.$1 = function(");

// The real reading stages (anki_cards.js, its .pragma line left out).
const cardsSrc = fs
  .readFileSync(
    path.join(__dirname, "../src/modules/common/functions/anki_cards.js"),
    "utf8",
  )
  .replace(/^\.pragma library\s*$/m, "");
const cardsLib = new Function(cardsSrc + "\nreturn { readingStage };")();

function load({
  lang = "en_US",
  romaji = true,
  cards = null,
  reading = null,
  masked = null,
} = {}) {
  const root = { romaji };
  const Translation = { baseLanguageCode: lang, japaneseOn: true };
  const Anki =
    cards || reading
      ? {
          enabled: true,
          practiceCards: cards ?? [],
          // What the prompt gets: the cards through the privacy mask when
          // it is on (Anki.qml's promptCards).
          promptCards: masked ?? cards ?? [],
          japaneseDeck: "Japanese",
          reading,
        }
      : {
          enabled: false,
          practiceCards: [],
          promptCards: [],
          japaneseDeck: "Japanese",
          reading: null,
        };
  const AnkiCards = {
    isKanaCard: (c) => /^[぀-ヿ]$/.test(c.front),
    readingStage: cardsLib.readingStage,
  };
  new Function("root", "Translation", "Anki", "AnkiCards", body)(
    root,
    Translation,
    Anki,
    AnkiCards,
  );
  return root;
}

let failed = 0;
function check(name, ok, detail) {
  console.log(
    (ok ? "ok   - " : "FAIL - ") +
      name +
      (ok ? "" : `  ${String(JSON.stringify(detail ?? "")).slice(0, 200)}`),
  );
  if (!ok) failed++;
}
function prompt(opts) {
  try {
    return load(opts).practicePrompt();
  } catch (e) {
    return `THREW ${e}`;
  }
}

for (const [lang, name] of [
  ["en_US", "English"],
  ["fr_FR", "French"],
  ["de_DE", "German"],
  ["vi_VN", "Vietnamese"],
  ["C.UTF-8", "English"],
  ["xx_XX", "English"],
]) {
  const p = prompt({ lang });
  check(
    `practice prompt builds and explains in ${name} (${lang})`,
    p.startsWith("JAPANESE PRACTICE.") && p.includes(`Explain in ${name}`),
    p,
  );
}
check(
  "Vietnamese: Hán Việt readings mentioned",
  prompt({ lang: "vi_VN" }).includes("Hán Việt"),
);
check(
  "not Vietnamese: no Hán Việt",
  !prompt({ lang: "fr_FR" }).includes("Hán Việt"),
);
check(
  "romaji off: kana readings in brackets instead",
  prompt({ romaji: false }).includes("in brackets"),
);
const withCards = prompt({
  cards: [
    { front: "あ", back: "a" },
    { front: "猫", back: "cat" },
  ],
});
check(
  "Anki cards: the kana warm-up and the words to recycle",
  withCards.includes("KANA WARM-UP") &&
    withCards.includes("猫 — cat") &&
    withCards.includes("anki tool"),
  withCards,
);
const maskedPrompt = prompt({
  cards: [{ front: "直してください: 田中さんを会います。", back: "fix" }],
  masked: [
    { front: "直してください: ⟦Person 1⟧さんを会います。", back: "fix" },
  ],
});
check(
  "privacy mask on: the masked cards in the prompt, never the raw ones",
  maskedPrompt.includes("⟦Person 1⟧さん") && !maskedPrompt.includes("田中"),
  maskedPrompt.slice(-300),
);
// What Anki says they can read decides how DAI writes.
const H =
  "あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほまみむめもやゆよらりるれろわをん";
const K = [...H]
  .map((c) => String.fromCharCode(c.charCodeAt(0) + 0x60))
  .join("");
const reading = (known, kanji = []) => ({
  kana: { known: [...known], learning: ["き"], cards: 244 },
  kanji: { known: kanji, learning: [], cards: kanji.length },
});
const beginner = prompt({ reading: reading("あいうえお") });
check(
  "few kana known: romaji first, the kana they know listed",
  beginner.includes("ROMAJI FIRST") &&
    beginner.includes("5 of the 46") &&
    beginner.includes("KANA WARM-UP") &&
    beginner.includes("wa, e, o"),
  beginner,
);
const hira = prompt({ reading: reading(H, ["日"]) });
check(
  "hiragana known: kana, the kanji they know",
  hira.includes("SCRIPT (KANA)") &&
    hira.includes("日") &&
    !hira.includes("ROMAJI FIRST"),
  hira,
);
const both = prompt({ reading: reading(H + K, ["日", "本"]) });
check(
  "all kana known: kanji as they learn them, no kana warm-up",
  both.includes("KANJI AS THEY LEARN THEM") &&
    both.includes("日 本") &&
    !both.includes("KANA WARM-UP"),
  both,
);
check(
  "grammar: a path, one point a session, asked for by name",
  beginner.includes("GRAMMAR:") && beginner.includes("next grammar"),
);
check(
  "the recap asks for a story per kanji",
  prompt({ cards: [{ front: "猫", back: "cat" }] }).includes(
    "stories = for each kanji",
  ),
);
const lesson = prompt({ cards: [{ front: "猫", back: "cat" }] });
check(
  "lessons: numbered, four parts, a clear close, more only when asked",
  lesson.includes("LESSONS, NOT AN ENDLESS CHAT") &&
    lesson.includes("Lesson N:") &&
    lesson.includes("✓ Lesson N done.") &&
    lesson.includes("Ask no question after it") &&
    lesson.includes("Go on only when they ask"),
  lesson,
);
check(
  "the recap adds grammar cards (fix and fill) with addGrammar",
  lesson.includes("function addGrammar") &&
    lesson.includes('"kind":"fix"') &&
    lesson.includes('"kind":"fill"'),
  lesson.slice(
    lesson.indexOf("AT THE RECAP"),
    lesson.indexOf("AT THE RECAP") + 400,
  ),
);
check(
  "no Anki: no cards asked for",
  !prompt({}).includes("addGrammar") && prompt({}).includes("✓ Lesson N done."),
);
check(
  "baseLanguageName: the interface language by name",
  load({ lang: "fr_FR" }).baseLanguageName() === "French",
);

process.exit(failed ? 1 : 0);
