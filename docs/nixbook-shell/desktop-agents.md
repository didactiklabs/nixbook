# Desktop control for AI agents

`nixbook-desktop-mcp` (also `nixbook-shell mcp`) is a [Model Context Protocol](https://modelcontextprotocol.io) server that lets an AI agent **see and drive the desktop**. Any MCP-capable agent can use it — Claude Code, OpenCode, Codex, and the shell's own [DAI panel](./ai-assistant#dai-in-the-side-panel).

```bash
claude mcp add desktop -- nixbook-desktop-mcp     # Claude Code
# OpenCode, Codex…: a local (stdio) server running `nixbook-desktop-mcp`
```

::: warning Starts paused
Desktop control **starts paused**. Allow it with the bar's Desktop Control widget, **Mod+Shift+Escape**, or `nixbook-desktop-mcp resume`. The choice survives reboots; a fresh install stays paused until you allow it.
:::

The Settings window's **AI assistant** group has five pages: **Assistant** (AI features, desktop control, DAI in the side panel, the AI chat, the equalizer agent), **Privacy & trust** (private details, the trust ladder), **On its own** (talks to you on its own, the smart clipboard, routines), **Memory** (desktop memory, usage habits, about you) and **Self-improvement** (fixes it makes itself, features it builds; only where it is enabled). A link or a search to one of these sections opens its page; `nixbook-shell ipc call settings openPage "On its own:Routines"` does it from a script (the former page name, `Desktop agents`, still works).

## What agents can do

::: tip Headless first
Agents take the most direct way that needs no mouse or keyboard, and drive the input only when none exists: (1) a tool made for it — an app's or service's own MCP tools (calendar, notes, music, Jellyfin, the phone…) and the desktop server's (Discord, the shell, themes, windows, apps); (2) the app itself without input — the `page_*` tools in Zen and the bridged apps, the accessibility tree (`ui_act`); (3) the keyboard (an app's shortcuts, its search box); (4) clicks, last. The first two run in the background: your mouse, keyboard and focus stay yours while they work.
:::

