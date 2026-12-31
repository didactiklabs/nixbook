// The side panel's Claude Code stream (src/services/ai/ClaudeCodeApiStrategy.qml,
// a QML QtObject run here under node): once a turn has taken a step, the
// words between steps are never shown, the first line and the answer are.
// Run by claude-stream.sh.
"use strict";
const fs = require("fs");
const path = require("path");
const src = fs.readFileSync(
  path.join(__dirname, "../src/services/ai/ClaudeCodeApiStrategy.qml"),
  "utf8",
);
let body = src.slice(
  src.indexOf("{", src.indexOf("QtObject")) + 1,
  src.lastIndexOf("}"),
);
body = body.replace(/^\s*property\s+\w+\s+(\w+):\s*(.*)$/gm, "self.$1 = $2;");
body = body.replace(/^(\s*)function (\w+)\(/gm, "$1self.$2 = function(");
const o = {};
new Function("self", "with (self) {" + body + "}")(o);

// What a step uses and is called (src/modules/common/functions/dai_steps.js).
const Steps = new Function(
  fs
    .readFileSync(
      path.join(__dirname, "../src/modules/common/functions/dai_steps.js"),
      "utf8",
    )
    .replace(".pragma library", "") + "; return { toolsIn, kindOf, summary };",
)();
o.DaiSteps = Steps;

let failed = 0;
function check(name, got, want) {
  if (got === want) return console.log(`ok   - ${name}`);
  failed++;
  console.log(
    `FAIL - ${name}: got ${JSON.stringify(got)}, want ${JSON.stringify(want)}`,
  );
}
function turn(messages) {
  o.reset();
  const msg = { rawContent: "", content: "" };
  const ev = (e) =>
    o.parseResponseLine(
      JSON.stringify({ type: "stream_event", event: e }),
      msg,
    );
  for (const [text, withTool] of messages) {
    ev({ type: "message_start" });
    if (text) {
      ev({ type: "content_block_start", content_block: { type: "text" } });
      for (const piece of text.match(/.{1,4}/g))
        ev({
          type: "content_block_delta",
          delta: { type: "text_delta", text: piece },
        });
      ev({ type: "content_block_stop" });
    }
    if (withTool) {
      ev({ type: "content_block_start", content_block: { type: "tool_use" } });
      ev({ type: "content_block_stop" });
    }
    ev({
      type: "message_delta",
      delta: { stop_reason: withTool ? "tool_use" : "end_turn" },
    });
    ev({ type: "message_stop" });
  }
  o.parseResponseLine(JSON.stringify({ type: "result", usage: {} }), msg);
  return msg.content;
}

check(
  "the first line and the answer, not the words between steps",
  turn([
    ["Closing them all. ", true],
    ["Need to close rest.", true],
    ["Still closing.", true],
    ["All closed.", false],
  ]),
  "Closing them all. All closed.",
);
check(
  "a turn without steps, as it streams",
  turn([["Hello there", false]]),
  "Hello there",
);
check(
  "a step without words, then the answer",
  turn([
    [null, true],
    ["Done.", false],
  ]),
  "Done.",
);
check(
  "the next turn starts afresh",
  turn([
    ["Looking.", true],
    ["Found it.", false],
  ]),
  "Looking.Found it.",
);

// Background jobs: the list as Claude Code gives it, and the start of a turn.
const jobs = (e) => JSON.stringify(o.parseJobs(JSON.stringify(e)));
check(
  "the background jobs",
  jobs({
    type: "system",
    subtype: "background_tasks_changed",
    tasks: [{ task_id: "b1", description: "Extract  zips", start_time: 5 }],
  }),
  '[{"id":"b1","started":5,"what":"Extract zips"}]',
);
check(
  "no job left",
  jobs({ type: "system", subtype: "background_tasks_changed", tasks: [] }),
  "[]",
);
check(
  "a tool's output naming the event isn't one",
  jobs({ type: "user", message: { content: "background_tasks_changed" } }) +
    jobs({ type: "user", subtype: "x", y: "background_tasks_changed" }),
  "nullnull",
);
const starts = (e) => o.startsMessage(JSON.stringify(e));
check(
  "a message starts",
  starts({ type: "stream_event", event: { type: "message_start" } }),
  true,
);
check(
  "a step's text doesn't",
  starts({ type: "user", text: "message_start" }) ||
    starts({ type: "stream_event", event: { type: "message_stop" } }),
  false,
);
const code =
  "w = tools.list_windows()\nm = tools.mail(action='unread')\ntools.describe('mail')\nservers.jellyfin.search(query='x')\nservers[\"youtube-music\"].play(id=1)\ntools.mail(action='read')";
const uses = "list_windows,mail,jellyfin:search,youtube-music:play";
check(
  "the tools a script uses, each once",
  Steps.toolsIn("mcp__desktop__run_script", { code }).join(),
  uses,
);
check(
  "the same from the chat's text",
  Steps.toolsIn("desktop: run_script", JSON.stringify({ code })).join(),
  uses,
);
check(
  "another server's tool",
  Steps.toolsIn("mcp__seerr__request", {}).join(),
  "seerr:request",
);
check(
  "Claude Code's own",
  Steps.toolsIn("Bash", { command: "ls" }).join(),
  "Bash",
);
check(
  "a page's screenshot is the screen",
  Steps.kindOf("page_screenshot"),
  "screen",
);
check("reading a document", Steps.kindOf("read_document"), "files");
check("an unknown one", Steps.kindOf("seerr:request"), "");
check(
  "steps counted, thinking left out",
  JSON.stringify(
    Steps.summary(["hm", "**desktop: list_windows** {}\n\n→ 3", "**Bash** {}"]),
  ),
  JSON.stringify({ steps: 2, names: ["list windows", "Bash"] }),
);
o.reset();
o.parseResponseLine(
  JSON.stringify({
    type: "assistant",
    message: {
      content: [
        {
          type: "tool_use",
          id: "a",
          name: "mcp__desktop__run_script",
          input: { code },
        },
      ],
    },
  }),
  { rawContent: "", content: "" },
);
check("a step says what it uses", o.steps[0].uses.join(), uses);
process.exit(failed ? 1 : 0);
