import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import vm from "node:vm";

const source = readFileSync(new URL("./text-tools.js", import.meta.url));
const tools = vm.runInThisContext(`${source}; textTools`);
const book = (...texts) =>
  texts.map((text, index) => ({ index, text, folded: tools.fold(text) }));
const found = (texts, query, limit) =>
  tools
    .find(book(...texts), query, limit)
    .map(({ section, from, to }) => [section, texts[section].slice(from, to)]);

// A letter for a letter, whatever the script
for (const text of ["Éléphant İß", "Đường về “nhà”", "ガンダムが飛ぶ", "😀a"])
  assert.equal(tools.fold(text).length, text.length);

assert.deepEqual(found(["Un été", "L’Été d’après"], "ete"), [
  [0, "été"],
  [1, "Été"],
]);
assert.deepEqual(found(["It’s “here”"], `it's "here"`), [[0, "It’s “here”"]]);
assert.deepEqual(found(["Đường về nhà"], "duong  ve "), [[0, "Đường về"]]);
// Another sound, not an accent
assert.deepEqual(found(["かき", "がき"], "が"), [[1, "が"]]);
assert.deepEqual(found(["ＡＢＣ"], "abc"), [[0, "ＡＢＣ"]]);
assert.deepEqual(found(["a.b axb"], "a.b"), [[0, "a.b"]]);
assert.equal(found(["aaaa"], "aa").length, 2);
assert.equal(found(["a a a a"], "a", 3).length, 3);
assert.deepEqual(found(["text"], "  "), []);

const text = `${"word ".repeat(40)}here ${"more ".repeat(40)}`;
const cut = tools.around(text, { from: 200, to: 204 });
assert.equal(cut.found, "here");
assert.match(cut.before, /^…word .*word $/);
assert.match(cut.after, /^ more .*more…$/);
assert.deepEqual(tools.around("all of it", { from: 4, to: 6 }), {
  before: "all ",
  found: "of",
  after: " it",
});

assert.equal(tools.kindOf("A book in English"), "latin");
assert.equal(tools.kindOf("吾輩は猫である。名前はまだ無い。"), "cjk");
assert.equal(tools.kindOf(""), "latin");

// Nothing read yet: the usual pace; then yours takes over
assert.equal(tools.minutes(null, "latin", 1300), 1);
let pace = null;
for (let i = 0; i < 60; i++) pace = tools.addPage(pace, "latin", 650, 60000);
assert.equal(Math.round(pace.ms / 60000), 30);
assert.ok(Math.abs(tools.minutes(pace, "latin", 6500) - 9.4) < 0.1);
// Leafed through, left open, next to nothing on the page
assert.equal(tools.addPage(pace, "latin", 1000, 2000), pace);
assert.equal(tools.addPage(pace, "latin", 1000, 20 * 60000), pace);
assert.equal(tools.addPage(pace, "latin", 20, 2000), pace);
assert.equal(tools.addPage(pace, "latin", 1000, 0), pace);

assert.equal(tools.said(0.3), "Under a minute");
assert.equal(tools.said(12.4), "12 min");
assert.equal(tools.said(59.9), "1 h");
assert.equal(tools.said(203), "3 h 25 min");
assert.equal(tools.said(178), "3 h");
console.log("book text: ok");