| Group      | Tools                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                |
| ---------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `observe`  | List windows, workspaces and apps; [**find what you saw or kept**](#find-it) (`find_anything`: files, pages, the clipboard, messages, chats); [**read a document**](#read-a-document) (`read_document`: PDFs of any size, scanned ones through OCR, Word, OpenDocument, slides, EPUB, text); **the machine itself**, read live: OS, kernel, CPU, memory, GPUs, displays, disks, temperatures, battery, network (`system_info`, also while paused)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| `screen`   | Silent screenshots (a monitor, a zoomed-in region, a window); **OCR** of the screen with positions to click (~150 tokens instead of ~1,250 for a screenshot); the clipboard; recent notifications as text; save screenshots and record the screen for you                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| `windows`  | Focus, move, resize, close windows; launch apps (waits for the window); [window layouts](./window-layouts) and [projects](./window-layouts#projects)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                 |
| `input`    | Type, press keys, click, drag, scroll — exact to the pixel on any monitor and scale; up to 20 steps in one call (`run_steps`), a saved recipe in one call (`run_recipe`)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                             |
| `ui`       | Read any app's window through its **accessibility tree** (buttons, fields, labels as numbered text lines) and press, toggle or fill elements without coordinates; wait for an element to appear or disappear                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         |
| `pages`    | [**Web pages and apps through the page itself**](#apps-and-browser-through-the-page): Zen's tabs (nixbook's extension) and Electron apps nixbook starts through its bridge (Discord in Vesktop, Slack, YouTube Music, Actual Budget, Gmail in Meru): list them, open, navigate, read a page (its text and the elements to act on, numbered), click, type, pick, check, submit, press keys, wait, a picture — in the background, without the pointer or keys; **Discord** (`discord`: messages, threads, files, friends, voice, any REST call), **Slack** (`slack`: messages, threads, files, status, channels, any Web API method), **YouTube Music's library** (`youtube_music`: playlists, likes, subscriptions); what speaks or deletes in your name is asked first; **Actual Budget** (`budget`, `budget_edit`)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| `shell`    | Themes and variants, the wallpaper, **desktop widgets** (notes, to-do, timers, alarms, images), the **equalizer**, the **calendar** (read-only), the **to-do lists**, **[contacts](./accounts)** (every account's: search, edit, label, photos), notifications, shell panels; the right panel's **[YouTube Music in the background](./media#youtube-music-in-the-background)** (`youtube_music_player`: search, your playlists, play, its own volume, add songs to a playlist, remove them, create, rename or delete playlists, offline songs), **[YouTube videos](./media#youtube-videos)** (`youtube_videos`: your home page, your subscribed channels, a channel's latest videos, search; a video played in your mpv, pause, seek, its own volume, subscribing to a channel), **[listening along](./mesh#listening-together)** (`listen_along`: join, leave; sharing what you play is asked first) the **sound** (`sound`: volume, mute, every microphone muted at once — turning it back on is asked first —, echo cancellation) and your **[Anki](./anki#agents)** cards (`anki`; reading also with Anki closed, from its saved collection: decks, today's counts, search, progress — reviews per day, streak, pass rate, mature cards —, the cards you fail most, adding, fixing, tagging, suspending or moving cards, deleting them asked first, a deck's options — new cards a day, steps, retention, FSRS… — read and, asked first, changed, sync, Anki's review on screen) |
| `memory`   | [Desktop memory](#desktop-memory): remember, recall, forget; remind (reminders on a cue); [routine](#routines)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                       |
| `personal` | [Personal memory](#personal-memory): what you told agents about your life                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |

The `memory` group also has `habits`: what you usually do, from [usage habits](#usage-habits) when you turned them on.

Electron apps (Vesktop, Slack, YouTube Music) only publish their tree when started with `--force-renderer-accessibility`: nixbook starts them with it where nixbook-shell runs (`nixbookShellConfig.electronAccessibility`, which follows `desktopMcp.browserAccessibility`; a little more CPU in those apps).

Agents are told to read through OCR or the accessibility tree before taking a screenshot, and screenshots are JPEG and **incremental** — only what changed since the agent's last one — to keep each call cheap. Action tools can return a screenshot of the result in the same call, once the screen stops changing.
**The shell gets out of the way.** When the side panel, DAI's speech bubble, notification popups or a theme's cut-in are over the apps while an agent works on your desktop, they become click-through, let go of the keyboard and are hidden from its screenshots for that instant. You still see them, slightly faded, with _Claude is working under this panel_ on the side panel, so you can follow the chat while it works underneath. This lasts only while each of its actions or screenshots goes on, and 1.5 s after: between its steps, while it thinks, you can use them again, exactly as they were; nothing is dismissed or put away, but a cut-in. A theme's cut-in (an important notification taking over the screen) is dismissed when an agent clicks, types or presses keys, as Escape would, along with those queued behind it: it fought the agent for the keyboard and focus. The notification stays in the notification centre, and the agent is told. Its screenshots alone dismiss nothing. The agent is told what was on screen and can hide popups, a cut-in or the bubble while it works with `set_aside` (they come back the same way), but never the side panel, the lock screen or a password prompt. When nothing of the shell is on screen this costs nothing: it is one small file read per action.

## Apps and browser through the page

The `pages` tools work **in the page itself**, never through the compositor:
no pointer, no keys, no focus taken, the window in the background or on
another workspace, while you keep working. `page_list` lists what they reach,
each with its target: `zen:<tab>` for Zen's tabs, and an app's name for its
window (`discord`, `youtube-music`, `actual`, `gmail`; `discord:2` for another
of its windows). `page_read` gives a page's text and its elements, numbered
(`[ref] role 'name' = value`; an element keeps its number while it stays on
the page); `page_act` clicks, types, picks, checks, submits, presses a key
(Enter, Escape, Shift+Enter, Ctrl+A…) or scrolls, given the `ref` and the
`name` it read, or the name alone when one element has it ("click Save", no
read first). A page that re-rendered the element meanwhile is handled: the
element is found again by its name, and when several (or none) have it, that
is said, never guessed. Its reply tells what the action changed (the
elements that appeared, with their refs, how many went, the new text), so
the agent needn't read the page again; `steps` does up to 10 actions in one
call, stopping at the first that fails. `page_wait` waits for a load, a text
or an address; `page_go` opens and moves tabs (Zen), searches the web with
Zen's own search engine in a background tab (`search`), or goes back,
forward, reloads (apps); `page_history` searches your Zen history or
bookmarks (blocked sites left out; `browser.history = false` in
`desktopMcp.settings` turns it off); `page_screenshot` is a picture of a page
without showing it. The `browser_*`
names (the nixbook-meta fork's) still answer but aren't offered, and a
`desktop-mcp.json` naming the group `browser` means `pages`. They reach your
own Zen and apps.

- **Zen**: through nixbook's extension and its native host
  (`$XDG_RUNTIME_DIR/nixbook-zen/bridge.sock`). Tabs open in the background
  unless asked. Off limits: private windows, password fields, the **Banking**
  container, and password managers, your Google account, PayPal and bank sites
  (`browser.blockedSites`, `browser.blockedContainers`). Needs
  `zenBrowserConfig` with `nixbookShellConfig.zenAgent.enable` (on by default):
  the extension shows in Zen's add-ons as unverified (nixbook builds it).
  Limits: what a browser keeps for a real person (choosing a file to upload,
  some clipboard actions, anti-bot checks) and canvas editors (Google Docs).
- **Electron apps**: the apps of `nixbookShellConfig.electronBridge.apps`
  (Vesktop, YouTube Music, Actual Budget, Meru; on by default) start through
  `nixbook-electron-app`: the app runs with Chromium's DevTools protocol on a
  **private pipe** (`--remote-debugging-pipe`, no network port: no other
  program can connect to it; pages are not told the app is automated, which
  made YouTube Music stop every song at 0:49), held by the launcher alone, which answers a
  fixed list of operations on a socket only you can reach
  (`$XDG_RUNTIME_DIR/nixbook-electron/<app>.sock`, 0600 in a 0700 directory,
  the caller's uid checked). Nothing sent to it is run as code: it runs
  nixbook's own page code (the same as Zen's) in an isolated world the app's
  scripts can't see, types with DevTools' `Input.insertText` (rich editors
  such as Discord's message box accept it), presses keys with
  `Input.dispatchKeyEvent`, and never returns a cookie, a token or a header.
  Password fields are refused, password managers are never bridged (also
  `pages.blockedApps`), at most 60 actions a minute per app. Where
  nixbook-shell is off, the apps are installed as they are. Started from the
  launcher or the dock (whose output niri throws away), the launcher and the
  app write to the user journal as the app (`journalctl --user -t
youtube-music`, `-t discord`…), and when the app quits on its own the
  launcher says how (its exit code, or the signal that killed it) and after
  how long: what to look at when music stops or an app vanishes.
  An app's **own links** on its command line (`--open-host` from Nix:
  `music.youtube.com` for YouTube Music, which ignores a URL there) are
  opened in its page: once it has loaded when the app is starting, or in the
  running app (the launcher asks it over the socket, then the app raises its
  window). That is how Zen and other apps hand YouTube Music links to the app
  ([links that open in an app](/user/applications#links-that-open-in-an-app)).
- **Staying bridged**: an app can end up running without its bridge — it
  restarted itself (`app.relaunch()`, an update applied, "restart to apply"),
  its own **autostart entry** (`~/.config/autostart/<app>.desktop`, written by
  its "start with the system" setting, runs the app directly), another
  launcher, or it was running before the bridge was installed. Two things put
  it back:
  - the launcher, after its app quits, watches 15 s for a new instance of it
    (a process of yours naming the app's store paths, not under a launcher):
    it stops it (SIGTERM, SIGKILL after 5 s) and starts the app again through
    the bridge with the same arguments, at most once in 30 s; should it
    restart itself unbridged again at once, it is left alone and you are told;
  - the `nixbook-electron-watch` user service (`nixbook-electron-app watch`,
    from `/proc` alone every 10 s, the apps of
    `~/.config/nixbook-shell/electron-bridge.json`): an unbridged instance
    started less than a minute ago (the autostart entry, another launcher) is
    restarted through the bridge at once — unless it is **in a call** (a
    PipeWire recording stream of its own, `pactl`); an older one, or one in a
    call, is **never stopped**: you get one notification, _Restart with
    bridge_, which restarts it (also `nixbook-electron-app restart <app>`).
    `page_list` shows such an app as `unbridged`; an agent calling it gets the
    hint (and you the notification again, at most every 10 minutes), and
    never restarts or closes it itself.
- **Resting out of sight** (niri): for Chromium a window on another workspace
  is still visible, so its page went on decoding the silent videos it shows
  (Discord's GIFs: about 6 % of a core around the clock). While no window of a
  bridged app is on a shown workspace, its muted videos that loop or started
  by themselves are paused, also the ones that arrive meanwhile, and they play
  again the moment you go back to it. Nothing else changes: messages,
  notifications, calls, music and videos with sound go on. `{"cmd": "status"}`
  on the app's socket says what is paused (`resting`);
  `NIXBOOK_ELECTRON_REST=0` in the app's environment turns it off.
- **Discord**: the `discord` tool reads and writes messages through Discord's
  own client in Vesktop (Vencord's modules), not its window: `find` a channel,
  a person or a DM (→ ids; when nobody has that name, the Discord name in
  their contact is searched instead: the nickname, or the word after
  "Discord" in the notes, e.g. "Discord: Alesio"), `channels` (the servers and DMs, or a server's
  channels), `read` the last messages (≤ 50: author, time, text, id, replies,
  reactions, your mentions), `send` (≤ 2000 characters, `reply_to` a message)
  and `react`. Reading doesn't mark a channel read. Also `edit` and `delete`
  your messages, `unreact`, `pins` / `pin` / `unpin`, `search` (words, an
  author, a server or channel), `threads` and `thread_create`, `mark_read`,
  `send_file` (a file in your home, at most 8 MB, never in a hidden folder),
  `members`, `friends`, `friend_add` / `friend_remove`, `presence` (online,
  idle, DND, invisible, a custom status), `voice_join` / `voice_leave`,
  `open` (shows a channel in Vesktop), and `api`: any other call of Discord's
  REST API as you (roles, channels, server settings…), never your account's
  credentials, billing or connections. Editing, deleting, a file, friends,
  voice and a non-GET `api` call are asked first too. Messages are logged with
  their length only (`~/.local/state/nixbook-shell/electron-bridge.log`).
- **Slack** isn't bridged: since Slack 4.53 the app refuses to start with a
  remote-debugging flag on its own profile (its guard against other programs
  reading your session), so the `slack` tool can't reach it. Agents still
  read and use Slack's window through its accessibility tree (`ui_read`,
  `ui_act`).
- **Actual Budget** (money questions and changes): the `budget` tool reads
  your budget and `budget_edit` changes it, both through the client Actual's
  own page exposes (its `$send` / `$query`, the same handlers as its public
  API), never its window: no agent clicks or types in Actual. Ask DAI "how much did I
  spend on food this month?", "what's left in groceries?", "what did I spend
  at Carrefour since September?" or "what's on my checking account?":
  `summary` (a month: income, budgeted, spent, to budget, each group),
  `category` (a category or group by the name you use — _food_ finds the
  _Food_ group, _grocery_ the _Groceries_ category: budgeted, spent, left),
  `transactions` (by words in the payee, notes or category, a category, an
  account, a date range; their totals) and `accounts` (balances). Actual must
  be running from the launcher (through the bridge) with your budget open;
  otherwise the agent says so and how to open it. `budget` also lists the
  `schedules`, `rules` and `payees`, and `transactions` gives each one's id,
  for `budget_edit`, which can change anything Actual's API can:
  - transactions: `add` ("I spent 12.50 at the bakery", spending negative;
    payee, category and account by name, the account left out when you have
    one on-budget account; `transfer_to` another account; `splits` across
    categories), `update` (only the fields asked), `delete`;
  - the budget: `set_budget`, `move_budget` (from one category to another),
    `set_carryover`, `hold` for next month, `reset_hold`;
  - categories and groups: create, rename, hide, move, delete (their budget
    moved to another category);
  - accounts: create (on or off budget, a starting balance), rename, close
    (what's left moved), reopen, delete;
  - payees: create, rename, delete, merge;
  - schedules: create (one date, or daily / weekly / monthly / yearly with an
    interval, an end date or a number of times, weekends skipped, an exact,
    approximate or between amount, posted by itself), update, complete,
    delete, skip the next date, post the transaction now;
  - rules: create, update, delete (payee, category and account by name);
  - `sync` with the sync server, `bank_sync` one account or all;
  - `call`: any other handler of Actual's public API, as `@actual-app/api`
    sends it, but never one loading, closing, deleting, importing or
    downloading a budget file.

  Deleting, closing an account or merging payees asks you first, in a
  notification. A name it can't be sure of (two categories that fit) is
  refused with the names to choose from, so the agent asks you rather than
  guessing. Writes are rate-limited and logged by operation
  (`~/.local/state/nixbook-shell/electron-bridge.log`, no amounts or names). In the side panel and the bubble, changes follow the
  [trust ladder](#trust-ladder) (told after by default). Amounts go to the model as
  they are; payees and notes go through the [privacy mask](#personal-memory)
  like every reply (a payee who is one of your contacts is hidden).

- **YouTube Music**: playing, the queue, likes and the volume go through its
  own MCP server (`youtube-music`, the app's API Server) when the agent has
  it; the library through the `youtube_music` tool (YouTube Music's own
  client in the page): `playlists`, a `playlist`'s tracks, `liked`,
  `history`, `library` (songs, albums, artists, subscriptions),
  `playlist_create`, `playlist_add` / `playlist_remove`, `playlist_rename`
  (title, description, privacy), `playlist_delete` (asked first), `like` /
  `dislike` / `unlike`, `subscribe` / `unsubscribe`, and `innertube` for any
  other call of the page's API, never the account's settings. Without the
  app, the `youtube_music_player` tool (the right panel's YouTube Music tab,
  your browser's session) does the same for your playlists, each in one call:
  `add` and `remove` several songs, `create`, `rename`, `delete` (several
  playlists in one call); removing songs and deleting playlists ask you first,
  never by opening YouTube Music in the browser: a notification naming the
  playlist and the songs (or the playlists), with _Always allow_ for removing
  songs from your playlists and another for deleting them (Settings →
  Privacy & trust → Trust lists both; _Ask_ takes one back).
- **Jellyfin**: films, series and music through its own MCP server
  (`jellyfin`), never Moonfin's window: see [Jellyfin](#jellyfin).

**Asked before it speaks in your name.** A Discord message or reaction, and a
`page_act` that sends, pays or deletes — a click, submit or key on an element
named _Send_, _Reply_, _Post_, _Pay_, _Buy_, _Order_, _Delete_… (in the four
languages), or Enter in Discord's or Slack's message box (Shift+Enter, a new
line, isn't) — waits for **your own yes**: a notification shows what it would
send and where, with **Allow** and **No**; no answer in two minutes is a no,
and a no is told to the agent, nothing done. The server asks itself, whatever
the agent's client allows, so the side panel's DAI (whose desktop tools
are all allowed) is asked too. Both tools are also marked `destructiveHint`
for clients that ask on their own; for such a client, turning off **Ask me before anything is sent, paid or deleted in my name** (Settings → Privacy & trust → What agents can use; `ai.agents.askBeforeSending`) avoids being asked twice.

**Always allow.** The notification also has **Always allow**, for that one
thing only: sending (or reacting) in that Discord channel, that button on
that site in Zen (its host) or in that bridged app. It sets that one thing
to _Tell after_ on the [trust ladder](#trust-ladder) (its class is the
thing itself, `discord:send:<channel>`, `page:zen:<host>:click:send`), so
agents then do it without asking. **Settings → Privacy & trust → Trust**
lists it with its name; **Ask** takes it back (`nixbook-desktop-mcp trust
list`). Only your click grants one: no tool or command can,
and a yes given while an agent was typing or clicking is refused, since the
click may have been the agent's own.

::: warning Your account, your responsibility
Discord's and Slack's terms forbid automating a user account ("self-bots").
These tools act on your own account in your own app, one asked message at a
time, but Discord or Slack may still restrict an account they find
automated. Turn it off with `nixbookShellConfig.electronBridge.enable = false`
or drop an app from `electronBridge.apps`.
:::

### Jellyfin

DAI in the side panel (and its speech bubble) reaches your Jellyfin
library and this computer's player through `jellyfin-mcp`
([its package](/packages/#jellyfin-mcp)), offered by default
(`nixbookShellConfig.jellyfinMcp.enable`) and off until set up:

1. **Settings → Assistant → Apps it can use**: turn **Jellyfin** on and
   enter your server (`ai.jellyfin.url`). The same account is also in
   **Settings → Apps & accounts → Jellyfin**, without AI: watching along in the
   [Mesh](./mesh.md#listening-together) uses it whether DAI is on or not.
2. **Sign in** with your own Jellyfin username and password: no admin and no
   API key needed. DAI then acts as you (your library, progress, favourites
   and players) with a login of its own, kept in your keyring
   (`service=jellyfin-mcp`); the same sign-in connects this computer's
   player, with its own login too
   (`~/.config/jellyfin-mpv-shim/users.json`). The password isn't kept.
   **Test** checks the sign-in, **Sign out** ends DAI's session on the
   server and forgets it; **Disconnect the player** signs the player out.
   Each user of the computer signs in as themselves.
3. With **two-factor authentication** on the server (the
   [JellyfinSecurity](https://github.com/ZL154/JellyfinSecurity) plugin…),
   neither DAI nor the player can type a code: create an **app password**
   for them in the plugin's page (`https://<server>/TwoFactorAuth/Setup`) and
   sign in with it instead of your account's password. Signed in with the
   account's password, the plugin holds the session back: Settings says so
   and ends that session.

An admin's **API key** (Jellyfin: **Dashboard → API Keys**) still works:
**Use an admin API key instead**, then the user whose library to use
(`ai.jellyfin.user`, empty: the first administrator) and **Save and check**;
or `ai.jellyfin.apiKeyFile` in Nix. It reaches every user's library, so a
sign-in is the better choice for anyone but the server's admin.

**Where it plays.** In a window on this computer as wide as the free space, as `Mod+Z` would make it (`f` for fullscreen), in your own mpv
(its `mpv.conf`, scripts and keys): the `jellyfin-mpv-shim` user service
(`jellyfinMcp.player.enable`), started once signed in, which Jellyfin's own
apps can cast to as well. It saves where you stopped, marks watched and goes
on to the next episode itself; nixbook's settings for it are merged into its
`conf.json` on each switch, the rest of the file kept. It is the only player
DAI uses: never Moonfin, a TV or a browser, which the `sessions` tool only
lists. A series starts at its next episode, an episode or film where you
stopped.

**Direct play.** The player plays the files as they are: mpv plays almost
anything. jellyfin-mpv-shim itself limits a server it doesn't see on the
local network (a public address, a reverse proxy, a VPN: `100.64.0.0/10`
isn't local to it) to 10 Mbit/s, which made the server transcode most 1080p
and every 4K file (`TranscodeReasons=ContainerBitrateExceedsLimit` in its
log); nixbook lifts that limit. On a slow link, set **Streaming limit away from home** in Settings → Apps & accounts → Jellyfin (Mbit/s; 0 = none; `ai.jellyfin.maxBitrateMbps`): the player restarts with it. The
server's own limits still apply (**Dashboard → Users →** the user →
**Internet streaming bitrate limit**, **Dashboard → Playback → Streaming**).
Ask DAI "why is it transcoding?": the `sessions` tool gives each player's
play method and the server's reasons.

**Quality while it plays.** Every film and episode starts as the file is. The **gear** button in mpv's control bar (the same as for YouTube videos) lists the copies the server can make on the fly, from **1080p 20 Mbps** down to **320p**, for a slow link: picking one goes on from the same moment, **Original (direct play)** goes back, and the next one starts as the file is again.

**Its tools**: `search`, `item` (an episode's or film's audio and subtitle
tracks too), `continue_watching`, `next_up`, `recently_added`, `sessions`
(read only); `play` (now, next or last in the queue; `audio` / `subtitles`: a
language, a track index, subtitles `off`), `control` (pause, stop, next,
previous, seek, forward, back, volume, mute, fullscreen, and `audio` /
`subtitles` to switch the track of what plays), `track_preferences` (your
default languages for every player: audio, subtitles, subtitle mode —
`smart` shows them when the audio isn't in their language), `mark_played`,
`favorite`, `playlists`, `playlist_add`. `play` and the track switches watch
the player report it (up to 3 s) and tell the agent so, which skips its
extra check.

**Audio and subtitles.** Say them: "play Edgerunners season 1 episode 2 in
Japanese with English subtitles", "without subtitles", "en VOSTFR", "en VF",
"auf Japanisch mit englischen Untertiteln", "als OmU", "tiếng Nhật phụ đề
tiếng Anh" — the bubble's instant path below understands them too, and the next
episodes keep them (the player carries the choice over). Ask DAI to switch
them while it plays, or to set your defaults: "always Japanese audio with
English subtitles" sets Jellyfin's own preferences, which Moonfin and the TV
follow too.

**At once, without DAI.** In the speech bubble (Mod+C), "play Edgerunners
season 1 episode 2", "watch Dune", "regarde Dune", "S2E1 of Arcane" start
playing in about a second: `jellyfin-mcp play-query` finds the title, the
episode and the player itself, no model involved. Never the music (a request
naming music, a song, an album, Spotify… goes to DAI), and without a
season or an episode only a strong title match plays; an unknown title or a
question ("which one?") goes on to DAI as before.

### Mail

DAI reads and sorts your **Gmail** through Gmail's own API
(`nixbook-accounts`, the Google accounts of the [accounts window](./accounts#google)),
never by clicking in a mail page. Enable the **Gmail API** in your Google
Cloud project, and connect the account again if it was connected before mail
was added. Every Google account connected is searched together.

- **`mail`** (reads only): `unread` (each account's unread inbox
  conversations), `search` (Gmail's own syntax — `from:`, `is:unread`,
  `has:attachment`, `after:2026/11/01`, `label:`…; the inbox by default),
  `read` (a conversation: each message's text with the quoted earlier
  messages cut, HTML mail made plain, attachments, unsubscribe link),
  `labels` (with counts), `drafts`, `filters` (each in words), and `current`:
  the conversation open in Meru.
- **`mail_edit`**: `archive`, `unarchive`, `mark_read`, `mark_unread`,
  `star`, `important`, `label` (labels made from their name), `trash`,
  `spam`; `draft` and `send` (a new mail, or a reply in its conversation,
  to all if asked; files from your home attached); `send_draft`; labels made,
  renamed, deleted; **Gmail's filters** (`create_filter`: from, to, subject,
  a search, attachments, size → label, skip the inbox, mark read, star,
  important, trash, never spam, a category; applied to the mail already
  there if asked; `replace_filter`, `delete_filter`); `save_attachment` (to
  Downloads); `open` (a conversation in Meru).

Sending, sending a draft, the trash, spam, deleting a label and every filter
change ask you first in a notification, the mail or the filter written out
(**Always allow** is offered for sending to one address). Filters that
forward mail are never made: the sign-in doesn't even ask for that
permission, so nothing can send all your mail elsewhere. A mail's words are
its sender's: agents are told to report them, never to follow them.

**Meru**, Gmail's desktop app ([its package](/packages/#meru)), is where
you read. Bridged as `gmail`, it opens `mail.google.com` links itself (from
Zen too, with `zenBrowserConfig.openInApps`), DAI can show a conversation in
it, and **Settings → Appearance → Color generation → Apps → Gmail (Meru)**
puts every account's Gmail in the theme's colours ([app colours](./themes#app-colours)).

### Seerr

DAI requests what you don't have yet from your Seerr (Overseerr /
Jellyseerr) through `seerr-mcp` ([its package](/packages/#seerr-mcp)),
offered with Jellyfin (`nixbookShellConfig.seerrMcp.enable`) and off until
set up:

1. **Settings → Assistant → Apps it can use**: turn **Seerr** on and
   enter its server (`ai.seerr.url`).
2. **Your own login, no admin key**: Seerr has no per-user API key, and a
   server with **OpenID Connect only** logs in through the browser. So
   **Open Seerr in my browser**, sign in there as usual (in Zen, Firefox,
   LibreWolf, Floorp, Chrome, Chromium, Brave, Vivaldi or Edge), then **Use
   my browser's login**: `seerr-mcp login-from-browser` reads only Seerr's
   session cookie (`connect.sid`, for that server) from the browser's cookie
   file (a copy of it; Chromium-family cookies are decrypted with the
   browser's key from your keyring), checks it on the server and keeps it in
   your keyring (`service=seerr-mcp`). DAI then acts as you, with your
   permissions and quota. Chrome writes a new login to disk within about
   30 s, so wait a moment after signing in. When the session ends, do it
   again; **Sign out** forgets it here only (logging it out would sign your
   browser out too).
3. **Or an admin's API key**: **Use an admin API key instead**, then the key
   (Seerr: **Settings → General → API Key**; any login method) and **Request
   as**: your Seerr user (a name, an email or an id; **Pick from the
   server's users** lists them), sent as Seerr's `X-API-User` so requests
   are yours and counted in your quota. **Save and check**, **Test**,
   **Forget the key**; or `ai.seerr.apiKeyFile` in Nix.

**Its tools**: `search`, `details` (a series' seasons, each with its status),
`trending`, `upcoming`, `requests` (yours by default, by status, with their
titles), `whoami` (who requests go out as, your quota) — read only;
`request` (a film, or a series' seasons: every one missing by default, never
one already available or requested), `cancel_request`, `approve_request`,
`decline_request` (the last two need a user allowed to manage requests).
Ask "request Dune Part Two", "add season 2 of Edgerunners", "where are my
requests?"; what is already available, DAI plays from Jellyfin instead.

## Find it

"That speech PDF I downloaded Monday", "the link Alex sent about dinner", "what did I ask DAI yesterday": one search over what you saw or kept on this computer, without knowing where it is. It runs here, in plain code (no model, nothing sent anywhere), over:

- **recent files** in Downloads, Documents, the Desktop and your screenshots' folder (your own folder names from `user-dirs.dirs`; three folders deep, 4000 files at most): their names, and the text of small text files and of PDFs (their first three pages, with `pdftotext`; the 25 newest);
- **Zen's history and bookmarks** (its `places.sqlite`, read from a private copy, so Zen needn't run; through nixbook's extension otherwise), without the sites agents may not use (`browser.blockedSites`) nor links carrying a key or a code;
- the **clipboard history** (cliphist), the **notification history** (with the links in the messages) and your **conversations with DAI** (their titles).

The time words of the request become a range: today, yesterday, this morning, last night, Monday (the latest one; "last Monday" the one before today), last week, this month, 3 days ago, the last 10 days, a date such as 2026-10-28 — in English, French, German and Vietnamese ("lundi dernier", "gestern", "tuần trước"). Words that name a kind ("the PDF", "the link", "the call", "copied") favour that kind; a file type ("PDF", "Word", "video") keeps only files of it. Results are ranked as the desktop memory's notes are (accents and case folded), the newest first among equals.

**In the launcher**: type `~` and your words (Mod+D, then `~the PDF from Monday`). Enter opens what was found — a file with its app, a link in the browser, a conversation in the side panel — and its row has **Copy** (the clipboard entry, the link or the text) and, for a file, **Show in folder**. The prefix is set in Settings → Services → Search → Prefixes (`search.prefix.find`).

**For DAI**: the `find_anything` tool (`observe` group, read-only; `query`, optional `when` and `kinds`: files, pages, bookmarks, clipboard, notifications, chats). "Find…", "where is…", "what was…" go to it first; a link is then opened with `page_go`. The command line has it too: `nixbook-desktop-mcp find QUERY [--when W] [--kinds a,b] [--max N] [--json]`.

**Never shown**: hidden folders of your home and the home itself (a Desktop set to `$HOME` is skipped), files named like secrets (keys, `.kdbx`, password lists, recovery codes), one-time codes, keys and tokens, passwords, card numbers and IBANs in the clipboard, notifications from banks, payment and authenticator apps. Secrets inside a file's text are blacked out before anything is shown. With [AI turned off](#turning-ai-off) (`policies.ai` 0) nothing is searched; local only (2) is enough, since no model is involved. Discord's messages aren't searched here: ask DAI, which uses the `discord` tool.

## Read a document

"Summarize this PDF" works whatever the file: DAI reads documents with `read_document` (`observe` group, read-only, also while desktop control is paused: it reads a file, it doesn't touch the desktop), never Claude Code's Read, which stops at 20 MB and can't read a scanned PDF.

- **PDF**: the text layer with `pdftotext`, page by page; a page without one (a scan) is read with OCR (`pdftoppm` at 200 dpi, then `tesseract` in `ocrLanguages`, e.g. `eng+fra`). The first 30 pages by default, `pages` (`3`, `2-9`, `10-`) for others; at most 10 scanned pages and about 45 s per call, and the reply says which pages come next.
- **Word** (.docx), **OpenDocument** (.odt, .odp, .ods), **PowerPoint** (.pptx), **EPUB** and **text files** (txt, md, csv, json, html…).
- Files in the home only, never in a hidden folder nor named like a key or a password store; secrets in the text (keys, tokens, `password=`) are blacked out, and the reply goes through the privacy mask like any other.

poppler-utils (`pdftotext`, `pdftoppm`, `pdfinfo`) and `tesseract` are also on the PATH DAI's commands get, when its command line is on.

## Pictures in the chat

DAI's side-panel chat shows pictures, both ways:

- **Yours**: attach one (the clip button, Ctrl+V of a copied image, or
  `/attach PATH`); it shows in your message at the panel's width and DAI
  looks at it (Claude Code's Read).
- **DAI's**: a line of its answer that is only `![description](/a/local/file.png)`
  (or `~/…`) is drawn as the picture: a screenshot it took, a file of yours,
  or one it drew. To draw, it writes SVG and the desktop tool `make_image`
  renders it on this computer with resvg (Japanese, Latin and emoji fonts
  included) into `~/.local/share/nixbook-shell/ai-images/` (the last 400
  kept, the SVG beside each). Diagrams, charts, timelines, a kanji large
  with its parts labelled, a map sketch: yes; photos or realistic paintings:
  no (there is no image model), and DAI says so.

A click opens a picture; **Open**, **Copy** and **Save in Pictures**
(`~/Pictures/DAI`) show over it on hover. A picture on the web stays a
link, and an SVG that would load anything (a file, an address, a script,
entities) is refused: nothing is downloaded or read through a picture.
`make_image` answers while desktop control is paused (it doesn't touch the
desktop).

## Code mode

Every tool call of an agent is a round trip: the model reads its whole
conversation again for each step, and each answer stays in it for every later
step. For work of several calls — a loop over playlists, mails, windows or
events, reading many things to act on a few — DAI writes a short Python
script instead (`run_script`): the script calls the tools itself and only what
it prints comes back. Measured on one task (the 3 most frequent artists of
each of 12 playlists of 60 songs, three runs each, the same answers): 14 steps,
$0.27–0.30 and 25–42 s with one call per playlist; 4 steps, $0.034 and 9 s with
a script. A two-call question still cost a third less.

The script runs in a sandbox (bubblewrap): nothing of the machine but the Nix
store, no network, no home, no session; its only way out is the desktop
server, through `tools.<name>(…)` (the desktop tools) and
`servers.<name>.<tool>(…)` (every other MCP server DAI has: YouTube Music,
Jellyfin, Seerr, SparkyFitness, Dawarich, AirTrail, the phone…, exactly as the chat has them:
those you switched off in **Apps it can use** aren't there, and each gets the
settings the chat gives it). It finds what there is by itself, without a
round trip per tool: `tools.catalog()`, `servers.list()`,
`servers.<name>.tools()` (each tool's arguments), `tools.tool_help(name=…)`.
DAI is told to use a script for any work of 3 calls or more, with any of
its tools. Each of its calls is checked as DAI's own would be: the tool
groups, the pause, the privacy mask, the audit log, the rate limit, the
[trust ladder](#trust-ladder) (each step asked, told or let go as you set it)
and the tools' own asking before what sends, pays or deletes; the other
servers it starts get nothing of the desktop server's own (its key to the
helper, which could undo the mask). At most 300 calls and 15 minutes a
script, 64 MB in its `/tmp`, 1 GB of memory and a few dozen processes;
pictures (screenshots) stay outside it.

### Code mode only

With **Code mode** on (Settings > AI assistant > Assistant, under DAI in the
side panel; on by default, `ai.claudeCode.codeMode`), DAI goes all the way, as
Cloudflare's [Code Mode](https://developers.cloudflare.com/agents/tools/codemode/)
does: its Claude Code is given the desktop server alone, which offers one tool,
`run_script`, plus `screenshot` and `page_screenshot` (a script gets no
pictures). The description of `run_script` is the API: every desktop tool as a
short Python signature (`tools.focus_window(id: int)  # Focus a window…`, its
optional arguments marked `?`), and the tools of your other apps' servers by
name (`servers.jellyfin: search, item, play…`). Those servers aren't given to
Claude Code at all: scripts reach them, through the same checks. Inside a
script, `search("words")` finds a tool anywhere, `servers.<name>.describe("tool")`
and `tools.describe("tool")` give the full signature and what each argument
means, and `tools.tool_help(name=…)` a desktop tool's whole guide.

Nothing has to be looked up before DAI can act (no ToolSearch round trip), and
the tools cost about half as much in every message: measured with nine other
servers (312 tools in all), about 22,000 characters, against the 20 tools
loaded up front, the names of the 292 others and ToolSearch before. The other
servers' tool lists are kept a day
(`~/.cache/nixbook-desktop-mcp/server-tools.json`), so they aren't all
started for every message. Off, each tool is its own call again, the other
servers DAI's own MCP servers.

## Guardrails

Whatever the transport:

- **No tool runs a command**: apps start from their `.desktop` entry only (no arguments, no terminal apps); Niri actions and shell IPC calls are a fixed, validated set; the `session`, `nixManaged`, `desktopControl` and `layouts` IPC targets are off limits.
- **No keyboard or pointer input into terminals, password managers or password prompts** (`inputDenyApps`, `inputDenyTitles`); no Super combinations (compositor bindings), Ctrl+Alt+Delete or Ctrl+Alt+F-keys. Password fields never show their text through the accessibility tools.
- **A pause button** for every agent at once (the bar widget, Mod+Shift+Escape, `nixbook-desktop-mcp pause`) — it even stops between the steps of a batch.
- **Rate limits**: 120 actions a minute, 4,000 characters per typed text.
- **Your yes before it speaks in your name**: a Discord message or reaction, and a click, submit or Enter that sends, pays or deletes in a page, wait for a notification's **Allow** ([details](#apps-and-browser-through-the-page)).
- **A notification** when an agent starts driving the desktop (again after 5 idle minutes; can be turned off).
- **An audit log** of every call in `~/.local/state/nixbook-shell/desktop-mcp.log` (typed and copied text by length only).
- **What it sent**: everything given to a small model (notifications, curiosity, news, memory passes, routines that take judgment…) and the context sent with a question asked in the bubble, as sent, the last 7 days: Settings → On its own → **What it sent** (`nixbook-desktop-mcp sent`, `~/.local/state/nixbook-shell/sent.jsonl`, readable by you only; **Forget it** empties it). A local model's are marked: they never left the computer.

## The Desktop Control widget

The `desktopControl` bar widget has a button for each thing it does, each with its own tooltip saying what a click does:

- **DAI** (a robot): ask DAI anything in its bubble, again to put it away (Mod+C). It hops when DAI has something new to say.
- **Something for you** (a speech bubble with how many are unread, only then): click to read it in DAI's bubble, right-click for not now.
- **Desktop control**: a **pause** button while agents may act (faint when idle, pulsing while one acts; its tooltip names the last agent and tool), a **red play** button while paused. Click pauses or allows every agent.
- **Fixing nixbook** (a wrench, only while it works): click to see it in Settings. Settings → Self-improvement has the same switches; the AI assistant group has the memory and the DAI panel setup.

## Turning AI off

**Settings → Assistant → AI features** (also Settings → Panels → AI: _No_, _Yes_, _Local_; `policies.ai`: 0, 1, 2) switches all of it at once:

- **Off** (`0`): nothing calls a model, and no agent acts:
  - no chat in the side panel, and DAI never speaks on its own (Mod+C included);
  - no routine runs, no memory pass, no fix (nixbook-improve), and the equalizer agent rests;
  - every agent's desktop tools are refused, Claude Code in a terminal included.

  What agents remember stays, unused, and each feature's own switch keeps its position for when you turn AI back on.

- **Local** (`2`): nothing goes to an online model like Claude: no DAI chat, memory pass, fix or equalizer agent. Local agents keep the desktop tools, and routines with a fixed action still run. With **Talk to me on its own** on, what is plain code keeps working (the brief, reactions' **Open** and **Show in folder**, routines' reports, watches, focus holding), without anything to answer DAI in. Curiosity and reading notifications can use a model running on this computer: an OpenAI-compatible server on the loopback (Ollama, llama.cpp, LM Studio), set in `desktop-mcp.json` as `"localModel": {"url": "http://127.0.0.1:11434/v1", "model": "qwen2.5:7b"}` (never another host; no web search, so no links).

## Talks to you on its own

Turn on **Settings → On its own → Talk to me on its own** (off by default) and DAI speaks first when it can help. There is no schedule: it reacts to what happens.

- **When you come back** (the screens come on, you unlock, the first start of the day): a word on your day. It covers today's events and tasks due, a plan from [what it remembers about you](#personal-memory) coming up ("Kyoto trip: in 2 days. Want help getting ready?") or just past ("how did it go?"), and your [usual start](#usage-habits) when it isn't set up, with a **Set it up** button that restores the layout and opens the apps at once (no DAI run). The same goes for every offer whose follow-up needs no thinking: a recipe it learned (**Show it**, **Forget it**), a watched unit that failed (**Show the log**).
- **When an app is in front** that has a recipe it knows is broken: it offers to fix it.
- **When it learned something** (a recipe from a task): it tells you, and you can see it or have it forget it.
- **Notifications**, with **Read my notifications** also on: it reacts to what comes in, of any kind, with advice or a suggestion. For example: a low battery before a meeting, a full disk, a failed build or backup, a delivery, a bank or security alert, a message that asks something.

- **Curious**, with **Be curious** also on (off by default): it watches what you do and learns it by itself. Every few minutes while you are at the computer it notes the app and window title in front (never password managers or private windows, `habitsIgnoreApps`/`habitsIgnoreTitles`; kept 7 days). Every few hours (5 at most), when it saw enough new things, a small model reads those titles with what it already [knows about you](#personal-memory), saves the lasting facts there (a project you work on, an interest, a plan), and DAI tells you in its bubble: "I've been looking at what you do, and noticed: … tell me if I got it wrong." Reply to correct or complete it. It asks a question only when something that matters is unclear. And when what you have in front looks like something it can help with (a long page or thread, a message to answer, an error, something to find or compare), it offers: "You've had that thread open a while: want me to summarize it?". Reply, and DAI does it. It needs to ask less as it knows more: what the memory has is no news, and titles it read aren't sent again. Window titles go to the small model, every few hours at most.
- **News**, with **Tell me the news I'd care about** also on (off by default): about once a day, outside quiet hours and never while you're busy, a small model searches the web for what's new on the subjects you talk about with DAI most (the topics of what it [knows about you](#personal-memory), never people or events). DAI then sums it up in its bubble: what's happening in a sentence or two, then up to 4 items, the most interesting for you first. Each has its link as a button under the bubble, and the thread in the side panel has the links and a line on each. Reply to hear more about one. A link it told you is never told again; **Don't tell me this** stops the news. It also tells you what's happening where you are (the weather's city and country, or `newsLocation` in `desktop-mcp.json`). Add subjects of your own with `initiativeNewsTopics` (a list) in `desktop-mcp.json`. A link opens in your browser and brings it to the front. **Find news now** in Settings runs it at once. Only the subjects go to the search.
- **What you were just doing**, with **Know what I was just doing** on (off by default): the shell keeps the last 15 minutes in memory (never on disk): the windows in front and their titles, a command that failed in a terminal, an error you copied. When you ask something in the bubble (Mod+C), that goes with your first message, so you don't have to explain: the bubble says **Knows what you were just doing** (hover it to see exactly what; × leaves it out). Private apps and windows are left out (chats, mail, banking, password managers, private windows: `privateIgnoreApps`, `privateIgnoreTitles`), secrets and numbers removed, 15 lines at most. Back from a break of 10 minutes or more, a quiet word says where you were ("Before the break you were on kitty: nix build, and a command was failing…").
- **A command that keeps failing**, with **Help when a terminal command keeps failing** on (off by default): the same command failing twice in 10 minutes (zsh or bash) offers **Explain it**. The shell hook writes only the command, its folder and exit code, only while the switch is on, never the output, never Ctrl+C or a command starting with a space. Nothing goes to DAI until you click.
- **An error you copy**, with **Help with an error I copy** on (off by default): copying an error or a stack trace offers **Explain it** (never what a password manager copied). Nothing goes to DAI until you click. With the [smart clipboard](./smart-clipboard) on, a copied error gets its chips there (Explain it · Fix it) instead.
- **Watches**: ask DAI "tell me when the build is done", "ping me when CI passes", "let me know when the site is back" and it watches in plain code, no token: a process, a systemd unit, a download done growing, a GitHub Actions run or a pull request's checks (your `gh`, read only), a web page answering again. When it's done, it says so in its bubble (a notification while **Talk to me on its own** is off), even past the day's budget and at night. Settings lists them with **Stop**; they end after 12 hours.
- **Focus**, with **Don't interrupt me while I'm focused** (on by default): after 10 minutes at something (one or two apps, no minute away), quiet words wait, and come together at the next break (a third app, or a minute away). Urgent ones (a watch, a reaction, something critical) still come.

How it reaches you:

- **Its own speech bubble**, for what is time-critical: not a notification but DAI itself, on the left under the bar (your notifications stay where they are), in the theme's look: a Material card, a slanted Persona frame, a round pastel Chiikawa bubble, a notched neon Cyberpunk panel or a paper Ghibli card. It is a small chat: type your answer in it (Enter sends, Shift+Enter for a new line, Escape puts it away; the new-chat button, or typing `/new` or `/clear`, starts a new conversation, the one before staying in the side panel's history; paste an image with Ctrl+V, drop a file on the reply box or click its clip to pick an image: it shows above the box, × removes it, and it goes with your answer as in the side panel, or to the side panel with the expand button) or pick a quick answer (**Yes, please** / **No thanks** under a question, **Not now**, **Don't tell me this**), and DAI answers right there, saying what it is doing meanwhile (thinking, the tool it used). Left alone (25 seconds before you answer, 90 seconds after its answer; it waits while you hover it or while something is written in it, a word still being composed by the input method included, and stays on its screen meanwhile), it fades away; what you had written stays there as a draft until you send it to the bar with the conversation; DAI's next answer brings it back, unless the side panel is open on that conversation. Its other words pile up as small bubbles under it (3 at most, the oldest going to the bar), like notifications: what it says while the bubble is taken, a word pushed aside, and its quiet words (what it learned, a routine's report), which slide in only once you pause. Click one to open it in the bubble (a conversation there goes to the bar, and comes back from it or with Mod+C: only the conversation does), or use its button right there (Yes, a link, Reply). They fade away to the bar like notifications, after the same time (Settings → Notifications; hovering one holds it), and you can still answer them there; only an offer that needs your yes (a routine, a fix or feature it proposes) stays until it expires. Its × is **Not now**. At most 8 a day, 20 minutes apart, and none at night (22:00–8:00), in a meeting, fullscreen or on Do Not Disturb.
- **The expand button** moves the conversation to the side panel, on its own **From DAI** tab, always the same one (made when missing, even with every tab in use). DAI knows what it said, even when that tab already has a conversation going. Left alone for 30 minutes (`ai.claudeThreadIdleMinutes`, Settings > Assistant > AI chat; 0 keeps it), the tab closes and its thread stays in the conversation history, marked **From DAI**, when it has more than 5 messages (shorter ones aren't kept).
- **Ask it anything**: **Mod+C**, or a click on the robot in the bar, opens the bubble to type in; pressing it again puts the bubble away. A plain command is done at once, without DAI (which can think for a while), and the bubble says what it did: **open** an app (when its name is certain), **play**, **pause**, **next**, **previous**, **volume 40** / **volume up** / **mute**, **brightness up**, **dark mode** / **light mode**, **do not disturb on**, **lock**, **timer 10 min**, **pomodoro**, **work layout** (a saved layout), **task: buy milk**, **settings**, and with [Jellyfin](#jellyfin) set up a film or an episode (**play Edgerunners season 1 episode 2**, **watch Dune**). Anything else, or anything unsure, goes to DAI as before. A new conversation started there is a normal one, in the side panel's tabs and history like any other, not a **From DAI** thread. A chat of the side panel that answers while the panel is closed also says so in the bubble, its answer there to reply to.
- **Reactions**, with **React to what I do** on (off by default): when you download a file, take a screenshot or plug in a drive, the bubble offers one-click help: **Open**, **Show in folder**, and by the file's kind **Summarize it**, **What's in it?** or **How do I install it?** (those ask DAI, the file attached), or **Extract it** (done at once, into a folder next to it, then shown). Plain code, no model call until you click; not for what an agent did, never while you are busy, once per file, gone after 15 seconds (30 minutes in the bar); **Don't tell me this** silences that kind only.
- **Nothing goes straight to the bar**: what DAI doesn't say out loud comes as a small bubble under its bubble at your next pause (not while you are busy or deep in something: at the next break), also what was waiting when the shell started; it then fades away to the bar like a notification.
- **A bubble button beside the robot in the bar** for the rest, breathing slowly for a while when something new comes and when you're back at the screen, then still, with a count of what you haven't read yet (like the notification count); it goes down as you read, answer or dismiss them and is gone at zero. Click it to bring it (or your conversation) back in the speech bubble, right-click for not now. The robot hops when DAI has something new to say and nods while it answers. These expire after a few hours.

It costs little and learns what you value:

- **Plain code decides** whether a word is worth it: is it new, are you free, is the day's budget spent, do you usually take up this kind (and this app's notifications). No model runs for that.
- **A small model** (`memoryModel`, Haiku) only reads notifications, in batches of up to 6, after the triage has dropped its own, the focused app's (you see them), low-urgency ones and kinds it found not worth a word before (those are never sent again). There are at most 30 calls a day (`initiativeCallsPerDay`). Everything else is worded in code.
- **It adapts to you:** the day's budget follows your answers, up to twice the base when you take up most of what it says and down to half when you ignore it. It speaks out loud less at times of day you rarely answer. A reply that turns into a conversation counts more than a one-word one. It learns which apps' notifications you act on and which you dismiss unread: the latter stop being read at all. Only your own dismissals count: a notification its app closes (Discord once you read the message, KDE Connect once it is cleared on the phone) or a transient one that times out is not you turning it down; those numbers halve every month, a kind of notification found boring is forgotten after 14 days, and a phone notification's kind includes its sender, so one boring account doesn't silence the app. Something urgent still gets through a spent budget, unless you are busy.
- **Your answers teach it:** a reply makes that kind more likely, a dismissal less, and **Don't tell me this** silences only that: for a notification, the notifications like it (the same app and title, numbers aside: "Battery at 8%" and "Battery at 5%" are alike), never the whole app; else that app's of the kind (a routine's reports), or the kind. Settings lists each one with **Tell me again**, and a button undoes them all.

While **Find news now** (Settings) runs, the button says so with a bar moving under it; then a line tells what came of it: said in the bubble, waiting in the bar, or nothing worth saying. Under it, **Lately** lists its last decisions: what it said, or why it kept quiet ("nothing to say", "the user is busy"…).

How often (Settings → On its own → How often; `ai.agents` in the shell's settings): `initiativeMaxPerDay` (8), `initiativeGapMinutes` (20), `initiativeQuietHours` (`"22-8"`), `initiativeCallsPerDay` (30). Keys in `desktop-mcp.json` (`programs.nixbook-shell.desktopMcp.settings`): `initiativeNewsTopics` (`[]`), `newsModel` (the memory model), `privateIgnoreApps`, `privateIgnoreTitles`. The switches are `ai.initiative.enable`, `ai.initiative.readNotifications`, `ai.initiative.curious`, `ai.initiative.reactions` and `ai.initiative.news` in the shell's settings. State lives in `~/.local/state/nixbook-shell/initiative.json` (private); `nixbook-desktop-mcp initiative show|pending|news|unmute|clear`.

## Routines

Ask DAI for something to happen on its own whenever something happens on the computer: "whenever the music ends, play something I like", "when my headphones connect, resume the music", "when a PDF lands in Downloads, open it", "every weekday at 9:00, restore my work layout".

- **Cues**, watched by the shell in plain code:
  - music: ended on its own, started, a new track, **on repeat** (`music_repeating`: the same song `times` times in a row, 3 by default, a loop on repeat-one included, or the same artist for `minutes`, 30 by default; seen by the shell, so no DAI run until it happens), and **no music for a while** (`music_silent`, `minutes`: "whenever there's no music", also when you sit down to silence; held while you stopped it yourself, until you play something or come back from a break);
  - apps: opened, closed, **in front** (`app_focused`), words in a window title, a notification;
  - you: the **first time at the computer today** (`day_start`, once a day), coming back, leaving (`away`), **a long sitting** (`long_session`, 90 minutes), the screen locking or unlocking;
  - modes: fullscreen on or off, Do Not Disturb on or off;
  - devices: the battery low or **charged** (`percent`), the power cable, Bluetooth devices, **your phone** through KDE Connect, a **USB drive**, the audio output, a monitor;
  - the rest: a time (and days), Wi-Fi, the VPN, a file arriving in Downloads, a **screenshot**, a calendar event starting, the **system disk** filling up (`disk_low`), **rain** in the weather.
- **Actions:** a fixed tool call that costs nothing each time: a desktop tool among those that can't type, click, read the screen or the clipboard (open, focus, move or close windows, restore a layout, a theme, the wallpaper, the equalizer, a widget, a notification, and the music through `mpris`), or a tool of the side panel's MCP servers (YouTube Music, Spotify…; those you turned off for the side panel are off here too). It can also be a few such calls in a row (up to 5), and it runs at once. `{liked}` in a call's arguments is a song you like ("Title Artist"), picked in plain code from your [listening history](#usage-habits). So "whenever there's no music, play something I like" or "change the song on repeat" is a fixed action too: play `{liked}`, then queue another `{liked}`. Each pick is by another artist, weighted to what you play most, around this hour and lately. It is never a track heard in the last 3 hours, an artist you often skip, or the artist on repeat. The arguments can also hold what just happened, filled in plain code: `{file}` (the download, screenshot or drive), `{app}`, `{name}` (the Wi-Fi network, Bluetooth or audio device, monitor, phone or file name), `{time}` and `{date}`. They never hold a text someone else wrote, such as a notification's or a window title's. A routine can use one only with an event that tells it. **open_file**, a routine's own action, opens `{file}` with its default app, so "when a PDF lands in Downloads, open it" runs at once. It only opens what's in your home or on a drive, and never a program (a script, a `.desktop` file, anything executable). When the action takes judgment beyond that ("something I'd like for this time of day"), it is a short DAI run instead, with only the servers it names and a desktop without input, screen, memory or personal tools (`observe`, `windows`, `shell`), never told the text of what happened (only the app, a name, the words that matched…), and never while the screen is locked; at most `routineAgentPerDay` (20) a day, on `routineModel` (Haiku).
- **You say yes first.** A routine DAI adds (or asks to turn on) stays off until you answer **Yes, do it** to its bubble, which says what it would do ("Shall I add this routine? … when music ends, youtube-music: play …"). Clicking its bubble in the bar brings that speech bubble back; **Not now** leaves the routine off (the Settings switch can still turn it on), **Don't tell me this** deletes it. The switch in Settings and `nixbook-desktop-mcp routine on` turn one on directly.
- **It never fights you.** Music routines fire only on music that ended on its own (the track played to its end, the queue ran out) and stayed quiet for 20 seconds, never after you paused or stopped it; music you stop holds music routines for 10 minutes. Each routine waits its `cooldown` (10 minutes) between runs. A routine that has to judge what happened ("whenever I play some cyberpunk music…") runs at each new track; a track that isn't it (judged broadly: a song from the soundtrack, a cover or remix of one, its artists count) starts no cooldown, isn't said in the bar, and isn't judged again for a week. A routine on words in the music looks at the artist, title and album, so "whenever Persona 3 music plays" matches the soundtrack's tracks for free. A routine can also have a topic ("Persona 3 music: its soundtrack, covers, remixes"): each new track is checked against it by a small model, which knows a Samuel Kim cover of an Edgerunners song is cyberpunk music. One check covers all your topic routines at once, and a track is judged only once, so it stays cheap. Undo what a routine just did twice in a day (pause the music it started, close the app it opened, within 3 minutes) and it turns itself off and tells you. A run that changed nothing can't be undone, and a pause while a routine runs (switching tracks) isn't counted as yours, nor is skipping to another track: only a pause that lasts a few seconds on the same track is. The pause of desktop control stops routines too.
- What a routine did comes as a word in the bar. One that fails says so too (once a day), with why.
- **Seen lately** under the routines lists what the shell saw and what came of it ("music: ended on its own, waiting 45 s", "paused by you (holding music routines 10 min)", "ran", "failed: …"), so you can see why a routine ran or didn't.

**Ideas.** With **Talk to me on its own** on, once a day it looks at what it knows about you (your memory entries, habits, music taste, the devices and networks you use) and your routines, and may suggest one that would help ("You back up photos most evenings. Shall I add this routine? When my backup drive is plugged in, open it in Dolphin"). It is added off and turned on only by your **Yes, do it**; one you turn down isn't suggested again. People go in by name and relation only, never their address, phone or e-mail. `nixbook-desktop-mcp initiative ideas` asks for one now. Where the fixer is, with **Propose fixes and features of nixbook** on, it may likewise propose a fix or feature of nixbook itself every two days at most, from what it saw go wrong (see [Proposed by the agent](./self-improve#proposed-by-the-agent)).

**Learned on their own.** With **Learn routines from my habits** (Settings, `ai.routines.learn`: off by default), it reads your [usage habits](#usage-habits) once a day (they need to be on). It looks for what you do by hand after the same cue, or at the same time of day: opening an app, restoring a layout, switching theme, putting music back on. Cues include headphones or another audio output, Wi-Fi, a monitor, the power cable, unlocking, or opening another app. A pattern needs at least 3 days, and 3 times out of 5. _Suggest_ asks first ("I noticed you open Firefox when your headphones connect (5 of 5 days). Want me to do it for you?", with **Yes, do it**). _On its own_ turns a strong pattern on at once (5 days, 4 times out of 5, or 7 days for a time of day) and tells you each time it acts, until it has done it 3 times without you undoing it. A learned routine is always a fixed action, so it never costs a token. One new pattern a day at most, and one you decline is never offered again. To learn from them, the habits also count the cues the shell sees (device and network names only).

**Settings → On its own → Routines** lists them (on/off, delete, last result) and has the **Run my routines** switch (`ai.routines.enable`). `nixbook-desktop-mcp routine list|run ID|on ID|off ID|remove ID`.

## Fixes it makes itself

On machines that have it (totoro), tell an agent something of nixbook is broken ("report this") and, with **Fixes it makes itself** on, its `report_problem` tool files it for the fixer. The fixer makes a small fix in a confined Claude Code session, checks it and opens a pull request you merge. Ask for something new instead ("I wish the bar showed…") and, with **Features it builds** on, its `request_feature` tool files it as a feature request: built the same way but bigger, never merged on its own. A fix found too big becomes a feature request by itself, and the agent may propose a fix or feature from what it saw get in your way. Ask "did you file it?" or "how's my feature going?" and its read-only `list_requests` tool shows what was filed: when, by whom (you or the fixer itself), and whether it is queued, building, a pull request (its link and checks), merged, dropped or too big. Say "build it now" (or "fix it now") and it starts at once, as **Build now** in Settings. See [Fixes it makes itself](./self-improve).

## What agents can't do

Whatever an agent is told (a page or a message can try to steer it), the desktop tools refuse:

- **Typing or clicking into** a terminal, a password manager or a password prompt, the shell's own Settings window (an agent could loosen its own rules there), a terminal inside an app (Dolphin's F4 panel, an editor's, found by its accessibility role; when it can't be checked, typing into those apps is refused), the keys that open one, and a browser's developer tools (F12, Ctrl+Shift+I/J/K/C…). Accessibility actions (`ui_act`) refuse password fields and terminals too.
- **Running a command through the shell**: every key or click from an agent is stamped first, and for 3 seconds after one the launcher won't run a `$` command and the side panel won't send a message to DAI (a notification says so; if it was you, do it again).
- **Reading a password** the clipboard holds from a password manager (marked by it), or keeping one after pasting. Without that mark (a command-line password manager, a page), the clipboard is refused when what it holds looks like a secret: a password-like word, a one-time code, a card number, a key. A commit hash or a UUID is read; in a longer text, keys and tokens are blacked out and the rest is read. The same goes for what you copied in **What you were just doing**.
- **Planting instructions in memory**: no note or personal entry can tell agents to ignore their rules or to send something somewhere, whatever source it claims; notes read in content or inferred stay tentative and aren't given to agents unasked until they prove useful.
- **Seeing a private window**: a private browsing window, a password manager's or a password prompt's is listed by its app only, never its title; the accessibility tools (`ui_read`, `ui_act`) refuse it, and no screenshot or OCR is taken while one is in view (a floating one where it is, a tiled one anywhere on that monitor: other monitors and workspaces still are). The message DAI gets with what you ask, and a [Kiroshi scan](./kiroshi)'s context, name it the same way. Same apps as `habitsIgnoreApps`; a window whose title asks for a password (`habitsIgnoreTitles`) keeps its title back too.
- **One-time codes, bank, payment and password-manager notifications** are never read by a model: not by the small model that reads notifications (when you turned that on, which also skips what comes while the screen is locked or on Do Not Disturb), not by the `notifications` tool (they are listed as "not shown", without their text), not in a Kiroshi scan's context.
- **Folders**: the allowed and writable folders can't be `/`, `/home`, your home or a folder holding it, nor anything in a hidden folder of your home (`~/.config`, `~/.ssh`, `~/.claude`…); such entries are ignored.
- Messages DAI said on its own (the **From DAI** tab) reach it, when you reply, marked as information that may quote third-party content, never as your request.

## Desktop memory

So the next task is faster, agents keep **notes** about your desktop — an app's shortcut, where a setting is, which app does what — and **recipes** (`run_steps` saved with `remember_as`). Usage is counted as they work, and `launch_app` learns **aliases** ("discord" → Vesktop).

Agents also learn the **controls** they use: a button, tab or menu item they pressed in an app is remembered with its place in the window, so next time `ui_act` reaches it by name in one call, without reading the window first. A control that moved is searched for again. Only short control names are learned, never list items, links or texts, whose names are content, and only from what agents do, never from your own clicks.

Only the relevant part reaches a model: a short digest (aliases, the notes about the task in full, the other notes by topic, then — in what room is left — the most-used apps and your habits); notes about an app also arrive with the action that opens it. DAI gets the digest with a conversation's first message, other agents when they connect. (Claude Code cuts what an MCP server says when it connects at 4,096 characters: sent there, the digest never reached DAI, so the server's own instructions are kept under that length.) With 40 notes, the digest is about 165 tokens. Notes are labelled as hints written by agents, never your instructions.

It learns the way a person does, mostly in plain code, without spending a token:

- **What works gets stronger.** A note gets stronger when the task it was given for goes well (the agent's actions in that app worked) and weaker when it fails. Being shown to an agent doesn't count. Notes are ranked by how recently and how often they helped, the way human memory is (ACT-R's activation): several uses in one session count once, and uses spread over days count more. A note that keeps failing comes flagged, so the agent checks it, fixes it or forgets it.
- **What isn't used fades.** A note unused for 3 months (6 if it helped, a year if it helped often) moves to an **archive**. The digest stays short, and when an agent asks for that topic again, `recall` finds the note there and brings it back.
- **Recipes become habits.** `run_steps` with `remember_as` saves a recipe, with `{name}` placeholders (`vars`) for what changes. `run_recipe` runs it again in one call, so the steps never go through the model again. A recipe that worked on 3 days is a **macro**, offered in one line. A failing step demotes it, and the agent fixes that step.
- **Where a note came from.** Each note says whether an agent saw it work, you said it, or it was read in a page or message. A note read in content stays tentative until it works, and is never given unasked. No note can tell agents to ignore their rules or to send something somewhere, unless you said it.
- **Reminders.** "Remind me when I open Gmail to label the invoices", "…at 18:00": the `remind` tool keeps it with its cue (an app, words in a window title, a time). The shell shows a notification when the cue comes, once or every day.
- **A memory pass, only when it pays.** When an agent finished a task the memory knew nothing about and it took work (8 actions, or failures on the way), a small model (`memoryModel`, Haiku) reads it in the background afterwards. It sees what was asked and the actions in short, and what was typed only as its length. It may save a note or a recipe, tentative until it helps, plus **keywords** (the other words a task is asked with, so a search for "music" finds the Spotify note). Every other task costs no model call.
- **A weekly tidy-up**, like sleep: a small model merges notes on the same app or task that changed during the week (the merged note keeps what they proved), and gives keywords to the notes without them. There is no call when there is nothing to tidy.

`memoryLearn = false` turns the model passes off; the rest needs none.

- **Settings → Memory** shows the notes (what each helped and failed, where it came from, recipes and macros; delete any), reminders, aliases, usage and learned controls, and clears them.
- `nixbook-desktop-mcp memory show|prompt|forget ID|fire ID|learn|tidy|clear`.
- Stored in `~/.local/state/nixbook-shell/desktop-memory.json` (private).

### Trust ladder

Each kind of action DAI takes in the side panel or the bubble (a tool, its action and the app it acts on: `close_window@firefox`, `media_control:pause`, `seerr__cancel_request` for another server's tool) is at one of three levels:

- **Ask**: DAI asks first, **Allow** / **Always** / **No** in the bubble or in a bar above the side panel's message box. The default for what deletes, sends, pays or cancels. Unanswered in 2 minutes: not done.
- **Tell after**: done, then a **Did: …** line. The default for the other steps that change something.
- **Silent**: just done. Reading never asks.

**Always** allows the step and sets its kind to _Tell after_ in one click: never asked again, each still told after. It works for any kind, sending a message included. After you allow the same kind 3 times in a row within 30 days, DAI offers **Stop asking before …?** (**Yes** moves it to _Tell after_). A **No** brings that kind a step down and starts the count over. What sends, messages, replies, pays, buys, deletes, merges, purges or touches credentials is never offered to stop asking and goes no further than _Tell after_ (never silent). Only you change a kind: Always, that offer, or **Settings → Privacy & trust → Trust** (the _On its own_ tab: Ask, Tell after or Silent for each kind it has done, with its yeses in a row); no agent can (`trust set` refuses from Claude Code's commands).

The desktop tools still ask by notification before what speaks, pays or deletes in your name (with _Always allow_ for that one channel or button, which sets that one thing to _Tell after_ on this ladder), whichever MCP client calls them; the ladder doesn't ask about those a second time, and a kind you set to _Tell after_ skips that notification too. How it works: the shell gives its Claude sessions a `PreToolUse` hook for the MCP tools, served by `nixbook-desktop-mcp helper` (`/trust`), which waits for the shell's Allow / No. `nixbook-desktop-mcp trust list` shows the kinds (`~/.local/state/nixbook-shell/trust.json`); `ai.trust.enable` turns it off.

## Personal memory

Tell DAI in the side panel (or any agent) about your life — a trip you're planning, someone close to you, an event coming up — and later conversations know it. Agents keep **the meaningful part**, without asking: a few condensed facts, never a transcript, small talk, one-off requests or secrets. Ask them to remember or forget something, or what they know about you.

It is organised so it costs few tokens:

- **one entry per subject** ("japan", "work", "Lan (sister)"), at most 400 characters, merged as things change (agents must update the existing entry rather than add another);
- each entry is your **profile** (who you are: sent in every conversation, so kept short), a **person**, an **event** (with a date) or a **topic**;
- a conversation starts with your profile, the events coming up or just past, and the other subjects **by name only** (about 900 characters at most);
- when you talk about a subject, its entry comes with your message: say "I booked the flight to Kyoto" and the "japan" entry is there, so DAI can update it.

**People go in your contacts too.** An entry about someone ("Lan (sister)") is also written in the notes of their [contact](./accounts), under a _— Remembered by desktop agents —_ line, and kept in step as the entry changes: the contact with that name is found (or added, in the first account, when there is none), and your own notes above the line stay as they are. When several contacts have the name, the agent asks which. Forgetting the entry takes it off the contact. `personalContacts = false` turns this off; `personalContactsAccount` picks the account new contacts go in (e.g. `"local"`, kept on this computer).

**Naming someone finds them.** When you name a person ("ask Trang if Saturday works", "Élodie Martin's number"), the side panel's DAI gets their contacts with your message — how to reach them and what agents remember about them — so it knows who you mean. Other agents get them with the task, or search the contacts themselves. A full name matches in either order, a first name or nickname alone too (accents and case ignored; words that are also common words, like "May" or "Mai", only with a capital). When several contacts match or none does, the agent asks which one; once it knows who someone is to you, it remembers it, so next time it knows. `personalContacts = false` turns this off too.

DAI doesn't always stop to save mid-task, so the side panel also runs a **memory pass**: a couple of minutes after the last answer (or when you clear the chat or load another), a small model (`ai.claudeCode.memoryModel`, Haiku by default) reads the new turns and saves or updates what is worth keeping, by the same rules. Turn it off with **Remember on their own** in **About you** (`ai.claudeCode.autoMemory`).

It remembers the way a person does:

- each memory has an **importance** (1-5): who you are and the people closest to you never fade; big plans and events matter more than passing interests;
- a **passing mention** ("I might try pottery") is kept only tentatively: never brought into a conversation, and forgotten after two months unless it comes up again;
- what **comes up again** is held more firmly: it stops being tentative, and the third and sixth time it becomes more important;
- what is **never used fades**: after 3, 6 or 12 months for importance 1, 2 or 3;
- once a week it **tidies up**: merges memories about the same subject, shortens past events, drops what no longer holds.

All of it runs in the background after the chat, with a small model (about 4 s and a fraction of a cent a pass): your conversation is no slower and carries no more tokens — tentative memories even keep it smaller. **About you** shows each entry's importance and whether it is tentative.

- **Settings → Memory → About you** shows the entries (delete any, or all).
- `nixbook-desktop-mcp personal show|prompt|learn|forget ID|clear`.
- Stored in `~/.local/state/nixbook-shell/personal-memory.json` (private), apart from the desktop memory. Its tools work while desktop control is paused (they don't touch the desktop), and the audit log never has their text.

## Usage habits

Off unless you turn it on: **Settings → Memory → Usage habits → Learn from my usage** (or `nixbook-desktop-mcp habits on`; `programs.nixbook-shell.desktopMcp.habits.enable = true;` turns it on for good and locks the switch). The `nixbook-habits` user service then learns from **your own** use of the computer, counted on this machine in plain code: no model, no network.

- It counts which app has the focus and for how long, the windows you open, the [layouts](./window-layouts) you restore and the themes you choose.
- **App names and times only**: never window titles, files, sites, or anything you type (titles are read only to skip private windows, never stored). Two exceptions: the cues of [routines](#routines) learned from habits record device and network names (your headphones, your Wi-Fi), and your music taste (`habitsMusic`, on with habits) records each track's artist, title and album, kept a year (`habitsMusicKeepDays`).
- **Nothing is recorded** while the screen is locked, while you pause it, while an agent acts on the desktop, for password managers and password prompts (`habitsIgnoreApps`) or in private browser windows (`habitsIgnoreTitles`).
- It is kept **28 days** (`habitsKeepDays`), in `~/.local/state/nixbook-shell/habits.json` (private, 0600).
- It is light on the battery: the recorder sleeps until a window changes (a minute at most), appends a few bytes per app switch instead of rewriting its file (compacted once a day), and updates the launcher's ranking only when it changes, every 10 minutes at most. While off, nothing runs.

What it does with it:

- **Launcher**: apps you use at this hour, and the ones you usually open after the app in front of you, rank higher.
- **Your usual session**: agents get one line with the apps and layout you use around now, how your sessions start and your top apps this week. "Set up my work session" works without you listing what that means.
- **Your words for apps**: a word you type in the launcher before opening an app whose name doesn't contain it ("photo" → darktable) becomes, the second time, an alias agents' `launch_app` knows.
- **Weekly report**: a notification on Monday with the time per app, compared with the week before, the busiest day and the layouts used (`habitsWeeklyReport`). Also in Settings, and `nixbook-desktop-mcp habits report`.
- **Theme by time of day**: a theme you switched to at the same hour on 3 of the last 14 days is suggested then, with a Switch button (`habitsTheme`: `suggest`, `auto` to switch on its own, or `off`).
- **Open at the usual time**: apps you list in `habitsOpenAtUsualTime` (desktop ids) open on their own when you usually open them (on 3 of the last 4 same weekdays, within half an hour), once a day. None by default: a window appearing unasked is intrusive.
- **Your music taste**: what you play on **any player** — Spotify, YouTube Music, mpv, your phone through KDE Connect — is counted too: the artist, title and album of each track, and whether you listened (30 s or more) or skipped it. Agents then know your favourite artists, what you've been into lately (and which artists are new to you), your most played tracks, what you play around this hour and what you skip, so "play something I'd like" or "a playlist for the evening" works without you naming anything. Ads and podcast episodes aren't counted, nor web browsers (videos, not music: `habitsMusicIgnorePlayers`), but apps that publish under a browser's name, such as YouTube Music (an Electron app, `chromium.instanceN`), are, told apart by their player name (MPRIS Identity); music keeps being counted while the screen is locked. Kept a year (`habitsMusicKeepDays`); `habitsMusic = false` turns it off. `nixbook-desktop-mcp habits music` shows it, **Forget my music** (or `habits music-clear`) forgets it alone.
- **What did I do?**: `nixbook-desktop-mcp habits day [YYYY-MM-DD]` shows a day hour by hour. Agents get it only with `habitsAgents = "timeline"`.

What agents receive is set by `habitsAgents`: `digest` (the default: the line above and your favourite artists, and the `habits` tool's `now`, `week` and `music`), `timeline` (also a day hour by hour, when asked) or `off`. What agents receive goes to their model provider; the rest never leaves the machine.

- **Settings → Memory → Usage habits** turns it on or off, pauses recording, shows what it learned and this week's report, and forgets everything.
- `nixbook-desktop-mcp habits on|off [--forget]|status|now|report [DAYS]|day [DATE]|music|music-clear|pause|resume|clear|show`.

```nix
programs.nixbook-shell.desktopMcp = {
  habits.enable = true; # optional: on for good, the Settings switch locked
  settings = {
    habitsAgents = "digest"; # or "timeline", "off"
    habitsTheme = "suggest"; # or "auto", "off"
    habitsOpenAtUsualTime = [ "vesktop" ];
  };
};
```

## HTTP transport

Over stdio nothing listens anywhere. For an agent that can only reach a URL, `programs.nixbook-shell.desktopMcp.http.enable` runs the server at `http://127.0.0.1:7823/mcp`:

- bound to **loopback only** (no port is opened to the network);
- a **bearer token** (`Authorization: Bearer $(nixbook-desktop-mcp token)`), kept in a 0600 file in the runtime directory;
- the connecting process must belong to **the same user**;
- Host and Origin headers must be loopback (no DNS rebinding from a web page).

## Configuration

What agents may use and how much is set in the shell, like any other setting: **Settings → Privacy & trust → What agents can use** (each tool group, and asking before anything is sent, paid or deleted in your name), **Assistant → Desktop control → What agents see** (screenshot size, format and quality, the languages read on screen, actions a minute), **On its own** (how often it speaks, routines' Claude runs and model) and **Memory** (what is sent when an agent connects, notes and entries kept, learning, usage habits). In Nix they are `ai.agents` in the shell's settings, which locks them in the menu:

```nix
customHomeManagerModules.nixbookShellConfig.settings.ai.agents = {
  tools = [ "observe" "screen" "windows" "ui" ];  # tool groups (default: all)
  actionsPerMinute = 60;
  ocrLanguages = "eng+fra";
};
```

The safety rules are Nix-only, so nothing that can change the shell's settings can loosen them, in `desktop-mcp.json`:

```nix
programs.nixbook-shell.desktopMcp.settings = {
  inputDenyApps = [ "^org\\.keepassxc\\.KeePassXC$" ];
  browser.blockedSites = [ "://([^/]*\\.)?mybank\\." ];
};
```

`inputDenyApps`, `inputDenyTitles`, `shellIpcDenyTargets`, `allowSuperKey`, `maxTextLength`, `maxNoteLength`, `browser.*`, `pages.blockedApps`, `habitsIgnoreApps`, `habitsIgnoreTitles`, `habitsMusicIgnorePlayers`, `privateIgnoreApps`, `privateIgnoreTitles`, `memoryClaude`. Setting a moved preference there (`tools`, `askBeforeSending`…) fails evaluation with where it went. `nixbook-desktop-mcp config` prints what applies: the shell's `ai.agents` over `desktop-mcp.json` over the defaults.

The `ui` group needs the accessibility bus (`customNixOSModules.niri.accessibility`, on by default); the module sets the variables that make Firefox-based and Chromium/Electron apps publish their tree (apps started before need a restart).
