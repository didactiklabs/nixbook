pragma Singleton
import Quickshell

Singleton {
    id: root

    /**
     * Returns the domain of the passed in url or null
     * @param { string } url
     * @returns { string| null }
     */
    function getDomain(url) {
        const match = url.match(/^(?:https?:\/\/)?(?:www\.)?([^\/]+)/);
        return match ? match[1] : null;
    }

    /**
     * Escapes single quotes in shell commands
     * @param { string } str
     * @returns { string }
     */
    function shellSingleQuoteEscape(str) {
        return String(str)
        // .replace(/\\/g, '\\\\')
        .replace(/'/g, "'\\''");
    }

    /**
     * Whether a string has markup that would make a rich/styled text view
     * fetch something remote: a tag (other than a link) with an attribute or
     * CSS url() pointing at http(s):// or //, e.g. a tracking <img src>.
     * Cheap for the usual string (no "<" or no "//").
     * @param { string } str
     * @returns { boolean }
     */
    function hasRemoteMarkup(str) {
        const s = String(str ?? "");
        if (s.indexOf("<") < 0 || s.indexOf("//") < 0)
            return false;
        return /<(?!a[\s>])[a-z][^>]*?(?:=|url\()\s*["']?\s*(?:https?:)?\/\//i.test(s)
            || /url\(\s*["']?\s*(?:https?:)?\/\//i.test(s);
    }

    function fenceLanguage(info) {
        return (info ?? "").trim().split(/\s+/)[0];
    }

    /**
     * Splits markdown blocks into three different types: text, think, and code.
     * @param { string } markdown
     * @returns {Array<{type: "text" | "think" | "code", content: string, lang?: string, completed?: boolean}>}
     */
    function splitMarkdownBlocks(markdown) {
        markdown = markdown ?? ""; // a message being cleared can render once more
        // (The fence's language is anything: c++, objective-c, "bash title=x".)
        const regex = /```([^\n`]*)\n([\s\S]*?)```|<think>([\s\S]*?)<\/think>/g;
        /**
         * @type {{type: "text" | "think" | "code"; content: string; lang: string | undefined; completed: boolean | undefined}[]}
         */
        let result = [];
        let lastIndex = 0;
        let match;
        while ((match = regex.exec(markdown)) !== null) {
            if (match.index > lastIndex) {
                const text = markdown.slice(lastIndex, match.index);
                if (text.trim()) {
                    result.push({
                        type: "text",
                        content: text
                    });
                }
            }
            if (match[0].startsWith('```')) {
                if (match[2] && match[2].trim()) {
                    result.push({
                        type: "code",
                        lang: fenceLanguage(match[1]),
                        content: match[2],
                        completed: true
                    });
                }
            } else if (match[0].startsWith('<think>')) {
                if (match[3] && match[3].trim()) {
                    result.push({
                        type: "think",
                        content: match[3],
                        completed: true
                    });
                }
            }
            lastIndex = regex.lastIndex;
        }
        // Handle any remaining text after the last match
        if (lastIndex < markdown.length) {
            const text = markdown.slice(lastIndex);
            // Check for unfinished <think> block
            const thinkStart = text.indexOf('<think>');
            const codeStart = text.indexOf('```');
            if (thinkStart !== -1 && (codeStart === -1 || thinkStart < codeStart)) {
                const beforeThink = text.slice(0, thinkStart);
                if (beforeThink.trim()) {
                    result.push({
                        type: "text",
                        content: beforeThink
                    });
                }
                const thinkContent = text.slice(thinkStart + 7);
                if (thinkContent.trim()) {
                    result.push({
                        type: "think",
                        content: thinkContent,
                        completed: false
                    });
                }
            } else if (codeStart !== -1) {
                const beforeCode = text.slice(0, codeStart);
                if (beforeCode.trim()) {
                    result.push({
                        type: "text",
                        content: beforeCode
                    });
                }
                // Try to detect language after ```
                const codeLangMatch = text.slice(codeStart + 3).match(/^([^\n`]*)\n/);
                let lang = "";
                let codeContentStart = codeStart + 3;
                if (codeLangMatch) {
                    lang = fenceLanguage(codeLangMatch[1]);
                    codeContentStart += codeLangMatch[0].length;
                } else if (text[codeStart + 3] === '\n') {
                    codeContentStart += 1;
                }
                const codeContent = text.slice(codeContentStart);
                if (codeContent.trim()) {
                    result.push({
                        type: "code",
                        lang,
                        content: codeContent,
                        completed: false
                    });
                }
            } else if (text.trim()) {
                result.push({
                    type: "text",
                    content: text
                });
            }
        }
        // console.log(JSON.stringify(result, null, 2));
        return root.splitImageLines(root.mergeThinking(result));
    }

    // Thinking and tool calls in a row are one block, its `parts` the ones it
    // is made of: a turn of ten calls was ten "Thought" rows.
    function mergeThinking(blocks) {
        const out = [];
        for (const block of blocks) {
            const last = out[out.length - 1];
            if (block.type !== "think") out.push(block);
            else if (last?.type !== "think") out.push(Object.assign({}, block, { parts: [block.content] }));
            else {
                last.parts.push(block.content);
                last.content = last.parts.map(p => p.trim()).join("\n\n");
                last.completed = block.completed;
            }
        }
        return out;
    }

    // A markdown text's web links in a colour of their own: Qt draws them in
    // the application's, unreadable on a card with its own background. Not
    // in code, where nothing is a link.
    function colorLinks(markdown, color) {
        return markdown.split(/(`+[^`]*`+)/).map((part, i) => i % 2 === 1 ? part
            : part.replace(/(!?)\[([^\]\n]*)\]\((https?:[^\s)"<>]*(?:\([^\s)"<>]*\)[^\s)"<>]*)*)\)|(^|[\s(])(https?:\/\/[^\s<>"`]*[^\s<>"`.,;:!?)\]'])/g, (all, image, text, url, lead, bare) => {
                if (image) return all;
                const target = url ?? bare;
                return `${lead ?? ""}<a href="${target.replace(/&/g, "&amp;")}"><span style="color:${color};">${text || target.replace(/&/g, "&amp;")}</span></a>`;
            })).join("");
    }

    // An answer's images that are on the web shown as links: rendering one
    // would fetch it, and a prompt injection could put what it read in its
    // URL.
    function withoutRemoteImages(markdown) {
        return markdown
            .replace(/!\[([^\]]*)\]\((\s*<?(?:https?|ftp):[^)]*)\)/gi, (m, alt, target) => `[${alt || target.trim()}](${target})`)
            .replace(/<img\b/gi, "&lt;img");
    }

    // A line of a text block that is only a local picture, ![alt](/path.png)
    // or ![alt](~/…), becomes an image block (MessageImageBlock: the picture
    // at the panel's width): DAI's make_image drawings, a screenshot, a file.
    // A picture on the web stays a link (MessageTextBlock.withoutRemoteImages).
    function splitImageLines(blocks) {
        const out = [];
        for (const block of blocks) {
            if (block.type !== "text" || block.content.indexOf("![") === -1) {
                out.push(block);
                continue;
            }
            // Here, not a property: a RegExp kept in a `var` property becomes
            // a QRegularExpression (no .source, no exec).
            const re = /^[ \t]*!\[([^\]\n]*)\]\(\s*<?((?:file:\/\/)?(?:\/|~\/)[^)<>\n]*?\.(?:png|jpe?g|webp|gif|bmp|svg))>?\s*\)[ \t]*$/gim;
            let last = 0, m;
            while ((m = re.exec(block.content)) !== null) {
                const before = block.content.slice(last, m.index);
                if (before.trim()) out.push({ type: "text", content: before });
                out.push({ type: "image", alt: m[1].trim(), path: m[2].replace(/^file:\/\//, ""), content: m[0] });
                last = re.lastIndex;
            }
            const rest = block.content.slice(last);
            if (rest.trim()) out.push({ type: "text", content: rest });
        }
        return out;
    }

    /**
     * Cleans up a music title by removing bracketed and special characters.
     * @param { string } title
     * @returns { string }
     */
    function cleanMusicTitle(title) {
        if (!title)
            return "";
        // Brackets
        title = title.replace(/^ *\([^)]*\) */g, " "); // Round brackets
        title = title.replace(/^ *\[[^\]]*\] */g, " "); // Square brackets
        title = title.replace(/^ *\{[^\}]*\} */g, " "); // Curly brackets
        // Japenis brackets
        title = title.replace(/^ *【[^】]*】/, ""); // Touhou
        title = title.replace(/^ *《[^》]*》/, ""); // ??
        title = title.replace(/^ *「[^」]*」/, ""); // OP/ED thingie
        title = title.replace(/^ *『[^』]*』/, ""); // OP/ED thingie

        return title.trim();
    }

    /**
     * Converts seconds to a friendly time string (e.g. 1:23 or 1:02:03).
     * @param { number } seconds
     * @returns { string }
     */
    function friendlyTimeForSeconds(seconds) {
        if (isNaN(seconds) || seconds < 0)
            return "0:00";
        seconds = Math.floor(seconds);
        const h = Math.floor(seconds / 3600);
        const m = Math.floor((seconds % 3600) / 60);
        const s = seconds % 60;
        if (h > 0) {
            return `${h}:${m.toString().padStart(2, '0')}:${s.toString().padStart(2, '0')}`;
        } else {
            return `${m}:${s.toString().padStart(2, '0')}`;
        }
    }

    /**
     * Escapes HTML special characters in a string.
     * @param { string } str
     * @returns { string }
     */
    function escapeHtml(str) {
        if (typeof str !== 'string')
            return str;
        return str.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;').replace(/'/g, '&#39;');
    }

    /**
     * The web links in plain text (http://, https:// or www.), without the
     * punctuation that usually ends a sentence after them.
     * @param { string } str
     * @returns { {start: number, end: number, text: string, url: string}[] }
     */
    function findUrls(str) {
        const s = String(str ?? "");
        const found = [];
        const re = /(?:https?:\/\/|www\.)[^\s<>"]+/gi;
        let m;
        while ((m = re.exec(s)) !== null) {
            // The sentence's own punctuation after it; a ")" stays when the
            // link opened it (…/wiki/Nix_(package_manager)).
            let text = m[0];
            while (/[.,;:!?')\]]$/.test(text)
                    && !(text.endsWith(")") && text.split("(").length >= text.split(")").length))
                text = text.slice(0, -1);
            if (text.length === 0)
                continue;
            found.push({
                start: m.index,
                end: m.index + text.length,
                text: text,
                url: /^www\./i.test(text) ? `https://${text}` : text
            });
        }
        return found;
    }

    /**
     * Plain text as Text.StyledText with its web links as <a> tags (the
     * rest escaped, newlines as <br>). The links to `hoveredUrl` are drawn in
     * `hoverColor` (hover feedback).
     * @param { string } str
     * @param { string } hoveredUrl
     * @param { color } hoverColor
     * @returns { string }
     */
    function linkify(str, hoveredUrl = "", hoverColor = "") {
        const s = String(str ?? "");
        const esc = t => t.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
        let out = "";
        let last = 0;
        for (const link of findUrls(s)) {
            // StyledText takes attribute values as they are (no entities);
            // findUrls never includes a quote or angle bracket.
            const label = (hoveredUrl && link.url === hoveredUrl) ? `<font color="${hoverColor}">${esc(link.text)}</font>` : esc(link.text);
            out += esc(s.slice(last, link.start)) + `<a href="${link.url}">${label}</a>`;
            last = link.end;
        }
        return (out + esc(s.slice(last))).replace(/\n/g, "<br>");
    }

    /**
     * Cleans a cliphist entry by removing leading digits and tab.
     * @param { string } str
     * @returns { string }
     */
    function cleanCliphistEntry(str: string): string {
        return str.replace(/^\d+\t/, "");
    }

    /**
     * Checks if any substring in the list is contained in the string.
     * @param { string } str
     * @param { string[] } substrings
     * @returns { boolean }
     */
    function stringListContainsSubstring(str, substrings) {
        for (let i = 0; i < substrings.length; ++i) {
            if (str.includes(substrings[i])) {
                return true;
            }
        }
        return false;
    }

    /**
     * Removes the given prefix from the string if present.
     * @param { string } str
     * @param { string } prefix
     * @returns { string }
     */
    function cleanPrefix(str, prefix) {
        if (str.startsWith(prefix)) {
            return str.slice(prefix.length);
        }
        return str;
    }

    /**
     * Removes the first matching prefix from the string if present.
     * @param { string } str
     * @param { string[] } prefixes
     * @returns { string }
     */
    function cleanOnePrefix(str, prefixes) {
        for (let i = 0; i < prefixes.length; ++i) {
            if (str.startsWith(prefixes[i])) {
                return str.slice(prefixes[i].length);
            }
        }
        return str;
    }

}
