.pragma library

// The notes' Markdown, in plain code (tests/notes.sh runs it under node):
// a note's lines as blocks for its reading view (notesApp/NoteReader.qml),
// ticking an item, and what the editor's keys and buttons change.

var ITEM = /^(\s*)([-*•]|\d+[.)])\s+(?:\[([ xX])\]\s+)?(.*)$/;

// [{kind: "title" | "heading" | "check" | "item" | "rule" | "text" | "gap",
// text, line, level, indent, done, mark}], text lines in a row joined.
function blocks(text) {
    var out = [];
    text.split("\n").forEach(function (raw, line) {
        var last = out[out.length - 1];
        if (raw.trim() === "") {
            if (last && last.kind !== "gap") out.push({ kind: "gap", text: "", line: line });
            return;
        }
        var heading = /^(#{1,6})\s+(.*)$/.exec(raw);
        if (!out.some(function (b) { return b.kind !== "gap"; }) && !ITEM.test(raw)) {
            out.push({ kind: "title", text: heading ? heading[2] : raw.trim(), line: line });
        } else if (heading) {
            out.push({ kind: "heading", level: heading[1].length, text: heading[2], line: line });
        } else if (/^\s*([-*_])(\s*\1){2,}\s*$/.test(raw)) {
            out.push({ kind: "rule", text: "", line: line });
        } else {
            var m = ITEM.exec(raw);
            if (m) {
                out.push({
                    kind: m[3] !== undefined ? "check" : "item", text: m[4], line: line,
                    indent: Math.min(4, Math.floor(m[1].replace(/\t/g, "  ").length / 2)),
                    done: m[3] === "x" || m[3] === "X", mark: /\d/.test(m[2]) ? m[2] : "•"
                });
            } else if (last && last.kind === "text") {
                last.text += "\n" + raw.trim();
            } else {
                out.push({ kind: "text", text: raw.trim(), line: line });
            }
        }
    });
    while (out.length > 0 && out[out.length - 1].kind === "gap") out.pop();
    return out;
}

// Whether a note is worth its reading view: ticks, headings, lists, bold…
function formatted(text) {
    return blocks(text).some(function (b) { return ["heading", "check", "item", "rule"].indexOf(b.kind) >= 0; })
        || /\*\*[^*\n]+\*\*|\[[^\]\n]+\]\([^)\s]+\)|`[^`\n]+`/.test(text);
}

// A block's bold, italic, struck out, `code` and links as Qt's StyledText
// markup; everything else, HTML included, as the text it is. Only web links
// are links, and a picture is its link: nothing is fetched.
var INLINE = new RegExp([
    "\\\\([\\\\`*_~\\[\\]])", // 1: \\* and the like, the character itself
    "`([^`\\n]+)`", // 2
    "!?\\[([^\\]\\n]+)\\]\\(([^)\\s]+)\\)", // 3 the text, 4 the address
    "(https?:\\/\\/[^\\s<>)]*[^\\s<>).,;:!?'\"])", // 5
    "\\*\\*\\*(\\S(?:[^\\n]*?\\S)?)\\*\\*\\*", // 6
    "\\*\\*(\\S(?:[^\\n]*?\\S)?)\\*\\*", // 7
    "~~(\\S(?:[^\\n]*?\\S)?)~~", // 8
    "\\*([^\\s*](?:[^*\\n]*[^\\s*])?)\\*", // 9
    "\\b_([^\\s_](?:[^_\\n]*[^\\s_])?)_\\b" // 10
].join("|"));
function escaped(text) {
    return text.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;").replace(/\n/g, "<br>");
}
// Qt doesn't decode &amp; in an address.
function anchor(address, text) {
    return '<a href="' + address.replace(/"/g, "%22").replace(/</g, "%3C").replace(/>/g, "%3E") + '">' + escaped(text) + "</a>";
}
function styled(text, codeColor) {
    var out = "", m;
    while ((m = INLINE.exec(text))) {
        out += escaped(text.slice(0, m.index));
        text = text.slice(m.index + m[0].length);
        var inner = function (part) { return styled(part, codeColor); };
        if (m[1] !== undefined) out += escaped(m[1]);
        else if (m[2] !== undefined) out += '<font color="' + codeColor + '">' + escaped(m[2]) + "</font>";
        else if (m[3] !== undefined) out += /^https?:\/\//i.test(m[4]) ? anchor(m[4], m[3]) : inner(m[3]);
        else if (m[5] !== undefined) out += anchor(m[5], m[5]);
        else if (m[6] !== undefined) out += "<b><i>" + inner(m[6]) + "</i></b>";
        else if (m[7] !== undefined) out += "<b>" + inner(m[7]) + "</b>";
        else if (m[8] !== undefined) out += "<s>" + inner(m[8]) + "</s>";
        else out += "<i>" + inner(m[9] !== undefined ? m[9] : m[10]) + "</i>";
    }
    return out + escaped(text);
}

// The note with the item on `line` ticked, or unticked.
function toggled(text, line) {
    var lines = text.split("\n");
    lines[line] = (lines[line] || "").replace(/^(\s*(?:[-*•]|\d+[.)])\s+\[)([ xX])(\])/, function (_, a, mark, b) {
        return a + (mark === " " ? "x" : " ") + b;
    });
    return lines.join("\n");
}
function progress(text) {
    var checks = blocks(text).filter(function (b) { return b.kind === "check"; });
    return { done: checks.filter(function (b) { return b.done; }).length, total: checks.length };
}

