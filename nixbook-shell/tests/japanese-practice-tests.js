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

function load({ lang = "en_US", romaji = true, cards = null } = {}) {
  const root = { romaji };
  const Translation = { baseLanguageCode: lang, japaneseOn: true };
  const Anki = cards
    ? { enabled: true, practiceCards: cards, japaneseDeck: "Japanese" }
    : { enabled: false, practiceCards: [], japaneseDeck: "Japanese" };
  const AnkiCards = { isKanaCard: (c) => /^[぀-ヿ]$/.test(c.front) };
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
check(
  "baseLanguageName: the interface language by name",
  load({ lang: "fr_FR" }).baseLanguageName() === "French",
);

process.exit(failed ? 1 : 0);
