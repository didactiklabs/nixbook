// StringUtils.qml's splitMarkdownBlocks / splitImageLines, run under node
// (the functions taken out of the QML file). Run by chat-blocks.sh.
"use strict";
const fs = require("fs");
const path = require("path");
const src = fs.readFileSync(
  path.join(__dirname, "../src/modules/common/functions/StringUtils.qml"),
  "utf8",
);
const start = src.indexOf("    function fenceLanguage(info) {");
const end = src.indexOf("    /**\n     * Cleans up a music title");
if (start < 0 || end < start)
  throw new Error("StringUtils.qml: splitMarkdownBlocks not found");
const body = src
  .slice(start, end)
  .replace(/^ {4}function (\w+)\(/gm, "root.$1 = function(");
const root = {};
const urlsAt = src.indexOf("    function findUrls(str) {");
const urlsBody = src.slice(urlsAt, src.indexOf("\n    }\n", urlsAt) + 7);
new Function("root", `with (root) { ${body} }`)(root);
root.findUrls = new Function(`${urlsBody}; return findUrls;`)();

let failed = 0;
function check(name, md, want) {
  const got = JSON.stringify(
    root
      .splitMarkdownBlocks(md)
      .map((b) =>
        b.type === "image"
          ? ["image", b.path, b.alt]
          : [b.type, b.content.trim()],
      ),
  );
  const ok = got === JSON.stringify(want);
  console.log((ok ? "ok   - " : "FAIL - ") + name + (ok ? "" : `  ${got}`));
  if (!ok) failed++;
}
check(
  "a local picture on its own line",
  "Here it is:\n![休 rest](~/.local/share/x/a.png)\nNice?",
  [
    ["text", "Here it is:"],
    ["image", "~/.local/share/x/a.png", "休 rest"],
    ["text", "Nice?"],
  ],
);
check("a picture on the web stays text", "![x](https://e.com/a.png)", [
  ["text", "![x](https://e.com/a.png)"],
]);
check("a picture inside a sentence stays text", "see ![x](/a.png) here", [
  ["text", "see ![x](/a.png) here"],
]);
check("file:// and an absolute path", "![](file:///home/u/s.jpg)", [
  ["image", "/home/u/s.jpg", ""],
]);
check("not a picture's extension", "![x](/etc/passwd)", [
  ["text", "![x](/etc/passwd)"],
]);
check(
  "code and think blocks as before",
  "<think>hm</think>```py\nx=1\n```\n![a](/b.webp)",
  [
    ["think", "hm"],
    ["code", "x=1"],
    ["image", "/b.webp", "a"],
  ],
);
check(
  "code blocks of any language",
  "```c++\nint x;\n```\nprose\n```python title=a\ny=1\n```\nend",
  [
    ["code", "int x;"],
    ["text", "prose"],
    ["code", "y=1"],
    ["text", "end"],
  ],
);
// Thinking and tool calls in a row: one block, each kept apart in `parts`.
{
  const blocks = root.splitMarkdownBlocks(
    "On it.\n\n<think>\nhm\n</think>\n\n<think>\n**desktop: mail** {}\n\n→ 2\n</think>\n\nTwo.\n<think>more",
  );
  const got = JSON.stringify(
    blocks.map((b) => [b.type, b.parts?.length ?? 0, b.completed ?? null]),
  );
  const ok =
    got ===
    JSON.stringify([
      ["text", 0, null],
      ["think", 2, true],
      ["text", 0, null],
      ["think", 1, false],
    ]);
  console.log((ok ? "ok   - " : "FAIL - ") + `steps in a row: ${got}`);
  if (!ok) failed++;
}
// Links in a colour of their own, never in code nor a picture's.
for (const [name, md, want] of [
  [
    "a link",
    "see [it](https://e.com/a?b=1&c=2).",
    'see <a href="https://e.com/a?b=1&amp;c=2"><span style="color:#123456;">it</span></a>.',
  ],
  [
    "a bare link",
    "at https://e.com/x.",
    'at <a href="https://e.com/x"><span style="color:#123456;">https://e.com/x</span></a>.',
  ],
  [
    "a link in code",
    "`curl https://e.com` and `[a](https://b.c)`",
    "`curl https://e.com` and `[a](https://b.c)`",
  ],
  ["a local target", "[a](/etc/passwd)", "[a](/etc/passwd)"],
  [
    "no way out of the attribute",
    '[a](https://e.com/"onx=1)',
    '[a](<a href="https://e.com/"><span style="color:#123456;">https://e.com/</span></a>"onx=1)',
  ],
]) {
  const got = root.colorLinks(md, "#123456");
  const ok = got === want;
  console.log((ok ? "ok   - " : "FAIL - ") + name + (ok ? "" : `  ${got}`));
  if (!ok) failed++;
}
const urls = (s) => root.findUrls(s).map((u) => u.url);
const wiki = "https://en.wikipedia.org/wiki/Nix_(package_manager)";
for (const [text, want] of [
  [`see ${wiki}.`, wiki],
  [`(see ${wiki})`, wiki],
  ["(at https://e.com/a)", "https://e.com/a"],
]) {
  const ok = urls(text)[0] === want;
  console.log((ok ? "ok   - " : "FAIL - ") + `link in: ${text}`);
  if (!ok) failed++;
}
process.exit(failed ? 1 : 0);
