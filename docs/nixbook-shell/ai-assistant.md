# AI chat & config assistant

DAI's **speech bubble** (Mod+C) is the quickest way to ask. Its **chat window** (Mod+Space) has more room, tabs and the whole history; the bubble's expand button, or Mod+Space while the bubble shows a conversation, goes on there.

It is an ordinary window, over the others: move it, resize it, or tile it (Mod+V) to keep it beside your work. It opens the same way, at the same size, the next time. Mod+Space closes it when you are in it, and calls it back when it is on another workspace; Escape closes it while it floats.

It holds a chat with two models:

| Model                          | What it is                                                                                                                 |
| ------------------------------ | -------------------------------------------------------------------------------------------------------------------------- |
| **Config assistant** (default) | Offline, no AI: answers instantly from this machine's configuration                                                        |
| **DAI** (`/model dai`)         | The desktop assistant: Claude through Claude Code, on your own Claude login — no API key — with the desktop tools attached |

## Config assistant

The config assistant answers from facts generated from your evaluated configuration, in **English, French, German and Vietnamese** (detected from the question), in under 100 ms:

- **key bindings**: "how do I open the launcher?", "what does Mod+R do?", "all vim shortcuts" (NixVim's real keymaps, overrides included);
- **your system**: NixOS release, kernel, host, time zone, locale, keyboard layout, bootloader, shell, editor;
- **"is X enabled?"** for every module option with an `enable` switch, and "is X installed?" for packages;
- **shell settings**: "what does `bar.bottom` do?", and the settings pinned in Nix;
- **how-tos**: updating, rolling back, freeing disk space, syncing your calendar, stopping the desktop agents, window layouts, DAI's chat window…

`/help` (or "help", "aide", "hilfe", "giúp") lists the kinds of questions it answers. When nothing matches exactly, it shows the closest facts; off-topic questions get "I don't know" and tips. It only answers: asked to do something ("add that to memory", "remember this", "do it"), it says so and points to DAI (`/model dai`). Answers are selectable and copyable.

### Teaching it about your machine

`programs.nixbook-shell.assistant` controls what it — and DAI — knows:

| Option       | What                                                                                                   |
| ------------ | ------------------------------------------------------------------------------------------------------ |
| `context`    | Free text about the machine (nixbook fills in host, enabled modules, profile paths, how to deploy)     |
| `coreFacts`  | Key statements always included                                                                         |
| `niriConfig` | Niri's bindings, turned into "Press Mod+D to open the app launcher" facts                              |
| `nixvim`     | NixVim keymaps and leader (default: the evaluated ones)                                                |
| `os`         | System facts                                                                                           |
| `howTo`      | Named how-to answers; set one to your own way (a deploy tool, an update script) or `null` to drop it   |
| `mcpServers` | MCP servers given to DAI (default: [MCP-NixOS](https://mcp-nixos.io) for real package and option data) |

On NixOS, add the shell's `nixosModules.default` so "is X enabled?" also covers system options (Home Manager modules only see the NixOS configuration, not its options). nixbook does this for you.

## DAI in the chat window

When Claude Code is installed (`claude` on the PATH, in `~/.local/bin` or a Nix profile), the chat offers **DAI**. Set it up in **Settings → Assistant → DAI in the chat window**:

- whether Claude Code was found (and its command if elsewhere);
- the model — **Sonnet** by default, or Opus, Haiku, or Claude Code's own — and thinking effort (low by default: desktop tasks are many short steps);
- whether it may search and read the web;
- the folders it may read.

Replies stream in. While DAI works, a line says what it is doing ("Looking at the screen…"); what it thought and did is then one line above the answer ("3 steps · mail, screenshot"), a click shows each step with its result. The send button (or `/stop`) stops the answer. Claude Code keeps running between messages, so replies start immediately; it closes after 15 minutes unused.

### Writing to it

- **While it answers**, keep writing: the message waits above the text field and goes once the answer is done. Click it to edit it, the bolt (or **Ctrl+Enter**) sends it now and stops what DAI was doing, the cross drops it. After a Stop, what waits stays until you send it.
- **Show it something**: the clip attaches a file; the frame beside it picks **a part of the screen**, a window or the whole screen (the chat hides itself meanwhile); **Ctrl+V** pastes a copied image; or drop a file on the conversation.
- An empty tab offers questions to ask in one click and your last conversations.
- **Up** in the empty field brings your last message back. Each tab keeps what you were writing in it.
- Point at a message for its buttons: copy, regenerate, edit, the Markdown source, delete.
- `Ctrl+T` new tab, `Ctrl+W` close, `Ctrl+Tab` next, `Ctrl+H` past conversations, `Ctrl+Shift+O` new conversation.

DAI's [speech bubble](./desktop-agents#talks-to-you-on-its-own) (Mod+C) works the same. Its history button lists your past conversations, with a search by title; background jobs show in it too, each with its Stop.

### What DAI can and can't do

- **It answers fast and spends few tokens**: its prompt carries a short summary of this machine (the host, the shell, the enabled modules, the key bindings); the rest of the machine's reference (how-tos, packages, Neovim keymaps) comes with your message when you ask how something works, and DAI looks up anything else with its `machine_help` tool. The desktop tools you use most are ready at once; the others, and your connectors', are loaded when a request needs them, each with its full guide one call away. Nothing about what it knows or can do is left out: it is only sent when it matters. What it remembers (the desktop memory's digest and what it knows about you) comes once, with a conversation's first message, and the tools loaded up front are the ones DAI really calls (the pages, the background YouTube Music player, windows, the memory); the pointer and keyboard tools are one lookup away.

- It drives the desktop through the [desktop control tools](./desktop-agents) — with their guardrails, the pause button and the memory.
- It remembers what you tell it about your life across conversations — the [personal memory](./desktop-agents#personal-memory): one short entry per subject, and only the entries about what you're talking about come with your message.
- It gets the MCP servers of `assistant.mcpServers`, those you add ([MCP servers](#mcp-servers)), and only the built-in tools in `ai.claudeCode.allowedTools` (web search and fetch). **Running commands is refused.**
- **It reads none of your files** unless you allow it: _Folders AI agents may read_ (`ai.allowedFolders`, none by default) become read-only working directories, and a file attached to a message is readable on its own.
- **It writes files only where you let it**: in _Folders AI agents may write_ (`ai.writableFolders`, none by default) it can create and edit files; anywhere else is refused.
- It runs in an empty directory of its own, without your `~/.claude` settings, so permission rules from your own Claude Code sessions don't apply.
- **Command line** (`ai.claudeCode.commandLine`, off by default): DAI may run commands on this computer as you (Claude Code's Bash tool). It never types into terminal windows: a terminal has your full access. It looks around freely but says exactly what it will run, and waits for your yes in the chat, before anything that changes the system or your files: installing, removing or editing files, `sudo`, `systemctl`, git commits or pushes, NixOS switches, sending data off the machine. **Only in the allowed folders** (`ai.claudeCode.commandLineFolders`, on by default) keeps it to the folders below, enforced by Claude Code's sandbox (bubblewrap): in your home only the allowed folders can be read and the writable ones written; the rest of your home is hidden (your SSH keys, Claude Code's own login…), and so are your runtime directory and removable drives; writes elsewhere don't last, and what a later session would load (`CLAUDE.md`, `.mcp.json`, `.claude` in its working directory) or what runs on its own later (`.git`, `.envrc` at the top of a writable folder) can't be written; the system's programs and the network work; a command is never retried outside the sandbox. Its Write and Edit tools can't touch `.git`, `.envrc` or `.claude` anywhere in the writable folders. What its commands start stays inside too: systemd, D-Bus and the compositor are out of reach, so nothing can be launched outside it that way. Apps it opens with the desktop tools (not its commands) run on your desktop as before. Turned off, its commands have your full access.
- **Speak as this computer** (`ai.claudeCode.asComputer`, on by default): DAI answers as the machine itself — "my CPU is an AMD Ryzen 7 6800U", "my battery is at 80%, though its health is down to 46%" — reading its hardware, OS and kernel live through the desktop tools' `system_info` rather than guessing.
- **Use your claude.ai connectors** (`ai.claudeCode.connectors`, off by default) gives it the connectors of your Claude account (Gmail, Calendar, Drive…) and your Claude Code plugins: those installed and enabled for you (`claude plugin install`, e.g. Hunter) and those enabled on claude.ai (Claude Code's synced copy in `~/.claude/plugins/synced`), found each time it starts, since the panel leaves your own Claude Code settings out. Each connector has its own switch under it (`ai.claudeCode.connectorsOff`): a connector's tool names are sent with every message whether DAI uses them or not (three large ones measured at 12,500 tokens per conversation), so turn off the ones DAI doesn't need; they stay connected on claude.ai. Installing, enabling or disabling one reaches the panel when its DAI starts again (**Reload connectors**); for the claude.ai ones, your own Claude Code sessions keep the synced copy up to date (about every 10 minutes while one is in use): a plugin added or removed on claude.ai reaches the panel once one of them has synced and the panel's DAI starts again (**Reload connectors**). They are listed again each time the panel opens, and a connector Claude Code finds that the chat didn't know of yet (added on claude.ai with the panel open) is allowed on the spot: DAI starts again on the same message. **Reload connectors** (or `nixbook-shell ipc call ai reloadConnectors`) restarts it by hand, keeping the conversation; use it after signing in to a connector on claude.ai (Claude Code would otherwise skip a connector that needed signing in for 4 hours).

With a model selected, the configuration facts become reference for the model: it answers with its own knowledge too, and says when it isn't sure. `ai.includeSystemContext` (on by default; Settings → Assistant → AI chat) controls whether the machine context is sent.

### Long commands

With the command line on, DAI runs what takes time (extracting archives, copying, converting) in the background. Its jobs show above the text field, with how long each has run and a **Stop** button, and the conversation's tab has an hourglass. You can keep talking meanwhile. When a job ends, DAI writes again by itself to say how it went, with its bubble or a notification when the panel is closed.

A job lives in DAI's own process. It ends if you clear or close its conversation, change what DAI may do (its folders, its tools, the command line), or when the shell restarts, as during a system update. Other settings wait for the job to end. An attached file can't be sent while a job runs.

## MCP servers

Settings > AI assistant > Assistant > **MCP servers** gives DAI the tools of
other apps and services. Click a well-known one (Notion, Linear, GitHub,
GitLab, Jira & Confluence, Todoist, Airtable, Canva, Sentry, Cloudflare,
Context7, DeepWiki) or paste what a server's page gives, then **Add**:

- its address: `https://mcp.example.com/mcp`;
- its command: `npx -y some-mcp-server`, with `NAME=value` before it for its environment;
- a `claude mcp add …` line;
- its JSON configuration (`mcpServers`, VS Code's `servers`, or one server alone).

It is tried at once, and the card says what is left to do:

- **Sign in**: the browser opens on the service's own page, and the card turns
  ready once you are back. **Open the page again** and **Copy link** are there
  when the wrong browser or account opened, **Cancel** to stop.
- **API key**: a field for it. GitHub works this way: **Make a token** opens the
  page where you create one. **Use my own OAuth app** takes a client ID and
  secret you registered on the service's site instead.
- **Blanks**: a field for each value the pasted configuration left empty (`<your key>`, `YOUR_API_KEY`).

Each server has its switch, **Test**, **Sign out** and **Remove**. The same
server can be there twice, for two accounts, when the pasted configuration
names them differently.

Keys, sign-ins, headers and environment values are kept in your keyring; the
list of servers, without them, is in
`~/.local/state/nixbook-shell/mcp-servers.json`. DAI never holds a key: it
starts `nixbook-mcp serve NAME`, which adds the sign-in to each request and
renews it. When a sign-in ends for good, DAI says so and the card shows
**Sign in** again. The private details mask and the trust ladder apply to these
servers as to the others. A server given as a command is a program that runs as
you on this computer, so add only ones you trust; its program (`npx`, `uvx`…)
must be installed. An agent can't add or sign in to a server itself.

Only DAI (its chat, its scripts and its routines) gets these servers, not your
own Claude Code. The older SSE-only transport isn't supported; an address
ending in `/sse` is tried on `/mcp`. Servers set in Nix
(`programs.nixbook-shell.assistant.mcpServers`) stay under **Apps it can use**.

In a terminal: `nixbook-mcp list`, `test NAME`, `login NAME`, `logout NAME`, `remove NAME`.

## Private details

With Settings > Privacy & trust > **Hide private details from AI models** on (the
default), names, emails, phones, addresses and the words you list are hidden
before DAI reads them, and come back on this computer: in what you see, and
in what its tools get. **People become stand-in names**: each hidden person is
shown to DAI as a fake name, always the same one and never one of your
contacts' (Alan AMOYEL might be "Aurelio Ashdown" to it). Given a placeholder
like `⟦Person 1⟧`, models tended to write a name of their own in its place;
given a name, they keep it, and every word of it (the first name, the surname
alone, any case) comes back to the real one, so a Discord search for the
stand-in finds the real person. Emails, phones, addresses, logins and the like
stay placeholders such as `⟦Email 1⟧`, and so does a Discord name your
contact's notes give ("Discord: alesio" → `⟦Handle 1⟧`).
In Discord and Slack, everyone in what DAI reads is hidden, not only your
contacts: message authors, members, friends and DMs become stand-in names
(usernames placeholders like `⟦Handle 2⟧`), and so do their names in the
messages themselves. Bots keep their names, and the Allow / No notification
before a send shows the real names. Turn off **People as stand-in names**
for placeholders for people too.

Names are recognized as papers write them (`MARTIN Élodie`, `Mme MARTIN`), and
IBANs, card numbers and French social security numbers by their checksum. In
**your papers** (Paperless, and a document DAI reads with `read_document`),
what identifies someone is hidden even when it isn't in your contacts: phone
numbers, street addresses, French tax numbers, passport and identity card
numbers. Elsewhere a phone number or an address is usually a shop's, and stays.

DAI still reads everything it needs to answer: dates, amounts, companies,
references, the postal code and city, and what the paper is about. The same
value always has the same placeholder, so it can tell that two letters give
different bank accounts. So it does **not** hide a birth date, a salary, a
diagnosis or the name of a stranger: for papers no model should read, keep them
out of reach of the API key you gave DAI, or turn the server off.

## Tabs

The chat has **tabs**, each its own conversation answering on its own, so DAI can work on several things at once: **+** above the chat (or **Ctrl+T**) opens one, **Ctrl+Tab** / **Ctrl+Shift+Tab** go through them, and **×**, a middle-click or **Ctrl+W** closes one (its conversation stays in the history). A tab shows a spinner while it works and a dot when it answered while you were elsewhere; when the panel is closed, the notification's **Open** opens that tab. Up to 8 tabs.

Each tab runs its own Claude Code.

## Conversations

Every conversation is saved as you chat, after each answer. The **history** button at the top of the chat (or **Ctrl+H**, or `/history`) lists them — pinned first, then by day — to go back to one:

- **click** one to open it (in its tab, if a tab has it open; the **tab** button or a middle-click opens it in a new one); with DAI, it resumes the same Claude Code session when Claude Code still has it (it keeps sessions about a month), otherwise the conversation so far goes with your next message;
- **search** by title; Up/Down and Enter open one from the keyboard, Esc goes back;
- **rename** one (its pencil, or right-click), **pin** it to keep it for good, or **delete** it; **Delete all** deletes every conversation but the pinned ones (click twice);
- **New conversation** (the pencil button, `Ctrl+Shift+O` or `/clear`) starts a fresh one; the current one stays in the history.

Conversations are deleted **30 days after their last message**, unless pinned. Change that in **Settings → Assistant → AI chat** (_Keep conversations for_, `ai.history.keepDays`; `0` keeps them until you delete them), which also deletes them all but the pinned ones. They're stored in `~/.local/state/quickshell/user/ai/history/`.

## Translator

The sidebar's second tab translates text between languages.

Claude Code keeps a transcript of every session (`~/.claude/projects/…nixbook-shell-assistant`). Those no saved chat refers to any more (a chat deleted, or expired after `ai.history.keepDays`) are removed once a day old; pinned and kept chats keep theirs.
