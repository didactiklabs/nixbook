pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common.functions

Singleton {
    id: root
    property string filePath: Directories.shellConfigPath
    property alias options: configOptionsJsonAdapter
    property bool ready: false

    // One-time migrations of values an older default wrote into config.json
    // (the shell writes the whole default tree there on first run), once both
    // it and the persistent state are loaded.
    readonly property bool migrationsReady: root.ready && Persistent.ready
    onMigrationsReadyChanged: {
        if (!root.migrationsReady) return;
        const done = Persistent.states.migrations;
        // screenSnip.savePath used to default to "" (copy only): save to
        // ~/Pictures/Screenshots like niri. Once, so clearing it again sticks.
        if (!done.screenshotSavePath) {
            if (root.options.screenSnip.savePath === "" && !NixManaged.isPinned("screenSnip.savePath"))
                root.options.screenSnip.savePath = "~/Pictures/Screenshots";
            done.screenshotSavePath = true;
        }
        // The UI font used to default to Google Sans Flex: Inter (the
        // closest free face to Apple's SF Pro) with the Liquid Glass look.
        // Only the keys still at the old default, once.
        if (!done.interFont) {
            const fonts = root.options.appearance.fonts;
            for (const key of ["main", "title", "numbers"]) {
                if (fonts[key] === "Google Sans Flex" && !NixManaged.isPinned("appearance.fonts." + key))
                    fonts[key] = "Inter Variable";
            }
            done.interFont = true;
        }
        // apps.* used to default to KDE's kcmshell6 and a Hyprland script, none
        // of which is installed, so the Wi-Fi/Bluetooth/volume "Details"
        // buttons did nothing. Replace only those dead commands.
        if (!done.appCommands) {
            const apps = root.options.apps;
            const replace = (key, isDead, value) => {
                if (isDead(apps[key] ?? "") && !NixManaged.isPinned("apps." + key))
                    apps[key] = value;
            };
            const kcm = cmd => cmd.startsWith("kcmshell6 ");
            replace("bluetooth", kcm, "overskride");
            replace("network", kcm, "nm-connection-editor");
            replace("networkEthernet", kcm, "nm-connection-editor");
            replace("volumeMixer", cmd => cmd.includes("/.config/hypr/"), "pavucontrol-qt || pavucontrol");
            done.appCommands = true;
        }
        // The side panel button's icon used to default to Gemini's, whose
        // icon is gone: Claude's.
        if (!done.sidebarIconNoGemini) {
            if (root.options.custom.distroIcon === "google-gemini-symbolic" && !NixManaged.isPinned("custom.distroIcon"))
                root.options.custom.distroIcon = "spark-symbolic";
            done.sidebarIconNoGemini = true;
        }
        // notifications.deduplicate.window used to default to 120 s, but
        // KDE Connect's copy of a Discord message can lag the desktop one by
        // up to ~17 min: every later copy got through. Raise the old default.
        if (!done.dedupWindow) {
            const dedup = root.options.notifications.deduplicate;
            if (dedup.window === 120 && !NixManaged.isPinned("notifications.deduplicate.window"))
                dedup.window = 1800;
            done.dedupWindow = true;
        }
        // Jellyfin joined the servers that start off until set up: a
        // config.json written before it has the old list, which would turn it
        // on unasked. Once, so turning it on afterwards sticks.
        if (!done.jellyfinOff) {
            const claudeCode = root.options.ai.claudeCode;
            const off = Array.from(claudeCode.mcpServersOff ?? []);
            if (!off.includes("jellyfin") && (root.options.ai.jellyfin.url ?? "") === ""
                    && !NixManaged.isPinned("ai.claudeCode.mcpServersOff"))
                claudeCode.mcpServersOff = [...off, "jellyfin"];
            done.jellyfinOff = true;
        }
        // Seerr too: off until set up (an older list doesn't have it).
        if (!done.seerrOff) {
            const claudeCode = root.options.ai.claudeCode;
            const off = Array.from(claudeCode.mcpServersOff ?? []);
            if (!off.includes("seerr") && (root.options.ai.seerr.url ?? "") === ""
                    && !NixManaged.isPinned("ai.claudeCode.mcpServersOff"))
                claudeCode.mcpServersOff = [...off, "seerr"];
            done.seerrOff = true;
        }
        // nixbook-meta's model names (small, main, big: its provider's
        // routing) left in a config.json: Claude Code knows none of them
        // ("There's an issue with the selected model (small)"), so the
        // equalizer agent and the fixer failed at once. Claude's own.
        if (!done.metaModels) {
            const claude = { small: "haiku", main: "sonnet", big: "opus" };
            for (const key of ["equalizer.agentModel", "ai.improve.model", "ai.claudeCode.model", "ai.claudeCode.memoryModel"]) {
                const parts = key.split(".");
                const parent = parts.slice(0, -1).reduce((o, k) => o?.[k], root.options);
                const name = parts[parts.length - 1];
                const value = String(parent?.[name] ?? "").toLowerCase();
                if (parent && claude[value] && !NixManaged.isPinned(key)) parent[name] = claude[value];
            }
            done.metaModels = true;
        }
        // The bar and dock defaults became nixbook's own (totoro's bar, the
        // dock on with Dolphin, kitty and Zen). A config.json written before
        // holds the old built-ins: replace a value only while it still is the
        // old default (one chosen in the menu stays), never one set in Nix.
        if (!done.barDockDefaults) {
            const same = (a, b) => JSON.stringify(Array.isArray(a) ? Array.from(a) : a) === JSON.stringify(b);
            const old = {
                "bar.cornerStyle": 0,
                "bar.layouts.middleLayout": ["clockWidget"],
                "bar.layouts.rightLayout": ["sysTray", "utilButtons", "systemIcons", "powerButton"],
                "bar.utilButtons.showScreenSnip": true,
                "bar.utilButtons.showColorPicker": true,
                "bar.utilButtons.showMicToggle": false,
                "bar.utilButtons.showWallpaperToggle": true,
                "bar.utilButtons.showScreenRecord": false,
                "bar.workspaces.shown": 10,
                "bar.workspaces.numberMap": ["1", "2"],
                "bar.indicators.notifications.showUnreadCount": false,
                "dock.enable": false,
                "dock.showPinButton": true,
                "dock.showAppsButton": true,
                "dock.monochromeIcons": true,
                "dock.pinnedApps": ["org.kde.dolphin", "kitty"]
            };
            const now = {
                "bar.cornerStyle": 1,
                "bar.layouts.middleLayout": ["clockWidget", "media", "kdeConnect", "resources", "anthropicUsage"],
                "bar.layouts.rightLayout": ["sysTray", "utilButtons", "systemIcons", "vpnStatus", "desktopControl", "batteryIndicator", "updatesCount"],
                "bar.utilButtons.showScreenSnip": false,
                "bar.utilButtons.showColorPicker": false,
                "bar.utilButtons.showMicToggle": true,
                "bar.utilButtons.showWallpaperToggle": false,
                "bar.utilButtons.showScreenRecord": true,
                "bar.workspaces.shown": 5,
                "bar.workspaces.numberMap": [],
                "bar.indicators.notifications.showUnreadCount": true,
                "dock.enable": true,
                "dock.showPinButton": false,
                "dock.showAppsButton": false,
                "dock.monochromeIcons": false,
                "dock.pinnedApps": ["org.kde.dolphin", "kitty", "zen-twilight"]
            };
            for (const key in old) {
                const parts = key.split(".");
                const parent = parts.slice(0, -1).reduce((o, k) => o?.[k], root.options);
                const name = parts[parts.length - 1];
                if (parent && same(parent[name], old[key]) && !NixManaged.isPinned(key)) parent[name] = now[key];
            }
            done.barDockDefaults = true;
        }
        // Dux Files took Dolphin's place: its dock pin too, wherever it was
        // in the row (not when the pins are set in Nix).
        if (!done.duxFiles) {
            const pins = Array.from(root.options.dock?.pinnedApps ?? []);
            const at = pins.indexOf("org.kde.dolphin");
            if (at >= 0 && !NixManaged.isPinned("dock.pinnedApps")) {
                pins[at] = "dev.duxlabs.files";
                root.options.dock.pinnedApps = pins.filter((p, i) => pins.indexOf(p) === i);
            }
            done.duxFiles = true;
        }
        // The bar's built-in look became Hug with no group backgrounds (the
        // Liquid Glass bar, khoa's choice, 2026-11-28): a config.json still at
        // the former built-ins (Float, pills) moves to it once; a value
        // chosen in the menu or set in Nix stays.
        if (!done.barHugDefaults) {
            const bar = root.options.bar;
            if (bar.cornerStyle === 1 && !NixManaged.isPinned("bar.cornerStyle"))
                bar.cornerStyle = 0;
            if (bar.borderless === "pills" && !NixManaged.isPinned("bar.borderless"))
                bar.borderless = "transparent";
            done.barHugDefaults = true;
        }
        // The bar's system icons are separate buttons and no longer open the
        // right panel: the bell (notificationButton) does, right after them,
        // in a layout saved before it; not when the layout is set in Nix.
        if (!done.notificationButton) {
            const layouts = root.options.bar?.layouts;
            for (const side of ["leftLayout", "middleLayout", "rightLayout"]) {
                const list = layouts ? Array.from(layouts[side] ?? []) : [];
                const at = list.indexOf("systemIcons");
                if (at >= 0 && !list.includes("notificationButton") && !NixManaged.isPinned(`bar.layouts.${side}`)) {
                    list.splice(at + 1, 0, "notificationButton");
                    layouts[side] = list;
                }
            }
            done.notificationButton = true;
        }
        // Learning Japanese: the levels (1 romaji … 4 Japanese) became one
        // switch with romaji under the text: any level turns it on.
        if (!done.japaneseSwitch) {
            const ja = root.options.language.japanese;
            if (ja.level > 0 && !NixManaged.isPinned("language.japanese.enable"))
                ja.enable = true;
            ja.level = 0;
            done.japaneseSwitch = true;
        }
        // Learning Japanese: the peek button (japanesePeek, invisible while
        // not learning) after the bell in a layout saved before it; not when
        // the layout is set in Nix.
        if (!done.japanesePeek) {
            const layouts = root.options.bar?.layouts;
            for (const side of ["leftLayout", "middleLayout", "rightLayout"]) {
                const list = layouts ? Array.from(layouts[side] ?? []) : [];
                let at = list.indexOf("notificationButton");
                if (at < 0) at = list.indexOf("systemIcons");
                if (at >= 0 && !list.includes("japanesePeek") && !NixManaged.isPinned(`bar.layouts.${side}`)) {
                    list.splice(at + 1, 0, "japanesePeek");
                    layouts[side] = list;
                    break;
                }
            }
            done.japanesePeek = true;
        }
        // Music recognition was removed: its bar widget leaves the layouts
        // saved with it (a Loader would look for a file that is gone).
        if (!done.musicRecognitionRemoved) {
            const layouts = root.options.bar?.layouts;
            for (const side of ["leftLayout", "middleLayout", "rightLayout"]) {
                const list = layouts ? Array.from(layouts[side] ?? []) : [];
                if (list.includes("musicRecognition") && !NixManaged.isPinned(`bar.layouts.${side}`))
                    layouts[side] = list.filter(w => w !== "musicRecognition");
            }
            done.musicRecognitionRemoved = true;
        }
        // The mesh was removed: its bar widget leaves the saved layouts too.
        if (!done.meshRemoved) {
            const layouts = root.options.bar?.layouts;
            for (const side of ["leftLayout", "middleLayout", "rightLayout"]) {
                const list = layouts ? Array.from(layouts[side] ?? []) : [];
                if (list.includes("mesh") && !NixManaged.isPinned(`bar.layouts.${side}`))
                    layouts[side] = list.filter(w => w !== "mesh");
            }
            done.meshRemoved = true;
        }
        // The Widgets quick toggle (a peek at the desktop widgets over the
        // windows) joins a toggle grid saved before it existed (last); not
        // when the grid is set in Nix.
        if (!done.widgetsPeekToggle) {
            const android = root.options.sidebar?.quickToggles?.android;
            const toggles = android ? Array.from(android.toggles ?? []) : null;
            if (toggles && !toggles.some(t => t?.type === "widgetsPeek")
                    && !NixManaged.isPinned("sidebar.quickToggles.android.toggles")) {
                toggles.push({ size: 1, type: "widgetsPeek" });
                android.toggles = toggles;
            }
            done.widgetsPeekToggle = true;
        }
        // The right panel became narrower: four columns of toggles (two
        // named ones a row) where it still had the old built-in five.
        if (!done.panelFourColumns) {
            const android = root.options.sidebar?.quickToggles?.android;
            if (android?.columns === 5 && !NixManaged.isPinned("sidebar.quickToggles.android.columns"))
                android.columns = 4;
            done.panelFourColumns = true;
        }
        // The chat's panel became a window: the corner that opened it still does.
        if (!done.chatWindow) {
            const corner = root.options.sidebar?.cornerOpen;
            for (const key of ["bottomLeftAction", "bottomRightAction"])
                if (corner?.[key] === "sidebarLeftOpen" && !NixManaged.isPinned(`sidebar.cornerOpen.${key}`))
                    corner[key] = "chatWindowOpen";
            done.chatWindow = true;
        }
        // The bar made quieter: the chat's star (the robot opens both), the
        // network speed (in the resources' popup) and the power button (Mod+L,
        // the right panel) go, what plays comes, where the layout was still the
        // built-in one. The right panel's VPN and phone tiles, which open
        // those widgets' panels while they are hidden.
        if (!done.quietBar) {
            const same = (a, b) => JSON.stringify(Array.from(a ?? [])) === JSON.stringify(b);
            const l = root.options.bar?.layouts;
            if (l && same(l.leftLayout, ["launcherButton", "workspaces", "activeWindow", "leftSidebarButton"])
                    && same(l.middleLayout, ["clockWidget", "kdeConnect", "resources", "networkSpeed", "anthropicUsage"])
                    && same(l.rightLayout, ["sysTray", "utilButtons", "systemIcons", "notificationButton", "japanesePeek", "vpnStatus", "desktopControl", "batteryIndicator", "powerButton", "updatesCount"])
                    && !["leftLayout", "middleLayout", "rightLayout"].some(side => NixManaged.isPinned(`bar.layouts.${side}`))) {
                l.leftLayout = ["launcherButton", "workspaces", "activeWindow"];
                l.middleLayout = ["clockWidget", "media", "kdeConnect", "resources", "anthropicUsage"];
                l.rightLayout = ["sysTray", "utilButtons", "systemIcons", "notificationButton", "japanesePeek", "vpnStatus", "desktopControl", "batteryIndicator", "updatesCount"];
            }
            const android = root.options.sidebar?.quickToggles?.android;
            const toggles = android ? Array.from(android.toggles ?? []).filter(t => t).map(t => Object.assign({}, t)) : null;
            if (toggles && !NixManaged.isPinned("sidebar.quickToggles.android.toggles")) {
                // Four tiles fill the last row of the built-in grid.
                const end = toggles.slice(-2);
                if (end[0]?.type === "nightLight" && end[1]?.type === "widgetsPeek") end[0].size = 1;
                for (const type of ["vpn", "phone"])
                    if (!toggles.some(t => t.type === type)) toggles.push({ size: 1, type: type });
                android.toggles = toggles;
            }
            done.quietBar = true;
        }
        // The Updates tile: a check by hand while the bar's icon is hidden.
        if (!done.updatesTile) {
            const android = root.options.sidebar?.quickToggles?.android;
            const toggles = android ? Array.from(android.toggles ?? []) : null;
            if (toggles && !toggles.some(t => t?.type === "updates") && !NixManaged.isPinned("sidebar.quickToggles.android.toggles"))
                android.toggles = [...toggles, { size: 1, type: "updates" }];
            done.updatesTile = true;
        }
    }
    property int readWriteDelay: 50 // milliseconds
    property bool blockWrites: false

    function setNestedValue(nestedKey, value) {
        let keys = nestedKey.split(".");
        let obj = root.options;

        // Traverse (creating missing objects) down to the parent
        for (let i = 0; i < keys.length - 1; ++i) {
            if (!obj[keys[i]] || typeof obj[keys[i]] !== "object") {
                obj[keys[i]] = {};
            }
            obj = obj[keys[i]];
        }

        // Convert value to correct type using JSON.parse when safe
        let convertedValue = value;
        if (typeof value === "string") {
            let trimmed = value.trim();
            if (trimmed === "true" || trimmed === "false" || !isNaN(Number(trimmed))) {
                try {
                    convertedValue = JSON.parse(trimmed);
                } catch (e) {
                    convertedValue = value;
                }
            }
        }

        obj[keys[keys.length - 1]] = convertedValue;
    }

    // Save soon. Assigning a list property doesn't emit the adapter's
    // update (so nothing would be written): call this after one.
    function save() {
        fileWriteTimer.restart();
    }

    // Re-read config.json now (Home Manager activation rewrites it; see
    // NixManaged's `nixManaged reload` IPC).
    function reloadFile() {
        configFileView.reload();
    }

    Timer {
        id: fileReloadTimer
        interval: root.readWriteDelay
        repeat: false
        onTriggered: {
            configFileView.reload()
        }
    }

    Timer {
        id: fileWriteTimer
        interval: root.readWriteDelay
        repeat: false
        onTriggered: {
            configFileView.writeAdapter()
        }
    }

    FileView {
        id: configFileView
        path: root.filePath
        watchChanges: true
        blockWrites: root.blockWrites
        onFileChanged: fileReloadTimer.restart()
        onAdapterUpdated: {
            fileWriteTimer.restart();
            NixManaged.scheduleEnforce(); // pinned (Nix) settings can't drift
        }
        onLoaded: {
            Themes.migrate();
            root.ready = true;
            NixManaged.scheduleEnforce();
        }
        onLoadFailed: error => {
            if (error == FileViewError.FileNotFound) {
                writeAdapter();
            }
        }

        JsonAdapter {
            id: configOptionsJsonAdapter

            property string panelFamily: "ii" // "ii", "waffle"

            property JsonObject policies: JsonObject {
                property int ai: 1 // 0: No | 1: Yes | 2: Local
            }

            // Agent mode (EqualizerAutoService): each new song, a short
            // Claude Code task sets the equalizer for it (Auto goes off).
            property JsonObject equalizer: JsonObject {
                property bool agent: false
                property string agentModel: "haiku" // claude --model ("" = Claude Code's default)
                // The window's look: false = the theme's (its palette and
                // frame), true = tinted from the album art over the blurred cover.
                property bool albumColors: false
            }

            property JsonObject ai: JsonObject {
                property string systemPrompt: "## Style\n- Use casual tone, don't be formal!\n- Always be brief and to the point, unless asked otherwise\n- Don't repeat the user's question\n- Be approachable: Avoid using overly complicated, domain-specific terms and provide analogies when asked to explain a concept\n\n## Context (ignore when irrelevant)\n- You are a helpful and inspiring sidebar assistant on a {DISTRO} Linux system\n- Desktop environment: {DE}\n- Current date & time: {DATETIME}\n- Focused app: {WINDOWCLASS}\n\n## Presentation\n- Use Markdown features in your response: \n  - **Bold** text to **highlight keywords** in your response\n  - **Split long information into small sections** with h2 headers and a relevant emoji at the start of it (for example `## 🐧 Linux`). Bullet points are preferred over long paragraphs, unless you're offering writing support or instructed otherwise by the user.\n- Asked to compare different options? You should firstly use a table to compare the main aspects, then elaborate or include relevant comments from online forums *after* the table. Make sure to provide a final recommendation for the user's use case!\n- Write mathematical and scientific notations in plain text with Unicode symbols (x², √2, ½, ∫, →): LaTeX isn't rendered here.\n\nThanks!\n"
                property string tool: "functions" // search, functions, or none
                // Append this machine's context to the system prompt: what its
                // Nix configuration sets up (~/.config/nixbook-shell/
                // system-context.md, generated by the Home Manager module) and a
                // summary of the shell's live settings. Sent to the chosen
                // provider with every request.
                property bool includeSystemContext: true
                // A notification when Claude finishes a turn while the side
                // panel is closed ("waiting for you" when it ends on a question).
                property bool notifyWhenDone: true
                // The side panel's conversations, saved as they go (Ai.qml):
                // deleted keepDays days after their last message (0: kept
                // for good), unless pinned.
                property JsonObject history: JsonObject {
                    property int keepDays: 30
                }
                // The side panel's "From Claude" tab closes after this many
                // minutes left alone, its thread kept in the history (0: stays).
                property int claudeThreadIdleMinutes: 30
                // The folders AI agents may read (absolute, or ~/…), read-only:
                // the side panel's Claude (Claude Code --add-dir; no file tools
                // at all without any). None by default: no access to the
                // user's files unless allowed here.
                property list<string> allowedFolders: []
                // The folders the side panel's Claude may also write (Edit,
                // Write, and its sandboxed command line). Not the home itself
                // or /. None by default.
                property list<string> writableFolders: []
                // Claude through Claude Code (`claude -p`, the user's own
                // Claude login): the "Claude" model, with the desktop tools
                // (nixbook-desktop-mcp) unless the tool is "none".
                property JsonObject claudeCode: JsonObject {
                    property string command: "" // empty: `claude` on PATH, ~/.local/bin, the Nix profiles
                    // Sonnet at low effort: driving the desktop is many short
                    // steps, each waiting on the model's thinking.
                    property string model: "sonnet" // empty: Claude Code's default; "opus", "haiku"
                    property string effort: "low" // --effort: low, medium, high; empty: Claude Code's default
                    // Tools it may use besides the desktop ones; others (Bash,
                    // Edit, Write…) are refused. The file tools (Read, Glob,
                    // Grep) aren't taken from here: ai.allowedFolders gives them.
                    property list<string> allowedTools: ["WebSearch", "WebFetch"]
                    // The claude.ai connectors of the Claude account (Gmail,
                    // Calendar, Drive…), all their tools allowed.
                    property bool connectors: false
                    // The command line: Bash for Claude in the side panel (never
                    // terminal windows). Asks before changing anything.
                    property bool commandLine: false
                    // Its commands confined to ai.allowedFolders (read) and
                    // ai.writableFolders (write) by Claude Code's sandbox
                    // (bubblewrap).
                    property bool commandLineFolders: true
                    // Code mode (after Cloudflare's): Claude Code gets one
                    // tool, run_script, whose description is every tool's
                    // signature, and writes scripts calling them; the other
                    // MCP servers are reached from those scripts only.
                    property bool codeMode: true
                    // The MCP servers of assistant-mcp.json (assistant.mcpServers:
                    // mcp-nixos, the music apps, LinkedIn…) turned off
                    // in Settings > Assistant. LinkedIn starts off: it acts
                    // on the user's account, and LinkedIn may restrict
                    // accounts using automation. Jellyfin and Seerr, until
                    // they are set up (ai.jellyfin, ai.seerr).
                    property list<string> mcpServersOff: ["linkedin", "jellyfin", "seerr"]
                    // claude.ai connectors DAI doesn't get (their rules:
                    // "mcp__claude_ai_Trek"): each connector's tool names
                    // are sent with every message, used or not.
                    property list<string> connectorsOff: []
                    // Claude speaks as the computer itself, its hardware,
                    // OS and kernel read live (system_info).
                    property bool asComputer: true
                    // The memory pass: once a chat goes quiet, a small model
                    // reads it and saves what is worth keeping about the user
                    // (personal memory), without being asked.
                    property bool autoMemory: true
                    property string memoryModel: "haiku"
                }
                // The Jellyfin library the side panel's Claude can use, and play
                // from (jellyfin-mcp, in assistant.mcpServers): its server, the
                // user it acts for (empty: the first administrator), and
                // optionally a file holding the API key. Otherwise the key is
                // the one saved in Settings > Assistant, kept in the
                // keyring (secret-tool, service=jellyfin-mcp), never in this
                // file; the player's (jellyfin-mpv-shim's) login is its own
                // (~/.config/jellyfin-mpv-shim/users.json).
                property JsonObject jellyfin: JsonObject {
                    property string url: ""
                    property string user: ""
                    // The most this computer's player (jellyfin-mpv-shim) streams
                    // from a server it doesn't see on the local network, in
                    // Mbit/s; more is transcoded by the server. 0: no limit (the
                    // files played as they are). Written into the player's own
                    // settings by `jellyfin-mcp shim-bitrate` (services/Jellyfin.qml).
                    property int maxBitrateMbps: 0
                    property string apiKeyFile: ""
                }
                // The Seerr (Overseerr / Jellyseerr) the side panel's DAI can
                // request from (seerr-mcp, in assistant.mcpServers): its
                // server, who requests go out as (a user id, name or email;
                // empty: the key's own, the first administrator) and
                // optionally a file holding the API key. Otherwise the key is
                // the one saved in Settings > Assistant, kept in the
                // keyring (secret-tool, service=seerr-mcp), never in this
                // file. It works whatever the login methods (OIDC included).
                property JsonObject seerr: JsonObject {
                    property string url: ""
                    property string user: ""
                    property string apiKeyFile: ""
                }
                // The phone (kdeconnect-mcp, the "phone" server of
                // assistant.mcpServers): reading its texts, notifications
                // and contacts, beside sending, off until turned on.
                property JsonObject phone: JsonObject {
                    property bool readMessages: false
                }
                // The desktop agent speaking first, when it can help
                // (services/Initiative.qml): off until turned on; reading
                // notifications (what they say) is a step further, off too.
                // The privacy mask (desktop-mcp.py): private details swapped for
                // placeholders before a model reads them, back on this computer.
                // Screenshots too: about a second of OCR each, so a switch apart.
                property JsonObject privacy: JsonObject {
                    property bool mask: true
                    // People shown to the model as stable fake names (back to
                    // the real ones for the user and the tools), not ⟦Person N⟧.
                    property bool pseudonyms: true
                    property bool screenshots: false
                    // Words also private: a company, a project, an address.
                    property list<string> terms: []
                    // Strangers named often (a mail's sender, a chat's) become
                    // private after this many different mentions.
                    property bool learn: true
                    property int learnAfter: 3
                }
                // The smart clipboard (services/SmartClipboard.qml): what was
                // copied read in plain code, its action offered as chips for a
                // few seconds. `kinds`, each kind on or off; `knownLanguages`,
                // languages besides the interface's not to offer translating
                // from (e.g. ["en"]); `currency`, the one amounts convert to
                // ("" = from the language: USD, EUR, VND).
                property JsonObject clipboard: JsonObject {
                    property bool enable: true
                    property list<string> knownLanguages: []
                    property string currency: ""
                    property JsonObject kinds: JsonObject {
                        property bool tracking: true
                        property bool address: true
                        property bool date: true
                        property bool language: true
                        property bool error: true
                        property bool url: true
                        property bool phone: true
                        property bool email: true
                        property bool paragraph: true
                        property bool code: true
                        property bool amount: true
                    }
                }
                property JsonObject initiative: JsonObject {
                    property bool enable: false
                    property bool readNotifications: false
                    // Watches what is in front (app, window title) and learns
                    // what the user does from it, saying what it learned.
                    property bool curious: false
                    // Reacts to what the user just did (a download, a
                    // screenshot, a drive plugged in) with one-click help.
                    property bool reactions: false
                    // About once a day, news on what the user talks about
                    // most, searched on the web by the small model, with links.
                    property bool news: false
                    // Its quiet words wait while the user is deep in
                    // something (10 minutes at it), until a break.
                    property bool holdInFocus: true
                    // What the user did the last 15 minutes (windows, a
                    // failed command, an error copied), kept in memory only,
                    // sent with a question asked in the bubble, and a word on
                    // it when back from a break.
                    property bool recentContext: false
                    // A command failing again in a terminal (the shell hook
                    // writes it only while this is on): an "Explain it" chip.
                    property bool terminal: false
                    // An error or stack trace copied: an "Explain it" chip.
                    property bool clipboardErrors: false
                    // Every two days at most, a fix or feature of nixbook
                    // proposed from what it saw go wrong (only with fixes or
                    // features on, where the fixer is): yes files it.
                    property bool improveIdeas: true
                }
                // The routines the user asked agents for ("whenever the music
                // ends, play something", services/Routines.qml): run on their cue.
                property JsonObject routines: JsonObject {
                    property bool enable: true
                    // Routines learned from the usage habits: "off",
                    // "suggest" (asked first) or "auto" (strong ones on at once).
                    property string learn: "off"
                }
                // The trust ladder (services/Trust.qml): each kind of action
                // DAI takes in the side panel or the bubble asked first, done
                // and told after, or done silently; the user decides per kind.
                property JsonObject trust: JsonObject {
                    property bool enable: true
                }

                // The desktop agents' preferences (nixbook-desktop-mcp: every
                // agent, the side panel's DAI included), read by it from here
                // first, then from desktop-mcp.json (Nix: its safety rules,
                // which stay there) and its own defaults. Settings > AI
                // assistant. Agents can't change them (the shell's `settings`
                // IPC is refused to them).
                property JsonObject agents: JsonObject {
                    // The tool groups agents get: observe, screen, windows,
                    // input, shell, memory, personal, ui, pages.
                    property list<string> tools: ["observe", "screen", "windows", "input", "shell", "memory", "personal", "ui", "pages"]
                    // What speaks, pays or deletes in your name waits for your yes.
                    property bool askBeforeSending: true
                    property int actionsPerMinute: 120
                    // Screenshots sent to agents: the longest edge (pixels),
                    // "jpeg" or "png", the JPEG quality.
                    property int screenshotMaxEdge: 1280
                    property string screenshotFormat: "jpeg"
                    property int screenshotQuality: 80
                    // read_screen's tesseract languages ("eng", "eng+fra"…).
                    property string ocrLanguages: "eng"
                    // Desktop memory: the digest sent when an agent connects
                    // (characters), notes kept, the memory pass and its model.
                    property int memoryPromptChars: 1500
                    property int memoryMaxNotes: 100
                    property bool memoryLearn: true
                    property string memoryModel: "haiku"
                    // Personal memory (what you told agents about your life).
                    property int personalPromptChars: 900
                    property int personalMaxEntries: 200
                    property bool personalContacts: true
                    property string personalContactsAccount: ""
                    // When it speaks first: messages a day, minutes apart, the
                    // quiet hours ("22-8"), small-model calls a day.
                    property int initiativeMaxPerDay: 8
                    property int initiativeGapMinutes: 20
                    property string initiativeQuietHours: "22-8"
                    property int initiativeCallsPerDay: 30
                    // Routines that take judgment: Claude runs a day, model.
                    property int routineAgentPerDay: 20
                    property string routineModel: "haiku"
                    // Usage habits (when on): days kept, what agents get
                    // ("digest", "timeline", "off"), the weekly report, a
                    // theme used at the same hour ("suggest", "auto", "off"),
                    // apps opened at their usual time (desktop ids), music
                    // taste and its days kept.
                    property int habitsKeepDays: 28
                    property string habitsAgents: "digest"
                    property bool habitsWeeklyReport: true
                    property string habitsTheme: "suggest"
                    property list<string> habitsOpenAtUsualTime: []
                    property bool habitsMusic: true
                    property int habitsMusicKeepDays: 365
                }
                // The desktop agent fixing nixbook itself (services/SelfImprove.qml,
                // nixbook-improve): fixes and polish only, each a PR with its
                // changelog entry, merged when the user says so. Off until
                // turned on.
                property JsonObject improve: JsonObject {
                    property bool enable: false
                    property string model: "sonnet"
                    // Fixes started on its own per day ("Fix now" isn't counted).
                    property int perDay: 2
                    // A bigger change isn't a fix: refused.
                    property int maxFiles: 5
                    property int maxLines: 150
                    property real budgetUsd: 3
                    // Merged without asking once CI passes, when every file
                    // matches autoMergePaths (none of what agents may do).
                    property bool autoMerge: false
                    property list<string> autoMergePaths: ["docs/**", "**/*.md"]
                    // Every fix merged once CI passes, not only docs; what
                    // agents may do (sensitive files) still waits for the user.
                    property bool autoMergeFixes: false
                    // CI jobs whose failure isn't the code's (uploading to
                    // the binary cache): CI red only through them isn't a bug.
                    property list<string> ciIgnoreJobs: ["push-cache"]
                    property string repo: "" // empty: updates.repoUrl
                    // Features it builds, apart from the fixes: what the user
                    // asks for (request_feature, Settings) and fixes found too
                    // big. Same model and token; never merged on its own.
                    property JsonObject features: JsonObject {
                        property bool enable: false
                        property int perDay: 1
                        property int maxFiles: 15
                        property int maxLines: 600
                        property real budgetUsd: 8
                    }
                }
            }

            property JsonObject appearance: JsonObject {
                // The loading screen from the moment the session starts
                // (`nixbook-shell splash`, the nixbook-shell-splash user
                // service, which reads this before it starts) until the shell
                // is up: no black screen or half-drawn desktop after the login
                // screen. Takes effect at the next login.
                property JsonObject loadingScreen: JsonObject {
                    property bool early: true
                }
                // The theme (modules/common/themes.json, Themes.qml): "material"
                // (wallpaper colours) | "persona" | … Each theme with variants
                // has an object of its own below, named after its id, holding
                // at least `variant`.
                property string theme: "material"
                // A wallpaper per theme variant, put back when switching to it
                // (services/ThemeWallpapers.qml): "<theme>/<variant>=<path>"
                // (or "<theme>=<path>") entries. Strings: JsonAdapter saves a
                // changed list<string>, not a free-form object or list<var>.
                property bool wallpaperPerTheme: true
                property list<string> themeWallpapers: []
                // Same for the lock and login screens ("" / no entry: the lock
                // screen uses the desktop wallpaper, the login screen the lock
                // screen's).
                property list<string> themeLockWallpapers: []
                property list<string> themeLoginWallpapers: []
                // Persona art direction (Atlus): see modules/common/Persona.qml.
                property JsonObject persona: JsonObject {
                    // Legacy switch (before `theme`): true is migrated to
                    // theme "persona" on load (Themes.migrate). Not a Nix
                    // option (lib.nix legacyKeys).
                    property bool enable: false
                    property string variant: "p5" // p5 | p3r | p4 (Persona 4 Revival)
                    property bool palette: true   // replace the wallpaper palette
                    property bool motion: true    // snappy slam-in / overshoot animations
                    property bool shapes: true    // sharp corners, slanted frames, hard shadows
                    property bool halftone: true  // halftone texture on frames
                    property bool fonts: true     // condensed display font for titles
                }
                // Chiikawa theme: see modules/common/Chiikawa.qml.
                property JsonObject chiikawa: JsonObject {
                    property string variant: "chiikawa" // momonga | usagi | chiikawa
                    property bool palette: true   // the character's pastel palette
                    property bool motion: true    // bouncy animations
                    property bool shapes: true    // extra round corners
                    property bool fonts: true     // rounded titles (Nunito)
                    property bool mascot: true    // the character on panels and the loading screen
                }
                // Cyberpunk 2077 theme: see modules/common/Cyberpunk.qml.
                property JsonObject cyberpunk: JsonObject {
                    property string variant: "yellow" // yellow | red | cyan
                    property bool palette: true   // the neon-on-black palette
                    property bool motion: true    // sharp, snappy animations
                    property bool shapes: true    // near-square corners
                    property bool fonts: true     // condensed tech titles (Rajdhani)
                    property bool glitch: true    // RGB-split glitch and scanlines in the cut-in
                    property bool frames: true    // HUD frames behind the panels (CyberpunkFrame.qml)
                }
                // Studio Ghibli theme: see modules/common/Ghibli.qml.
                property JsonObject ghibli: JsonObject {
                    property string variant: "totoro" // totoro | spirited | mononoke
                    property bool palette: true   // the film's watercolour palette
                    property bool motion: true    // gentle, floating animations
                    property bool shapes: true    // soft rounded corners
                    property bool fonts: true     // soft rounded titles (Zen Maru Gothic)
                    property bool spirits: true   // the spirit on panels, the loading screen and the cut-in
                }
                property bool extraBackgroundTint: true
                property int fakeScreenRounding: 2 // 0: None | 1: Always | 2: When not fullscreen
                // How round corners are, every theme (its own style on top):
                // 0 square, 1 the theme's; pills and circles stay round.
                property real cornerRoundness: 1
                // A look for the day and one for the night (DayNight.qml).
                property JsonObject dayNight: JsonObject {
                    property bool enable: false
                    property string day: "material:light"
                    property string night: "material:dark"
                }
                // The size of the shell's text and icons, times this.
                property real textScale: 1
                // Nothing slides, grows or bounces: what appears fades in.
                property bool reduceMotion: false
                property JsonObject fonts: JsonObject {
                    property string main: "Inter Variable"
                    property string numbers: "Inter Variable"
                    property string title: "Inter Variable"
                    property string iconNerd: "JetBrains Mono NF"
                    property string monospace: "JetBrains Mono NF"
                    property string reading: "Readex Pro"
                    property string expressive: "Space Grotesk"
                }
                property JsonObject transparency: JsonObject {
                    property bool enable: false
                    property bool automatic: true
                    property real backgroundTransparency: 0.11
                    property real contentTransparency: 0.57
                }
                property JsonObject wallpaperTheming: JsonObject {
                    property bool enableAppsAndShell: true
                    property bool enableQtApps: true
                    // Each app under "Apps" (enableQtApps, the master switch),
                    // services/AppTheming.qml.
                    property JsonObject apps: JsonObject {
                        property bool anki: true
                        property bool mangabox: true
                        property bool dux: true
                        property bool gmail: true
                        property bool qt: true
                        property bool vesktop: true
                        property bool youtubeMusic: true
                        property bool zen: true
                        // Web pages in Zen (Dark Reader's library): off
                        // until asked, it changes how every site looks.
                        property bool zenPages: false
                    }
                    property bool enableTerminal: true
                    property JsonObject terminalGenerationProps: JsonObject {
                        property real harmony: 0.6
                        property real harmonizeThreshold: 100
                        property real termFgBoost: 0.35
                        property bool forceDarkMode: false
                    }
                }
                property JsonObject palette: JsonObject {
                    property string type: "auto" // Allowed: auto, scheme-content, scheme-expressive, scheme-fidelity, scheme-fruit-salad, scheme-monochrome, scheme-neutral, scheme-rainbow, scheme-tonal-spot
                    property string accentColor: ""
                }
            }

            property JsonObject audio: JsonObject {
                // Values in %
                property JsonObject protection: JsonObject {
                    // Prevent sudden bangs
                    property bool enable: false
                    property real maxAllowedIncrease: 10
                    property real maxAllowed: 99
                }
                // Calls (services/EchoCancel.qml, scripts/echo-cancel.sh),
                // while echo cancellation runs: your voice made clearer for
                // the others, and theirs for you ("Call voices").
                property JsonObject calls: JsonObject {
                    property bool clearMicrophone: true
                    property bool clearVoices: true
                    // Call apps: an app whose name or program name contains one
                    // of these words (any case) plays on "Call voices" (with
                    // echo cancellation), straight on the default output
                    // otherwise; never through EasyEffects. Letters, digits,
                    // spaces, ".", "_" and "-" only.
                    property list<string> apps: ["vesktop", "discord", "webcord", "slack", "zoom", "teams", "element", "signal", "telegram", "whatsapp", "skype", "jitsi", "mumble", "teamspeak"]
                    // Calls in a Firefox-family browser (Zen, LibreWolf…): a
                    // tab whose whole title matches one of these (POSIX
                    // extended regular expressions, no `"` nor `\`: `[|]` for
                    // a literal `|`) plays on "Call voices" too.
                    property list<string> sites: ["Meet( (-|–|—) .*)?", "Google Meet.*", ".* [|] Jitsi Meet", ".* [|] Microsoft Teams"]
                    // Both are PipeWire stream rules (scripts/echo-cancel.sh
                    // call-rules, run by services/EchoCancel.qml): a change
                    // restarts the sound server (pipewire-pulse).
                }
            }

            property JsonObject profile: JsonObject {
                property string avatarPath: ""
                property string avatarPicture: ""
                property string descriptionText: "::distro::"
                property string displayName: ""
                property bool onlinePresets: false

            }

            property JsonObject apps: JsonObject {
                property string bluetooth: "overskride"
                property string changePassword: "kitty -1 --hold=yes fish -i -c 'passwd'"
                property string network: "nm-connection-editor"
                property string networkEthernet: "nm-connection-editor"
                property string taskManager: "plasma-systemmonitor --page-name Processes"
                property string terminal: "kitty -1" // This is only for shell actions
                property string volumeMixer: "pavucontrol-qt || pavucontrol"
            }

            property JsonObject settings: JsonObject {
                property string style: "default" // default - minimal
                property list<string> collapsedSections: []
                property bool hideLocked: false // settings menu: hide locked (externally managed) settings
            }

            property JsonObject background: JsonObject {
                // Lock screen wallpaper; "" = the desktop wallpaper.
                property string lockWall: ""
                // Login screen (greetd greeter, nixbook-shell.greeter NixOS
                // option) wallpaper; "" = the lock screen wallpaper.
                property string greeterWall: ""
                property bool widgetsLocked: false
                property bool showGrid: true
                property bool showBlur: false
                property real blurRadius: 32
                property string splitRatio: "100" // 25 50 100
                property string splitSide: "left"
                property bool showSnapLines: true
                property JsonObject widgets: JsonObject {
                    property bool blurWidgets: false
                    property real blurRadius: 32
                    property bool shadow: true
                    // Opacity of the desktop widgets' card backgrounds (1 = solid).
                    property real cardOpacity: 0.75
                    // Rounded corners on the widget cards and the tiles in
                    // them (DesktopWidgets.radius); off: square. Buttons and
                    // pills keep their shape.
                    property bool rounded: true
                    // Per-monitor overrides: "<widget>@<output>" -> { x, y, z,
                    // sizeMode, ringSize, height, fontSize, enable, ... }; see
                    // DesktopWidgets.qml. `screenPositions` is the older,
                    // position-only map, still read as a fallback.
                    property var perScreen: ({})
                    property var screenPositions: ({})
                    property JsonObject clock: JsonObject {
                        property bool enable: true
                        property bool showOnlyWhenLocked: false
                        property string placementStrategy: "leastBusy" // "free", "leastBusy", "mostBusy"
                        property real x: 100
                        property real y: 100
                        property real z: 0
                        property string style: "cookie"        // Options: "cookie", "digital"
                        property string color: ""
                        property string styleLocked: "cookie"  // Options: "cookie", "digital"
                        property JsonObject cookie: JsonObject {
                            property int sides: 14
                            property string dialNumberStyle: "full"   // Options: "dots" , "numbers", "full" , "none"
                            property string hourHandStyle: "fill"     // Options: "classic", "fill", "hollow", "hide"
                            property string minuteHandStyle: "medium" // Options "classic", "thin", "medium", "bold", "hide"
                            property string secondHandStyle: "dot"    // Options: "dot", "line", "classic", "hide"
                            property string dateStyle: "bubble"       // Options: "border", "rect", "bubble" , "hide"
                            property bool timeIndicators: true
                            property bool hourMarks: false
                            property bool constantlyRotate: false
                            property bool useSineCookie: false
                        }
                        property JsonObject digital: JsonObject {
                            property bool adaptiveAlignment: true
                            property bool showDate: true
                            property bool animateChange: true
                            property bool vertical: false
                            property JsonObject font: JsonObject {
                                property string family: "Google Sans Flex"
                                property real weight: 350
                                property real width: 100
                                property real size: 90
                                property real roundness: 0
                            }
                        }
                        property JsonObject pixel: JsonObject {
                            property string orientation: "vertical"
                        }
                        property JsonObject quote: JsonObject {
                            property bool enable: false
                            property string text: ""
                            property bool followClock: false
                        }
                    }
                    property JsonObject weather: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free" // "free", "leastBusy", "mostBusy"
                        property real x: 400
                        property real y: 100
                        property real z: 0
                        property string sizeMode: "1x3"
                    }

                    property JsonObject calendar: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free" // "free", "leastBusy", "mostBusy"
                        property real x: 400
                        property real y: 100
                        property real z: 0
                        property string sizeMode: "2x2"
                    }
                    // Anki's cards for today (services/Anki.qml).
                    property JsonObject anki: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free"
                        property real x: 420
                        property real y: 380
                        property real z: 0
                    }
                    // SparkyFitness (services/SparkyFitness.qml, with
                    // sparkyFitness.enable): today's workouts, the week and
                    // a 12-week heatmap of the time trained.
                    property JsonObject activity: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free"
                        property real x: 440
                        property real y: 420
                        property real z: 0
                    }
                    // SparkyFitness: today's calories, protein, carbs, fat
                    // and water against the goals, and water to add.
                    property JsonObject nutrition: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free"
                        property real x: 780
                        property real y: 420
                        property real z: 0
                    }
                    // Time per app this week, from the usage habits
                    // (services/ScreenTime.qml).
                    property JsonObject screenTime: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free"
                        property real x: 460
                        property real y: 440
                        property real z: 0
                    }
                    // The next calendar events (the accounts' calendars).
                    property JsonObject nextEvent: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free"
                        property real x: 400
                        property real y: 100
                        property real z: 0
                    }
                    // Birthdays coming up and starred contacts (every
                    // account's, through nixbook-accounts).
                    property JsonObject contacts: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free"
                        property real x: 700
                        property real y: 100
                        property real z: 0
                    }
                    property JsonObject worldClock: JsonObject {
                        property bool enable: false
                        property list<string> timezones: ["Australia/Sydney", "Asia/Tokyo", "Europe/London", "America/New_York"]
                        property string placementStrategy: "free"
                        property real x: 400
                        property real y: 100
                        property real z: 0
                        property string sizeMode: "2x2"
                        property int clockCount: 4 
                    }

                    property JsonObject notes: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free"
                        property real x: 400
                        property real y: 100
                        property real z: 0
                    }

                    property JsonObject todo: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free"
                        // Resized from its corner (per monitor too).
                        property real width: 340
                        property real height: 380
                        property real x: 400
                        property real y: 100
                        property real z: 0
                    }

                    property JsonObject userCard: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free"
                        property real x: 400
                        property real y: 100
                        property real z: 0
                        property string sizeMode: "1x2" 
                    }

                    property JsonObject images: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free"
                        property real x: 400
                        property real y: 100
                        property real z: 0
                    }

                    property JsonObject visualizer: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free"
                        property real x: 0
                        property real y: 0
                        property real z: -1000
                        property string style: "bars" // "bars", "mirror", "aurora", "ring", "dots"
                        property string colorSource: "theme" // "theme", "cover"
                        property real sensitivity: 1
                        property int height: 260 // mirror, aurora and dots
                        property int ringSize: 380
                        // Stop animating while windows cover the desktop on
                        // that screen (niri): it's then only seen blurred
                        // through them, and redrawing the wallpaper layer every
                        // frame also made niri re-blur every window (~50% GPU).
                        property bool pauseBehindWindows: true
                    }

                    property JsonObject customImage: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free"
                        property real x: 400
                        property real y: 100
                        property real z: 0
                        property string path: ""
                        property string shape: "Cookie4Sided"
                        property real size: 200
                        property real zoom: 1 // 1-4, scales the image inside the shape
                        property real offsetX: 0 // -1 (left edge) to 1 (right edge), 0 = centred
                        property real offsetY: 0 // -1 (top edge) to 1 (bottom edge), 0 = centred
                        property real rotation: 0
                        property real opacity: 1
                        property bool mirror: false
                        property bool grayscale: false
                        // More images, each a full entry like this one plus an
                        // `id` (DesktopWidgets.multiInstance)
                        property list<var> instances: []
                    }

                    property JsonObject sticker: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free"
                        property real x: 400
                        property real y: 100
                        property real z: 0
                        property string path: ""
                        property real size: 200
                        property real rotation: 0
                        property string outlineColor: "#ffffff" //dont work =(
                        property real outlineWidth: 8
                    }

                    property JsonObject resources: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free"
                        property real x: 400
                        property real y: 100
                        property real z: 0
                        property bool vertical: false
                    }

                    property JsonObject timers: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free"
                        property real x: 400
                        property real y: 100
                        property real z: 0
                        property bool vertical: false
                    }

                    property JsonObject media: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free" // "free", "leastBusy", "mostBusy"
                        property real x: 800
                        property real y: 500
                        property real z: 0
                        property string sizeMode: "1x3" 
                    }

                    property JsonObject customText: JsonObject {
                        property bool enable: false
                        property string placementStrategy: "free"
                        property real x: 400
                        property real y: 300
                        property real z: 0
                        property string content: "Hello world"
                        property string fontFamily: "Caveat"
                        property int fontSize: 72
                        property string color: "" // "" = automatic, otherwise an Appearance color name
                        property string alignment: "center" // "left", "center", "right"
                        property bool shadow: true
                    }
                }
                property list<string> screenList: [] 
                property string wallpaperPath: ""
                property bool centeredWallpaper: false
                property string centeredWallpaperShape: "Cookie7Sided"
                property int centeredWallpaperSize: 400
                property string centeredWallpaperColor: "primaryContainer"
                property bool centeredWallpaperOnlyWhenLocked: false
                property string wallpaperAnimation: "magic"
                property bool enableWallpaperPreview: false
                property string thumbnailPath: ""
            }

            property JsonObject bar: JsonObject {
                property JsonObject autoHide: JsonObject {
                    property bool enable: false
                    property int hoverRegionWidth: 2
                    property bool pushWindows: false
                }
                property bool showFrame: false
                property real frameThickness: 4
                property string frameColor: "black"
                property bool followFrameColor: false
                property bool centerOnlyReserveFrame: false
                property bool bottom: false // Instead of top
                property int cornerStyle: 0 // 0: Hug | 1: Float | 2: Islands | 3: M3 | 4: Panel
                property string groupColor: "layer1"
                property string borderless: "transparent" // group style: transparent (none) | pills | separated | segmented
                property bool showBackground: true
                property bool verbose: true
                property bool vertical: false
                property bool verticalReversed: true // vertical bar read bottom-up: the layout's end (right) on top
                property JsonObject resources: JsonObject {
                    property string style: "filled"
                    property bool showValue: false
                    property bool alwaysShowSwap: false
                    property bool alwaysShowCpu: true
                    property bool alwaysShowCpuTemp: false
                    property bool alwaysShowDisk: false
                    property bool alwaysShowRam: true
                    property int memoryWarningThreshold: 95
                    property int swapWarningThreshold: 85
                    property int cpuWarningThreshold: 90
                }

                property JsonObject dynamicIsland: JsonObject {
                    property string visualizerStyle: "dots" // "dots", "wave", "none"
                    property bool showMediaControls: false
                    property string leftWidget: "none"
                    property string rightWidget: "none"
                }
                property JsonObject divider: JsonObject {
                    property string style: "rect" // rect - dot - space
                    property int spacing: 20
                }

                property JsonObject layouts: JsonObject {
                    property list<string> leftLayout: ["launcherButton", "workspaces", "activeWindow"]
                    property list<string> middleLayout: ["clockWidget", "media", "kdeConnect", "resources", "anthropicUsage"]
                    property list<string> rightLayout: ["sysTray", "utilButtons", "systemIcons", "notificationButton", "japanesePeek", "vpnStatus", "desktopControl", "batteryIndicator", "updatesCount"]
                }
                // Widgets shown only while they have something to say (off:
                // always there).
                property JsonObject onlyWhenNeeded: JsonObject {
                    property bool media: true // something plays (or was paused a moment ago)
                    property bool phone: true // a phone is connected, or asks to pair
                    property bool claudeUsage: true // a quarter or less is left
                    property bool vpn: true // connected, or connecting
                    property bool microphone: true // something records
                    property bool screenRecord: true // the screen is being recorded
                    property bool agentPause: true // an agent acts, or they are paused
                    property bool updates: true // one to install, running, or failed
                }
                
                property list<string> screenList: [] // List of names, like "eDP-1", find out with `niri msg outputs`
                property JsonObject utilButtons: JsonObject {
                    property bool showScreenSnip: false
                    property bool showColorPicker: false
                    property bool showMicToggle: true
                    property bool showKeyboardToggle: false
                    property bool showWallpaperToggle: false
                    property bool showDarkModeToggle: false
                    property bool showPerformanceProfileToggle: false
                    property bool showScreenRecord: true
                }

                property JsonObject workspaces: JsonObject {
                    property bool monochromeIcons: true
                    property int shown: 5
                    property bool showAppIcons: false
                    property string indicatorStyle: "dot" // "dot" or "icon"
                    property bool alwaysShowNumbers: true
                    property list<string> numberMap: [] // Characters to show instead of numbers on workspace indicator
                    property bool useNerdFont: false
                }
                property JsonObject weather: JsonObject {
                    property bool enableGPS: true // gps based location
                    property string city: "" // When 'enableGPS' is false
                    property bool useUSCS: false // Instead of metric (SI) units
                    property int fetchInterval: 10 // minutes
                }
                property JsonObject indicators: JsonObject {
                    property JsonObject notifications: JsonObject {
                        property bool showUnreadCount: true
                    }
                }
                property JsonObject tooltips: JsonObject {
                    property bool enable: true
                    property bool clickToShow: false
                }
                property JsonObject media: JsonObject {
                    property string preferredPlayer: ""
                    property bool alwaysVisible: false
                    property bool onlyTitle: false
                    property int maxWidth: 280
                    property int minWidth: 100
                    property bool showLyrics: false
                }
            }

            property JsonObject battery: JsonObject {
                property int low: 20
                property int critical: 5
                property int full: 101
                property bool automaticSuspend: true
                property int suspend: 3
            }

            property JsonObject calendar: JsonObject {
                property int refreshMinutes: 30 // Sync the accounts' calendars (the refresh button syncs now)
            }

            property JsonObject conflictKiller: JsonObject {
                property bool autoKillNotificationDaemons: false
                property bool autoKillTrays: false
            }

            property JsonObject dock: JsonObject {
                property bool enable: true
                property bool showBackground: true
                property bool showPinButton: false
                property bool showAppsButton: false
                property bool showMedia: true
                property bool showHandle: true // Pill at the bottom edge marking where to hover while the dock hides
                property bool monochromeIcons: false
                property real height: 60
                property real hoverRegionHeight: 2
                property bool pinnedOnStartup: false
                property bool hoverToReveal: true // When false, only reveals on empty workspace
                property list<string> pinnedApps: [ // IDs of pinned entries
                    "dev.duxlabs.files", "kitty", "zen-twilight"]
                property list<string> ignoredAppRegexes: []
            }

            property JsonObject interactions: JsonObject {
                property JsonObject scrolling: JsonObject {
                    property bool fasterTouchpadScroll: false // Enable faster scrolling with touchpad
                    property int mouseScrollDeltaThreshold: 120 // delta >= this then it gets detected as mouse scroll rather than touchpad
                    property int mouseScrollFactor: 120
                    property int touchpadScrollFactor: 450
                }
            }

            // Anki (services/Anki.qml, through its AnkiConnect add-on): the
            // Anki desktop widget, a card on the lock screen, a shared deck's
            // import, and what learning Japanese adds
            // (language.japanese.ankiDeck). Set in Nix, enable also installs
            // Anki with AnkiConnect.
            property JsonObject anki: JsonObject {
                property bool enable: false
                // The deck the widget counts and studies, with its
                // subdecks; "" = every deck.
                property string deck: ""
                // One of your recent cards on the lock screen.
                property bool lockScreen: true
            }

            // SparkyFitness, the user's self-hosted fitness tracker
            // (services/SparkyFitness.qml, through sparkyfitness-mcp): the
            // Activity and Nutrition desktop widgets and DAI's tools for it.
            // The API key is in the keyring (Settings > Apps & accounts >
            // SparkyFitness), never here.
            property JsonObject sparkyFitness: JsonObject {
                property bool enable: false
                // The web app's address (it serves /api and /mcp).
                property string url: ""
            }

            // Dawarich (location history) and AirTrail (flight log), the
            // user's self-hosted servers, as DAI's tools (dawarich-mcp,
            // airtrail-mcp). Off: not offered to it. Their API keys are in
            // the keyring (Settings > Apps & accounts), never here.
            property JsonObject dawarich: JsonObject {
                property bool enable: false
                property string url: "https://dawarich.rpcu.io"
            }
            property JsonObject airtrail: JsonObject {
                property bool enable: false
                property string url: "https://airtrail.rpcu.io"
            }
            // Paperless-ngx, the user's scanned and filed documents, the same
            // way (paperless-mcp).
            property JsonObject paperless: JsonObject {
                property bool enable: false
                property string url: "https://vhang.paperless.production.rpcu.lan"
            }

            property JsonObject keep: JsonObject {
                // The notes' sync with Google Keep (services/KeepSync.qml).
                property bool enable: true // The sync on its own, every refreshMinutes
                property int refreshMinutes: 15
                property bool push: true // The shell's new notes go to Keep
                property bool pull: true // Keep's new notes come in
            }

            property JsonObject language: JsonObject {
                property string ui: "auto" // UI language. "auto" for system locale, or specific language code like "zh_CN", "en_US"
                // Learning Japanese: the interface in Japanese, step by step.
                // 0 off (the language above), 1 romaji, 2 kana, 3 kanji with
                // their reading (設定(せってい)), 4 Japanese as it is written.
                property JsonObject japanese: JsonObject {
                    // The interface in Japanese (ja_JP), in place of
                    // language.ui (what a peek shows).
                    property bool enable: false
                    // How to read it: romaji in small type under the
                    // Japanese where there is room (ReadingText).
                    property bool romaji: true
                    // Legacy (the five reading levels, 2026-11-29): read once
                    // to turn enable on (migrations.japaneseSwitch).
                    property int level: 0
                    // The Anki deck Japanese is learnt in (with anki.enable):
                    // the kana deck and DAI's words go under it, and DAI's
                    // practice reads its cards.
                    property string ankiDeck: "Japanese"
                    // Learning to read, in Anki (the shell's add-on,
                    // anki-addon/japanese.py): on word cards, romaji over
                    // the kana and furigana over the kanji you don't know
                    // yet, fading as your kana and Kanji cards mature.
                    property bool readingHelp: true
                    // The Kana words and Kanji decks, made under ankiDeck
                    // from your own word cards.
                    property bool practiceDecks: true
                }
                property JsonObject translator: JsonObject {
                    property string targetLanguage: "auto" // Run `trans -list-all` for available languages
                    property string sourceLanguage: "auto"
                }
            }

            property JsonObject light: JsonObject {
                property JsonObject night: JsonObject {
                    property bool automatic: true
                    property string from: "19:00" // Format: "HH:mm", 24-hour time
                    property string to: "06:30"   // Format: "HH:mm", 24-hour time
                    property int colorTemperature: 5000
                }
            }

            property JsonObject lock: JsonObject {
                property bool launchOnStartup: false
                // The lock screen's picture fades to the desktop on unlock.
                property bool unlockFade: true
                property bool showWidgets: false
                property bool showMedia: true
                property bool showToolbars: true
                property JsonObject blur: JsonObject {
                    property bool enable: true
                    property real radius: 100
                    property real extraZoom: 1.1
                    property int size: 20
                }
                property bool centerClock: true
                property bool showLockedText: true
                property JsonObject security: JsonObject {
                    property bool unlockKeyring: true
                }
                property bool materialShapeChars: true
            }

            property JsonObject media: JsonObject {
                // Attempt to remove dupes (the aggregator playerctl one and browsers' native ones when there's plasma browser integration)
                property bool filterDuplicatePlayers: true
                // YouTube links opened by the shell instead of the browser, on
                // the whole machine (YouTubeMusic.openLink; Zen's extension and
                // nixbook's link router bring them): off until `enable`; then
                // videos in mpv, YouTube Music songs and playlists in the
                // background player; openPanel: the right panel opened on the
                // YouTube Music tab for those.
                // The quality YouTube videos start at in mpv: "best", or a
                // height (2160, 1440, 1080, 720, 480, 360: the best format
                // that isn't taller). Read from config.json by the mpv script
                // that offers the quality menu (nixbook's mpv/quality.lua),
                // at each video; a player without it plays the best.
                property string videoQuality: "best"
                // What the background player and the videos opened in mpv
                // play goes in the YouTube account's history, with how far
                // it went (nixbook-ytmusic's WatchHistory reads it).
                property bool youtubeHistory: true
                property JsonObject youtubeLinks: JsonObject {
                    property bool enable: false
                    property bool videos: true
                    // A video link opens its page in the browser; pressing
                    // play there plays it in mpv (false: straight to mpv).
                    property bool onPlay: true
                    property bool music: true
                    property bool openPanel: true
                }
                // Links to a film, an episode or a series of the Jellyfin
                // server set up here play in mpv on this computer instead of
                // opening Jellyfin's web page (YouTubeMusic.openLink).
                property JsonObject jellyfinLinks: JsonObject {
                    property bool enable: false
                }
                // Watching and listening together (services/Party.qml): RPCU
                // Party, and where it is.
                property JsonObject party: JsonObject {
                    property bool enable: true
                    property string server: "https://party.rpcu.io"
                }
            }

            property JsonObject networking: JsonObject {
                property string userAgent: "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/123.0.0.0 Safari/537.36"
            }

            property JsonObject notifications: JsonObject {
                property int timeout: 7000
                property string position: "top_right"
                // Popups: one card per notification instead of one per app
                // (the notification centre stays grouped by app).
                property bool splitPopups: true
                // Persona style: which notifications get the full-screen cut-in
                // (modules/ii/notificationPopup/PersonaCutIn.qml).
                // Popups that stay on screen longer: messages from people.
                // Matched on app name, title and notification hints (not the
                // message text), case-insensitive. timeout: how long, in ms,
                // whatever the app asked (0: until dismissed).
                property JsonObject persistent: JsonObject {
                    property bool enable: true
                    property list<string> apps: []
                    property list<string> keywords: []
                    property int timeout: 60000
                }
                // Quiet: notifications that don't pop up, cut in or chime, but
                // still go to the notification centre and the history — e.g.
                // the phone's or the browser's copy of a calendar reminder
                // the shell already shows. Apps (exact name) and rules
                // (the cut-in syntax, NotificationUtils.ruleMatches).
                property JsonObject quiet: JsonObject {
                    property bool enable: true
                    property list<string> apps: []
                    property list<string> keywords: []
                }
                // Log of every notification (kept after it is dismissed),
                // services/NotificationHistory.qml. retentionDays 0 = forever.
                property JsonObject history: JsonObject {
                    property bool enable: true
                    property int retentionDays: 30
                }
                // Drop duplicate notifications (services/Notifications.qml
                // duplicateVerdict): the phone's mirrored copy of a message the
                // desktop app also showed, within `window` seconds (the desktop
                // one is kept; the phone can lag 15+ minutes), and a sender
                // repeating itself within `repeatWindow` seconds. relayApps:
                // app names of notifications mirrored from another device.
                // history: also drop the superseded copies (a thread re-post's
                // previous version, a mirrored copy) from the history.
                property JsonObject deduplicate: JsonObject {
                    property bool enable: true
                    property int window: 1800
                    property int repeatWindow: 2
                    property list<string> relayApps: ["KDE Connect", "GSConnect"]
                    property bool history: true
                    // Drop a phone's copy of the user's own message ("You: …").
                    property bool hideOwnMessages: true
                }
                property JsonObject cutIn: JsonObject {
                    property bool enable: true
                    property bool critical: true // urgency "critical", set by the app
                    property list<string> apps: [] // app names (as shown on notifications)
                    // Rules matched in the app name, title, text and notification
                    // hints (browsers/KDE put the origin site there): "a + b"
                    // needs both, "!a" absent, "app:/title:/body:/last:/line:/hint:a"
                    // one field, "\"a\"" whole word (NotificationUtils.ruleMatches).
                    property list<string> keywords: []
                    // Rules (same syntax as `keywords`) that veto a cut-in,
                    // even for critical notifications or chosen apps.
                    property list<string> blacklist: []
                    // Played when a cut-in shows (even with the chime off);
                    // empty soundFile = the theme's critical sound (Themes.sound).
                    property bool sound: true
                    property string soundFile: ""
                    // A newer copy of a cut-in still queued or on screen (a chat
                    // thread re-posted with one more message) takes its place
                    // instead of a second cut-in.
                    property bool mergeUpdates: true
                    // Seconds after a cut-in during which the next ones are
                    // regular popups (no chain of cut-ins); 0 = off.
                    property int cooldown: 10
                }
            }

            property JsonObject osd: JsonObject {
                property int timeout: 1000
            }

            property JsonObject osk: JsonObject {
                property string layout: "qwerty_full"
                property bool pinnedOnStartup: false
            }

            property JsonObject regionSelector: JsonObject {
                property JsonObject targetRegions: JsonObject {
                    property bool content: true
                    property bool showLabel: false
                    property real contentRegionOpacity: 0.8
                    property int selectionPadding: 5
                }
                property JsonObject rect: JsonObject {
                    property bool showAimLines: true
                }
            }

            property JsonObject resources: JsonObject {
                property int updateInterval: 3000
                property int historyLength: 60
            }

            property JsonObject tray: JsonObject {
                property bool monochromeIcons: true
                property bool showItemId: false
                property bool invertPinnedItems: true // Makes the below a whitelist for the tray and blacklist for the pinned area
                property list<var> pinnedItems: [ "Fcitx" ]
                property bool filterPassive: true
            }

            property JsonObject search: JsonObject {
                property string engineBaseUrl: "https://www.google.com/search?q="
                property list<string> excludedSites: ["quora.com", "facebook.com"]
                property bool sloppy: false // Uses levenshtein distance based scoring instead of fuzzy sort. Very weird.
                property JsonObject prefix: JsonObject {
                    property bool showDefaultActionsWithoutPrefix: true
                    property string action: "/"
                    property string app: ">"
                    property string clipboard: ";"
                    property string emojis: ":"
                    property string symbols: "."
                    property string themes: "@"
                    property string layouts: "#"
                    property string math: "="
                    property string shellCommand: "$"
                    property string webSearch: "?"
                    property string find: "~" // Find it (services/FindAnything.qml): files, pages, messages, calls…
                }
                property JsonObject imageSearch: JsonObject {
                    property string imageSearchEngineBaseUrl: "https://lens.google.com/uploadbyurl?url="
                    property bool useCircleSelection: false
                }
            }

            property JsonObject sidebar: JsonObject {
                property bool banner: true
                property bool bottomGroup: true
                property bool jellyfinTab: true // A Jellyfin tab: what's next, what's new (shown once Jellyfin is signed in)
                property bool youtubeMusicTab: true // A YouTube Music tab: your playlists, played in the background (nixbook-ytmusic)
                // Your day at a glance, the right panel's first page.
                property bool overviewTab: true
                property bool youtubeTab: true // A YouTube tab: your home page, subscriptions and a search, played in mpv (nixbook-ytmusic videos)
                property bool mediaPlayer: false
                property string bannerImage: ""
                property JsonObject translator: JsonObject {
                    property bool enable: false
                    property int delay: 300 // Delay before sending request. Reduces (potential) rate limits and lag.
                }
                
                property JsonObject ai: JsonObject {
                    property bool textFadeIn: false
                }
                // Pills on the left/right screen edges that open the sidebars
                property JsonObject edgeHandles: JsonObject {
                    property bool right: true
                    property bool hoverToOpen: true // Open after a short hover, not only on click
                    property int hoverDelay: 200 // How long the pointer stays on the edge first, in ms
                }
                property JsonObject cornerOpen: JsonObject {
                    property bool enable: true
                    property bool bottom: false
                    property bool valueScroll: true
                    property bool clickless: false
                    property string bottomLeftAction: "chatWindowOpen"
                    property string bottomRightAction: "sidebarRightOpen"
                }

                property JsonObject quickToggles: JsonObject {
                    property string style: "android" // Options: classic, android
                    property JsonObject android: JsonObject {
                        property int columns: 4
                        property list<var> toggles: [
                            { "size": 2, "type": "network" },
                            { "size": 2, "type": "bluetooth"  },
                            { "size": 1, "type": "idleInhibitor" },
                            { "size": 1, "type": "mic" },
                            { "size": 2, "type": "audio" },
                            { "size": 1, "type": "nightLight" },
                            { "size": 1, "type": "widgetsPeek" },
                            { "size": 1, "type": "vpn" },
                            { "size": 1, "type": "phone" },
                            { "size": 1, "type": "updates" }
                        ]
                    }
                }

                property JsonObject quickSliders: JsonObject {
                    property bool enable: true
                    property bool showMic: false
                    property bool showVolume: true
                    property bool showBrightness: true
                }
            }

            property JsonObject custom: JsonObject {
                property string distroIcon: "spark-symbolic"
                property bool colorizeIcon: true
            }

            property JsonObject screenRecord: JsonObject {
                property string savePath: Directories.videos.replace("file://","") // strip "file://"
            }

            property JsonObject screenSnip: JsonObject {
                // ~ and $HOME are expanded; empty: only copy to the clipboard.
                property string savePath: "~/Pictures/Screenshots"
            }

            property JsonObject sounds: JsonObject {
                property bool battery: false
                property bool pomodoro: false // the timers: focus/break and countdown
                // What they ring (Audio.playRingtone): a sound theme name or
                // an audio file's path.
                property string focusRingtone: "alarm-clock-elapsed"
                property string countdownRingtone: "alarm-clock-elapsed"
                // The alarm always rings (not gated by `pomodoro`), looping
                // until dismissed or snoozed.
                property string alarmRingtone: "alarm-clock-elapsed"
                // How long the countdown and the alarm ring before stopping
                // by themselves (seconds).
                property int countdownRingSeconds: 120
                property int alarmRingSeconds: 120
                property string theme: "freedesktop"
                // Chime on every incoming notification (not in Do Not Disturb).
                // notificationFile: a sound theme name or an audio file's
                // path; empty = the default chime (Themes.sound). On themes
                // with their own sounds (Themes.themeSounds) the theme's
                // chime and ringtones play instead (Audio.soundFor).
                property bool notification: true
                property string notificationFile: ""
            }

            property JsonObject time: JsonObject {
                // https://doc.qt.io/qt-6/qtime.html#toString
                property string format: "hh:mm"
                property bool showDate: true
                property string shortDateFormat: "dd/MM"
                property string dateWithYearFormat: "dd/MM/yyyy"
                property string dateFormat: "ddd, dd/MM"
                property JsonObject pomodoro: JsonObject {
                    property int breakTime: 300
                    property int cyclesBeforeLongBreak: 4
                    property int focus: 1500
                    property int longBreak: 900
                }
                property bool secondPrecision: false
            }

            property JsonObject updates: JsonObject {
                property bool enableCheck: true
                property int checkInterval: 120 // minutes
                property string repoUrl: "" // NixOS configuration repository to compare /etc/nixos/version with; empty = no check
                // Install an available update on its own (UpdateState): once
                // main's build of it is done, on the charger (onBattery: also
                // on a battery over half full), not during a fullscreen window
                // or a meeting.
                property JsonObject auto: JsonObject {
                    property bool enable: false
                    property bool onBattery: false
                    // Installed for the next restart only (nixos-upgrade-boot):
                    // nothing running changes.
                    property bool nextBoot: false
                }
            }
            
            property JsonObject wallpaperSelector: JsonObject {
                property bool useSystemFileDialog: false
                property bool showBlurBackground: false
                property bool showHomePath: true
                property string userPath: "" // This can be set to any path and it will show up as a quick access in the wallpaper selector"
                property string liveWallpapersPath: ""
                property bool showSearchbar: true
                property int columns: 4
                property bool closeAfterSelection: true
                property int changeInterval: 0 
                property string sortMode: "time"
            }

            property JsonObject windowLayouts: JsonObject {
                property bool closeOthers: false // Restoring a layout closes the windows it doesn't have
            }

            property JsonObject windows: JsonObject {
                property bool showTitlebar: true // Client-side decoration for shell apps
                property bool centerTitle: true
            }

            property JsonObject hacks: JsonObject {
                property int arbitraryRaceConditionDelay: 20 // milliseconds
            }

            property JsonObject workSafety: JsonObject {
                property JsonObject enable: JsonObject {
                    property bool wallpaper: false
                    property bool clipboard: false
                }
                property JsonObject triggerCondition: JsonObject {
                    property list<string> networkNameKeywords: ["airport", "cafe", "college", "company", "eduroam", "free", "guest", "public", "school", "university"]
                    property list<string> fileKeywords: ["anime", "booru", "ecchi", "hentai", "yande.re", "konachan", "breast", "nipples", "pussy", "nsfw", "spoiler", "girl"]
                    property list<string> linkKeywords: ["hentai", "porn", "sukebei", "hitomi.la", "rule34", "gelbooru", "fanbox", "dlsite"]
                }
            }
        }
    }
}
