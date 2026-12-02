// StringUtils.qml's splitMarkdownBlocks / splitImageLines, run under node
// (the functions taken out of the QML file). Run by chat-blocks.sh.
"use strict";
const fs = require("fs");
const path = require("path");
const src = fs.readFileSync(
  path.join(__dirname, "../src/modules/common/functions/StringUtils.qml"),
  "utf8",
);
const start = src.indexOf("    function splitMarkdownBlocks(markdown) {");
const end = src.indexOf("    /**\n     * Cleans up a music title");
if (start < 0 || end < start)
  throw new Error("StringUtils.qml: splitMarkdownBlocks not found");
const body = src
  .slice(start, end)
  .replace(/^ {4}function (\w+)\(/gm, "root.$1 = function(");
const root = {};
new Function("root", body)(root);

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
process.exit(failed ? 1 : 0);
