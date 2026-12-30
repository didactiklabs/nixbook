// The notes' Markdown (src/modules/common/functions/note_blocks.js), under node.
const fs = require("fs"),
  path = require("path"),
  assert = require("assert");
const code = fs
  .readFileSync(
    path.join(__dirname, "../src/modules/common/functions/note_blocks.js"),
    "utf8",
  )
  .replace(".pragma library", "");
const N = new Function(
  code +
    "; return { blocks, formatted, toggled, progress, plain, enter, marked, styled };",
)();
let n = 0;
const test = (name, fn) => {
  fn();
  n++;
  console.log(`ok   - notes: ${name}`);
};
const list =
  "Shopping\n- [ ] Rice\n  - [x] Brown\n1. One\n\n## Later\nsome\ntext";

test("a note's lines as blocks", () =>
  assert.deepEqual(
    N.blocks(list).map((b) => b.kind),
    ["title", "check", "check", "item", "gap", "heading", "text"],
  ));
test("a note that starts with a list has no title", () =>
  assert.equal(N.blocks("- [ ] a")[0].kind, "check"));
test("ticks and indents are read", () =>
  assert.deepEqual(
    N.blocks(list)
      .slice(1, 3)
      .map((b) => [b.done, b.indent, b.line]),
    [
      [false, 0, 1],
      [true, 1, 2],
    ],
  ));
test("ticking changes that line's mark only, and back", () => {
  assert.equal(N.toggled(list, 1), list.replace("[ ] Rice", "[x] Rice"));
  assert.equal(N.toggled(N.toggled(list, 1), 1), list);
  assert.equal(N.toggled(list, 0), list);
});
test("how many are done", () =>
  assert.deepEqual(N.progress(list), { done: 1, total: 2 }));
test("plain text isn't taken for Markdown", () =>
  assert.equal(N.formatted("Ideas\n5 * 3 * 2\nsnake_case_name"), false));
test("the list shows no markers", () =>
  assert.equal(N.plain("- [x] **Visa** [here](https://a.b)"), "Visa here"));
test("Enter goes on with the list", () => {
  assert.deepEqual(N.enter("- [x] a", 7), { insert: "\n- [ ] " });
  assert.deepEqual(N.enter("  9. a", 6), { insert: "\n  10. " });
  assert.equal(N.enter("plain", 5), null);
});
test("Enter on an empty item ends it", () => {
  assert.deepEqual(N.enter("- a\n- ", 6), { remove: 2 });
  assert.deepEqual(N.enter("- [ ] ", 6), { remove: 6 });
});
test("a marker on the lines selected, off again, replacing another", () => {
  const t = "a\nb\nc";
  assert.deepEqual(N.marked(t, 0, 3, "- "), {
    from: 0,
    to: 3,
    text: "- a\n- b",
  });
  assert.equal(N.marked("- a\n- b", 0, 7, "- ").text, "a\nb");
  assert.equal(N.marked("- a", 0, 0, "- [ ] ").text, "- [ ] a");
  assert.equal(N.marked("", 0, 0, "- ").text, "- ");
});
test("bold, italic, struck out, code", () => {
  const is = (text, html) => assert.equal(N.styled(text, "#123456"), html);
  is("a **b** *c* ~~d~~ _e_", "a <b>b</b> <i>c</i> <s>d</s> <i>e</i>");
  is("***x*** **a *b* c**", "<b><i>x</i></b> <b>a <i>b</i> c</b>");
  is("`**x** < y`", '<font color="#123456">**x** &lt; y</font>');
  is(
    "2 * 3 * 4, snake_case_name, \\*kept\\*",
    "2 * 3 * 4, snake_case_name, *kept*",
  );
  is("one\ntwo", "one<br>two");
});
test("links: the web's only, no picture, no HTML", () => {
  const is = (text, html) => assert.equal(N.styled(text, "#123456"), html);
  is("[site](https://a.b/?x=1&y=2)", '<a href="https://a.b/?x=1&y=2">site</a>');
  is("see https://a.b/c.", 'see <a href="https://a.b/c">https://a.b/c</a>.');
  is("[x](file:///etc/passwd)", "x");
  is("![p](https://a.b/p.png)", '<a href="https://a.b/p.png">p</a>');
  is('<img src="x">', "&lt;img src=&quot;x&quot;&gt;");
  is('[a](https://a.b/"><img>)', '<a href="https://a.b/%22%3E%3Cimg%3E">a</a>');
});
console.log(`${n} passed`);