// A line without its markers, for the list of notes.
function plain(line) {
    return line.trim().replace(/^#{1,6}\s+/, "").replace(/^([-*•]|\d+[.)])\s+/, "").replace(/^\[[ xX]\]\s+/, "")
        .replace(/\*\*([^*]+)\*\*/g, "$1").replace(/`([^`]+)`/g, "$1").replace(/\[([^\]]+)\]\([^)]+\)/g, "$1");
}

// Enter in a list: what to type instead of a line break ({insert}), or, on
// an item left empty, the end of the list ({remove: characters before the
// cursor}); null for a plain line.
function enter(text, cursor) {
    var start = text.lastIndexOf("\n", cursor - 1) + 1;
    var m = ITEM.exec(text.slice(start, cursor));
    if (!m) {
        var bare = /^\s*(?:[-*•]|\d+[.)])\s+(?:\[[ xX]\]\s*)?$/.exec(text.slice(start, cursor));
        return bare ? { remove: cursor - start } : null;
    }
    if (m[4].trim() === "") return { remove: cursor - start };
    var mark = /^\d+/.test(m[2]) ? (parseInt(m[2]) + 1) + m[2].replace(/^\d+/, "") : m[2];
    return { insert: "\n" + m[1] + mark + " " + (m[3] !== undefined ? "[ ] " : "") };
}

// The lines from `start` to `end` given a marker ("- ", "- [ ] ", "## "), or
// rid of it when all have it: {from, to, text}, the part to replace.
function marked(text, start, end, marker) {
    var from = start > 0 ? text.lastIndexOf("\n", start - 1) + 1 : 0;
    var to = text.indexOf("\n", Math.max(end - (end > start ? 1 : 0), from));
    if (to < 0) to = text.length;
    var lines = text.slice(from, to).split("\n");
    var all = lines.every(function (l) { return l.trim() === "" || l.indexOf(marker) === 0; }) && lines.some(function (l) { return l.trim() !== ""; });
    return {
        from: from, to: to, text: lines.map(function (l) {
            if (all) return l.slice(marker.length);
            return l.trim() === "" && lines.length > 1 ? l : marker + l.replace(/^(#{1,6}\s+|[-*•]\s+\[[ xX]\]\s+|[-*•]\s+)/, "");
        }).join("\n")
    };
}
