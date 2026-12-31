.pragma library

// What DAI is doing, from its tool calls: which tools one uses (a script of
// code mode, run_script, names them in its code) and the kind of thing each
// does, for the words the chat shows (DaiSteps.qml). Plain functions, run
// under node by tests/claude-stream.sh too.

var KINDS = [
    ["screen", /screenshot|read_screen/i],
    ["mail", /(^|:)mail|gmail/i],
    ["calendar", /calendar|event/i],
    ["tasks", /task|todo/i],
    ["web", /^web(search|fetch)$|page_|browser/i],
    ["files", /^(read|grep|glob|read_document|find_anything)$/i],
    ["write", /^(write|edit)$/i],
    ["command", /^bash/i],
    ["memory", /recall|remember|forget|memory/i],
    ["music", /youtube|music|^sound$|media_control/i],
    ["notifications", /notification/i],
    ["windows", /window|workspace|launch_app|focus_app|layout|^project$/i],
    ["apps", /click|type_text|press_key|drag|scroll|^ui_|clipboard/i],
    ["draw", /make_image/i],
];

// The tools a call uses: "mail" for the desktop's, "jellyfin:search" for
// another server's, "Bash" for Claude Code's own. `input`: the call's input
// (an object), or its text as the chat keeps it.
function toolsIn(name, input) {
    var m = /^(?:mcp__(.+?)__|(\w[\w-]*): )(.+)$/.exec(name || "");
    var server = m ? m[1] || m[2] : "", tool = m ? m[3] : name || "";
    if (tool !== "run_script") return tool ? [server && server !== "desktop" ? server + ":" + tool : tool] : [];
    var code = input && typeof input === "object" ? String(input.code || "") : String(input || "").replace(/\\n/g, "\n").replace(/\\"/g, '"');
    var re = /\btools\.(\w+)\s*\(|\bservers(?:\.(\w+)|\[\s*["']([\w-]+)["']\s*\])\.(\w+)\s*\(/g;
    var out = [], hit;
    while ((hit = re.exec(code)) !== null) {
        var used = hit[1] || (hit[2] || hit[3]) + ":" + hit[4];
        if (/(^|:)(catalog|describe|tools|list|tool_help)$/.test(used)) continue; // looking tools up
        if (out.indexOf(used) < 0) out.push(used);
    }
    return out;
}

function kindOf(tool) {
    for (var i = 0; i < KINDS.length; i++)
        if (KINDS[i][1].test(tool)) return KINDS[i][0];
    return "";
}

// "list_windows" -> "list windows", "jellyfin:search" -> "jellyfin".
function readable(tool) {
    return tool.split(":")[0].replace(/_/g, " ");
}

// The steps of a "think" block's parts: {steps, names}: how many are tool
// calls ("**desktop: mail** {…}" starts one, ClaudeCodeApiStrategy.qml), and
// what they used, readable, each once.
function summary(parts) {
    var steps = 0, names = [];
    for (var i = 0; i < parts.length; i++) {
        var m = /^\s*\*\*([^*\n]+)\*\*([^\n]*)/.exec(parts[i]);
        if (!m) continue;
        steps++;
        toolsIn(m[1], m[2]).map(readable).forEach(function (n) {
            if (names.indexOf(n) < 0) names.push(n);
        });
    }
    return { steps: steps, names: names };
}
