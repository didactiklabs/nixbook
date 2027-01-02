# Custom packages

`customPkgs/` packages software that nixpkgs lacks, or needs at a different version. Every `customPkgs/<name>.nix` is exposed as **`pkgs.customPkgs.<name>`** by the overlay in `customPkgs/default.nix`, which `lib/pkgs.nix` adds for the machines, the tests and the docs. Their sources are pinned with [npins](/development/dependencies), and CI instantiates every one of them on each push.

| Package                                     | What it is                                                                      | Used by                        |
| ------------------------------------------- | ------------------------------------------------------------------------------- | ------------------------------ |
| [ginx](#ginx)                               | Run a command whenever a Git repository changes                                 | `tools` (`osupdate`)           |
| [goji](#goji)                               | Conventional Commits with emoji                                                 | `gojiConfig`                   |
| [rtk](#rtk)                                 | Shrinks command output for LLMs (60–90 % fewer tokens)                          | `rtk`                          |
| [opencode-manager](#opencode-manager)       | TUI for isolated coding-agent workspaces (`ocm`)                                | `devTools`, `ocmConfig`        |
| [openchoreo-cli](#openchoreo-cli)           | OpenChoreo developer platform CLI (`occ`)                                       | `devTools`                     |
| [crd-wizard](#crd-wizard)                   | Web/TUI dashboard for Kubernetes CRDs and custom resources                      | `kubeTools`                    |
| [kl](#kl)                                   | Interactive Kubernetes log viewer                                               | `kubeTools`                    |
| [sofka](#sofka)                             | A Kubernetes TUI in Rust                                                        | `kubeTools`                    |
| [kratix-cli](#kratix-cli)                   | Build Kratix Promises                                                           | `kubeTools`                    |
| [pvmigrate](#pvmigrate)                     | Migrate PVCs between StorageClasses                                             | `kubeTools`                    |
| [songbird](#songbird)                       | Evaluate Kubernetes network policies for connectivity                           | `kubeTools`                    |
| [witr](#witr)                               | "Why is this running?" — trace a process, port, container or file to its origin | shell                          |
| [ytui](#ytui)                               | Search YouTube and play in your local player                                    | `desktopApps`                  |
| [jtui](#jtui)                               | Browse Jellyfin and play in your local player                                   | `desktopApps`                  |
| [cast-to-tv](#cast-to-tv)                   | Cast a file or link to a TV (go2tv, its YouTube app) or a phone (KDE Connect)   | `desktopApps`                  |
| [fcitx5-lotus](#fcitx5-lotus)               | Vietnamese input method for fcitx5                                              | `fcitx5-lotus`, `fcitx5Config` |
| [schnelle-umlaute](#schnelle-umlaute)       | German umlauts with a hold-letter + Space gesture                               | `fcitx5Config`                 |
| [actual-budget](#actual-budget)             | Local-first personal finance app (AppImage)                                     | profiles                       |
| [pear-desktop](#pear-desktop)               | YouTube Music desktop player (nixpkgs build, native Wayland)                    | profiles                       |
| [youtube-music-mcp](#youtube-music-mcp)     | MCP server that plays and controls YouTube Music (pear-desktop)                 | `nixbookShellConfig`           |
| [spotify-mcp](#spotify-mcp)                 | MCP server that plays and controls the Spotify app                              | `nixbookShellConfig`           |
| [linkedin-mcp-server](#linkedin-mcp-server) | MCP server for LinkedIn through your own browser session                        | `nixbookShellConfig`           |
| [kdeconnect-mcp](#kdeconnect-mcp)           | MCP server for your phone through KDE Connect: texts, sharing, notifications    | `nixbookShellConfig`           |
| [jellyfin-mcp](#jellyfin-mcp)               | MCP server for your Jellyfin library, played in mpv through jellyfin-mpv-shim   | `nixbookShellConfig`           |
| [paperless-mcp](#paperless-mcp)             | MCP server for your Paperless-ngx documents                                     | `nixbookShellConfig`           |
| [washi](#washi)                             | Reader for a Komga server: manga, comics, EPUB books                            | profiles                       |
| [dux-music](#dux-music)                     | Music player for local files and YouTube Music, behind the right panel too      | `nixbookShellConfig`           |
| [ente-desktop](#ente-desktop)               | Ente Photos with a timeline and a button for a self-hosted server               | `desktopApps`                  |
| [meru](#meru)                               | Gmail as a desktop app (AppImage), its Pro features on                          | profiles                       |
| [cerbos](#cerbos)                           | Stateless authorization policy decision point (PDP)                             | profiles                       |
| [rusty-teams](#rusty-teams)                 | Native Microsoft Teams client (release binary)                                  | `desktopApps`                  |
| [discord-phoenix](#discord-phoenix)         | Native Discord client, in the theme's colours, with nixbook's additions         | profiles                       |

## ginx

[didactiklabs/ginx](https://github.com/didactiklabs/ginx) watches a remote Git repository and runs a command against it on changes. Nixbook uses it to deploy the latest `main`:

```bash
ginx --source https://github.com/didactiklabs/nixbook -b main --now -- colmena apply-local --sudo
```

## goji

[muandane/goji](https://github.com/muandane/goji) — a commitizen-like tool for emoji Conventional Commits. Wrapped by `goji-ai`, see [Development tools](/user/development#goji).

## rtk

[rtk-ai/rtk](https://github.com/rtk-ai/rtk) — a CLI proxy that compresses the output of common dev commands before it reaches an LLM. See [Development tools](/user/development#rtk).

## opencode-manager

A k9s-style TUI to create, attach, edit and tear down isolated OpenCode / Claude Code workspaces in containers. Nixbook pins a fork with fixes not yet upstream, reported as `v<base>-fork.<rev>`. See [AI coding workspaces](/user/ai-workspaces).

## openchoreo-cli

`occ`, the CLI of [OpenChoreo](https://github.com/openchoreo/openchoreo), an internal developer platform for Kubernetes.

## crd-wizard

[pehlicd/crd-wizard](https://github.com/pehlicd/crd-wizard) — a web and TUI dashboard to explore CRDs and their custom resources. Opened from k9s with **Shift+E**.

## kl

[robinovitch61/kl](https://github.com/robinovitch61/kl) — an interactive multi-pod Kubernetes log viewer for the terminal.

## sofka

[nklmilojevic/sofka](https://github.com/nklmilojevic/sofka) — a Kubernetes TUI reimagined in Rust, aliased `ki`.

## kratix-cli

[syntasso/kratix-cli](https://github.com/syntasso/kratix-cli) — build [Kratix](https://kratix.io) Promises.

## pvmigrate

[replicatedhq/pvmigrate](https://github.com/replicatedhq/pvmigrate) — migrate PersistentVolumeClaims between StorageClasses.

## songbird

[banh-canh/songbird](https://github.com/banh-canh/songbird) — evaluates Kubernetes network policies to check connectivity between workloads.

## witr

[pranshuparmar/witr](https://github.com/pranshuparmar/witr) — "Why is this running?": trace any process, port, container or file back to what started it (CLI and TUI).

## ytui

[banh-canh/ytui](https://github.com/banh-canh/ytui) — query YouTube videos from a TUI and play them in your local player (mpv).

## jtui

[banh-canh/jtui](https://github.com/banh-canh/jtui) — browse a Jellyfin server from a TUI and play in your local player.

## cast-to-tv

nixbook's own glue, `customPkgs/cast-to-tv/cast.py`, with no casting code of its own: it finds the TVs (SSDP), sends YouTube links to the TV's YouTube app through YouTube's Lounge API ([pyytlounge](https://github.com/FabioGNR/pyytlounge)) and everything else to [go2tv](https://github.com/alexballas/go2tv) (DLNA and Chromecast, wrapped with ffmpeg and given a launcher entry, `passthru.go2tv`); to a phone, KDE Connect's share (`kdeconnect-cli --share`), a local file through a small private HTTP server of its own. mpv's `C` key calls it. See [Cast to a TV or phone](/user/applications#cast-to-a-tv-or-phone).

## fcitx5-lotus

[LotusInputMethod/fcitx5-lotus](https://github.com/LotusInputMethod/fcitx5-lotus) — Vietnamese input for fcitx5. See [Input methods](/system/input-methods#vietnamese-lotus).

## schnelle-umlaute

[Maik-0000FF/schnelle-umlaute](https://github.com/Maik-0000FF/schnelle-umlaute) — German umlauts with a hold-letter + Space gesture. See [Input methods](/system/input-methods#german-schnelle-umlaute).

## actual-budget

[Actual Budget](https://actualbudget.org), the local-first personal finance app, packaged from its release AppImage. Where nixbook-shell runs, totoro's profile starts it through the desktop agents' [Electron bridge](/nixbook-shell/desktop-agents#apps-and-browser-through-the-page) (`passthru.electronMarkers` names the extracted AppImage its processes run from).

## meru

[Meru](https://meru.so) ([zoidsh/meru](https://github.com/zoidsh/meru), AGPL-3.0), Gmail as a desktop app (Electron), packaged from its release AppImage with **its Pro features on**: several accounts, Google apps, phishing protection, the ad and tracking blocker, reverse conversation, Gmail user styles, the default mail app setting. Every Pro feature checks one licence flag; `customPkgs/meru/unlock.py` patches the unpacked app at build time: the licence is valid without asking Meru's server (a placeholder key, which the settings window reads), the trial is never checked (no banner, no upgrade dialogs), Meru's own updater is off (npins bumps the release), the settings' License and Updates pages are gone, and two Electron fuses that only load an untouched `app.asar` are switched off (the app runs unpacked). Each change must match Meru's code exactly once: a release that moves it fails the build, naming what to update. Where nixbook-shell runs, totoro starts it through the [Electron bridge](/nixbook-shell/desktop-agents#mail) as `gmail`: it opens `mail.google.com` and `mailto:` links, and its Gmail pages can take the shell's colours. The desktop agents' mail goes through Gmail's API, not through Meru.

## pear-desktop

[Pear Desktop](https://github.com/pear-devs/pear-desktop), a YouTube Music desktop player with extensions: nixpkgs' build (from source, on nixpkgs' Electron), wrapped by nixbook. It runs as a native Wayland client with GPU compositing — the release AppImage it replaced ran under XWayland in software and used three to five times the CPU, playing or paused. The launcher entry is named "YouTube Music", and the first launch turns off the app's beta **performance-improvement** plugin, whose "CPU Tamer" script restyles the page on every frame (~45% CPU); turning it back on from the app's Plugins menu is kept. Where nixbook-shell bridges it, it opens YouTube Music links itself (`pear-desktop https://music.youtube.com/…`), which a profile can route to it from Zen and other apps ([links that open in an app](/user/applications#links-that-open-in-an-app)).

## youtube-music-mcp

An MCP server (source in `customPkgs/youtube-music-mcp/`) that lets an AI assistant search, play and queue songs and control playback in pear-desktop, through the app's own **API Server** plugin (no Google API key, no browser). `nixbookShellConfig` gives it to the nixbook-shell AI chat on every profile that installs pear-desktop.

To use it, turn on **Plugins → API Server** in the app (port 26538). On the first request the app asks to **Allow** the client `claude-mcp`; the token is then kept in `~/.config/youtube-music-mcp/token.json`. Playing a song needs something already loaded in the player. `YTM_API_URL`, `YTM_CLIENT_ID`, `YTM_TOKEN` and `YTM_TOKEN_FILE` override the defaults.

## spotify-mcp

An MCP server (source in `customPkgs/spotify-mcp/`) for the Spotify desktop app. `nixbookShellConfig` gives it to the nixbook-shell AI chat on every profile that installs Spotify.

- **Without setup**, through the app's MPRIS interface (playerctl): play, pause, next, previous, seek, volume, what's playing, and playing any `spotify:` uri or `open.spotify.com` link.
- **After a one-time `login`**, through the Spotify Web API: search (at most 10 results per call), play the first match for a query, the queue, your playlists, shuffle and repeat. Spotify's Development Mode needs your own app: create one at [developer.spotify.com/dashboard](https://developer.spotify.com/dashboard) with the Web API, redirect URI `http://127.0.0.1:8898/callback`, owned by a Premium account. Then ask the chat to log in to Spotify with its client ID: it opens the approval page in the browser and keeps the tokens in `~/.config/spotify-mcp/auth.json`.

`SPOTIFY_CLIENT_ID`, `SPOTIFY_REDIRECT_PORT` and `SPOTIFY_MCP_CONFIG` override the defaults.

## linkedin-mcp-server

[stickerdaniel/linkedin-mcp-server](https://github.com/stickerdaniel/linkedin-mcp-server) (4.25.1, the last release on the fastmcp 3 / mcp 1 that nixpkgs has), for the nixbook-shell AI chat only: profiles and people search, companies, messages, jobs and the feed, on your own LinkedIn account. `nixbookShellConfig` installs it (`linkedinMcp.enable`, on by default; `false` leaves it and its Chromium out), but the chat doesn't get it until you turn it on in **Settings → Assistant → Apps it can use**, where **Sign in to LinkedIn** opens its login window.

- It drives nixpkgs' Chromium (`CHROME_PATH`, so it never downloads a browser of its own) through [patchright](https://github.com/Kaliiiiiiiiii-Vinyzu/patchright-python), packaged from its PyPI wheel with nixpkgs' Node as its driver (nixpkgs' own patchright is marked broken). It doesn't check PyPI for updates.
- The session is kept in `~/.linkedin-mcp/profile`; `mcp-server-linkedin --login` and `--logout` sign in and out.
- LinkedIn's User Agreement forbids automated access and it may restrict accounts using such tools: the chat is told to use it sparingly, and to show a message or invitation and wait for your yes before sending it.

## kdeconnect-mcp

An MCP server (Go, source in `customPkgs/kdeconnect-mcp/`) for the phones paired with KDE Connect, talking to `kdeconnectd` on the session bus. `nixbookShellConfig` gives it to the nixbook-shell chat window's DAI, and only to it (and its routines), on every machine with `services.kdeconnect` (on by default): it isn't installed on the PATH, so your terminal Claude Code and other agents don't get it. Turn it off in **Settings → Assistant → Apps it can use** (**Phone**).

- **Always**: `devices` (reachable, battery, what each can do), `send_sms` (numbers, up to 5, 1600 characters), `share` (an http(s) link opened on the phone, or text to its share sheet; never a local file), `clipboard` (text on the phone's clipboard), `ring`, `ping`.
- **With Read my phone's texts and notifications** (`ai.phone.readMessages`, off by default; `KDECONNECT_MCP_READ=1`): `conversations` (threads, newest first, named from the contacts KDE Connect synced), `messages` (a thread), `notifications`, `reply_notification` (a messaging app's inline reply) and `contacts`.
- DAI is told to show the exact text and recipients and send only after your yes. Every send, share, clipboard and reply is logged, without its text, to `~/.local/state/kdeconnect-mcp/actions.log`.

## jellyfin-mcp

An MCP server (0.1.0, stdlib Python, source in `customPkgs/jellyfin-mcp/`) for your [Jellyfin](https://jellyfin.org) library and this computer's player, for the nixbook-shell chat window's DAI (and so its speech bubble) only: it isn't installed on the PATH. `nixbookShellConfig` offers it by default (`jellyfinMcp.enable`), off until you set it up.

- **Tools**: `search` (films, series, episodes, songs, albums, artists), `item` (details; a series' seasons and next episode, what a season, album or playlist holds), `continue_watching`, `next_up`, `recently_added`, `sessions` (read only: the connected clients, what each plays and how — direct play or transcoded, and why), `play` (an item, or a whole series, season, album, artist or playlist: now, next or last in the queue, from where you stopped; with audio and subtitles in a language asked for, or subtitles off), `control` (pause, unpause, toggle, stop, next, previous, seek, forward, back, volume, mute, fullscreen, and switching the audio or subtitle track), `track_preferences` (the user's default audio and subtitle languages and subtitle mode, for every player), `mark_played`, `favorite`, `playlists`, `playlist_add`.
- **Where it plays**: through the server, only on this computer's player, [jellyfin-mpv-shim](https://github.com/jellyfin/jellyfin-mpv-shim) (`jellyfinMcp.player.enable`, the `jellyfin-mpv-shim` user service: your own mpv, fullscreen, no window or tray of its own; it saves progress, marks watched and goes on to the next episode). Never another app, a TV or a browser.
- **Offline**: `offline keep ID…` (a film, an episode, a season's or series' episodes) downloads the files as the server has them into `~/.local/share/jellyfin-offline` (in the background, one at a time, resumed where they stopped), `offline status [--sync]`, `offline remove ID…`, `offline play ID` (the file in mpv, with or without the server; progress goes to the server when it answers). What the [Jellyfin tab](/nixbook-shell/bar-and-panels)'s downloads use.
- **The CLI** nixbook-shell uses: `configured`, `play-query TEXT` (the bubble's instant "play … season N episode M", no model: see [At once, without DAI](/nixbook-shell/desktop-agents#jellyfin)), `credentials status|login|save|test|forget` (`login URL USERNAME [--player]`: the password on stdin, signs in as that user and keeps the token; `save`/`test`: an admin's API key on stdin, checked on the server; `forget` ends a sign-in's session on the server), `shim-login URL USERNAME` (the password on stdin: signs the player in, then restarts it), `shim-status`, `shim-logout`.

Set it up in **Settings → Assistant → Apps it can use**: turn **Jellyfin** on, enter the server, then **Sign in** with your own Jellyfin username and password (an app password with two-factor authentication, e.g. the JellyfinSecurity plugin): no admin or API key needed. DAI gets a login of its own as you, in your keyring (`secret-tool`, `service=jellyfin-mcp`), and the player of this computer one of its own (`~/.config/jellyfin-mpv-shim/users.json`); the password isn't kept. An admin's API key (Jellyfin: **Dashboard → API Keys**, **Use an admin API key instead**) still works, for the user named in `ai.jellyfin.user`. The server can be set in Nix, which locks it in Settings:

```nix
customHomeManagerModules.nixbookShellConfig.settings.ai = {
  jellyfin = {
    url = "https://jellyfin.example.org";
    # Only with an admin's API key instead of a sign-in:
    # user = "khoa"; # empty: the first administrator
    # apiKeyFile = "~/.config/jellyfin/api-key"; # instead of the keyring; not a store path
  };
  claudeCode.mcpServersOff = [ "linkedin" ]; # Jellyfin on
};
```

The credential (a sign-in's token or an API key) comes from `JELLYFIN_API_KEY`, else `apiKeyFile` (`~/` is your home), else the keyring; which one it is is told by `GET /Users/Me`, which only a user's token answers. A token, a key or a password is never printed, logged, put in a tool result or on a command line. The player plays the files as they are: nixbook lifts jellyfin-mpv-shim's 10 Mbit/s limit for servers outside the local network (`jellyfinMcp.player.maxBitrateMbps` sets one). The package's install check runs every tool against a fake Jellyfin.

## seerr-mcp

An MCP server (0.1.0, stdlib Python, source in `customPkgs/seerr-mcp/`) for your [Seerr](https://github.com/seerr-team/seerr) (Overseerr / Jellyseerr), for the nixbook-shell chat window's DAI (and so its speech bubble) only: it isn't installed on the PATH. `nixbookShellConfig` offers it with Jellyfin (`seerrMcp.enable`), off until you set it up.

- **Tools**: `search` (films and series, each with its status: available, on its way, requested, not requested), `details` (a series' seasons each with its status, the requests), `request` (a film, or a series' seasons — every missing one by default —, 4K), `requests` (yours by default, filtered by status, with titles), `cancel_request`, `approve_request`, `decline_request`, `trending`, `upcoming`, `whoami` (who requests go out as, the quota left).
- **The CLI** nixbook-shell uses: `configured`, `login-from-browser URL` (your own login), `credentials status|save|test|forget` (the API key on stdin, checked on the server), `users URL` (to pick who requests go out as).

**Authentication**, two ways. **Your own login** (no admin key): sign in to Seerr in your browser as usual (OpenID Connect included) and `login-from-browser` takes only Seerr's session cookie (`connect.sid`, for that host) from its cookie file — Zen, Firefox, LibreWolf, Floorp (in clear), Chrome, Chromium, Brave, Vivaldi, Edge (decrypted with the browser's key from the keyring: `v10`/`v11`, AES-128-CBC in stdlib Python) —, checks it with `/auth/me` and keeps it in the keyring (`kind session`); seerr-mcp then acts as you until the session ends. **Or an admin's API key** (**Settings → General → API Key**, any login method): requests go out as `SEERR_USER` (a user id, name or email, sent as Seerr's `X-API-User`), shown as theirs and counted in their quota; without it, as the key's admin. Set it up in **Settings → Assistant → Apps it can use → Seerr**, or in Nix (the server and user; the key from the keyring or a file outside the store):

```nix
customHomeManagerModules.nixbookShellConfig.settings.ai.seerr = {
  url = "https://seerr.example.org";
  user = "khoa";
};
```

The credential comes from `SEERR_SESSION` or `SEERR_API_KEY`, else `SEERR_API_KEY_FILE` (`~/` is your home), else the keyring (`service=seerr-mcp`); it is never printed, logged, put in a tool result or on a command line. The package's install check runs every tool against a fake Seerr, and the browser login against fake Firefox and Chrome cookie files.

## sparkyfitness-mcp

An MCP server and widget helper (0.1.0, stdlib Python, source in `customPkgs/sparkyfitness-mcp/`) for your self-hosted [SparkyFitness](https://github.com/CodeWithCJ/SparkyFitness), installed by `nixbookShellConfig` (`sparkyFitnessMcp.enable`, on by default) for the shell's [Activity and Nutrition widgets and DAI](../nixbook-shell/sparkyfitness), not on the PATH; nothing is used until **Settings → Apps & accounts → SparkyFitness** is turned on.

- **The MCP server** relays SparkyFitness's own MCP endpoint (`/mcp`, SparkyFitness 1.13+; about 60 tools: food and meals, exercises and workouts, goals, water, weight and check-ins, sleep, fasting, reports, coaching): the tool list and the calls go through as they are, so they follow the server's version and the key's scope (a read-only key gets the read tools). What it adds is the key kept in the keyring instead of a client's configuration. Unreachable, it offers the tools it had last time plus `sparkyfitness_status`, which says what is wrong.
- **The CLI** nixbook-shell uses: `configured`, `credentials status|save URL|test URL|forget` (the key on stdin, checked against `/api/daily-summary` and `/mcp` first), `summary [DATE] [--days N]` (the day's calories, protein, carbs, fat and water against the goals, today's sessions, and the last 84 days of minutes trained, from `/api/daily-summary` and `/api/v2/exercise-entries/history`), `water ML [--date D]` (water drunk, added to the day's total through the server's `log_water`; 1 to 5000 ml), `call TOOL [JSON]`.

The server is `SPARKYFITNESS_URL`, else the address `credentials save` kept (`$XDG_STATE_HOME/sparkyfitness-mcp/login.json`); the key `SPARKYFITNESS_API_KEY`, else the file `SPARKYFITNESS_API_KEY_FILE` names, else the keyring (`service=sparkyfitness-mcp`), sent as a bearer token and never printed, logged or put in a tool result. The package's install check runs the relay, the credentials and the summary against a fake SparkyFitness.

## travel-mcp

Two MCP servers from one source (0.1.0, stdlib Python, `customPkgs/travel-mcp/`): **`dawarich-mcp`** for a self-hosted [Dawarich](https://github.com/Freika/dawarich) (location history) and **`airtrail-mcp`** for a self-hosted [AirTrail](https://github.com/johanohly/AirTrail) (flight log). Installed by `nixbookShellConfig` (`travelMcp.enable`, on by default) for [DAI](../nixbook-shell/dawarich-airtrail), not on the PATH; neither is used until its switch in **Settings → Apps & accounts** is on.

- **airtrail-mcp** relays AirTrail's own MCP endpoint (`/api/mcp`), which reads and writes everything, without its `airtrail_` prefix. It adds `edit_flight` and `edit_share`, which read the record, change what is given and send it back whole: AirTrail's `update_*` empty what isn't sent.
- **dawarich-mcp** relays Dawarich's own endpoint (`/api/v1/mcp`, five tools that only read) and adds about 70 tools over its REST API: points, tracks and their modes of transport, visits, places, trips, notes, statistics and digests, imports (a GPX, KML, GeoJSON, FIT… file of your home), photos, webhooks, settings.
- Both have `api_get`, `api_write` and `api_delete` for the endpoints without a tool of their own. Accounts, sign-ins, roles and billing are refused, and so are the addresses and keys of the other servers in Dawarich's settings.
- **The CLI**: `configured`, `credentials status|save URL|test URL|forget` (the key on stdin, checked on the server first), `tools`, `call TOOL [JSON]`.

The server is `DAWARICH_URL` / `AIRTRAIL_URL`, else the address `credentials save` kept (`$XDG_STATE_HOME/<name>-mcp/login.json`); the key `DAWARICH_API_KEY` / `AIRTRAIL_API_KEY`, else the file `…_API_KEY_FILE` names, else the keyring (`service=dawarich-mcp`, `service=airtrail-mcp`). It is sent as a bearer token, never follows a redirect, and is never printed, logged or put in a tool result. The package's install check runs both against fake servers.

## paperless-mcp

An MCP server for your self-hosted [Paperless-ngx](https://docs.paperless-ngx.com) (3.5 or newer), installed by `nixbookShellConfig` (`paperlessMcp.enable`, on by default) for [DAI](../nixbook-shell/paperless), not on the PATH; it isn't used until **Settings → Apps & accounts → Paperless** is turned on.

- **The tools** are those of [freeformz/paperless-ngx-mcp](https://github.com/freeformz/paperless-ngx-mcp) (Go, MIT, pinned with npins, `passthru.upstream`), which covers the whole REST API: documents, notes, versions, tags, correspondents, types, storage paths, custom fields, saved views, share links, mail rules, workflows, tasks, trash.
- **In front of it**, a small Go program of ours (0.1.0, `customPkgs/paperless-mcp/`, standard library only) runs it as a child process. It takes the API key from the keyring, shortens the server's instructions to what Claude Code keeps of them, and leaves out or refuses creating and changing users, groups, your profile, mail accounts and the server's configuration, deleting through `bulk_edit_objects`, and uploads of anything but files of your home outside hidden folders (links followed).
- **The CLI**: `configured`, `credentials status|save URL|test URL|forget` (the key on stdin, checked on the server first), `tools`, `call TOOL [JSON]`.

The server is `PAPERLESS_URL`, else the address `credentials save` kept (`$XDG_STATE_HOME/paperless-mcp/login.json`); the key `PAPERLESS_API_KEY`, else the file `PAPERLESS_API_KEY_FILE` names, else the keyring (`service=paperless-mcp`). It is never printed, logged or put in a tool result. Downloads go to `~/Downloads/Paperless`. The package's check runs both programs against a fake Paperless.

## washi

[Washi](https://github.com/RPCU/washi), our reader for a [Komga](https://komga.org) server: a hard fork of [MangaBox](https://github.com/zpaolo11x/mangabox) (through [nagidev-prod's](https://github.com/nagidev-prod/mangaboxupt), which added the reader for text EPUBs), desktop only. It was nixbook's patched `mangabox` until January 2027; its first start takes over that one's library, settings, sign-in and offline books. Installed on totoro.

- **Pages turn**: in a text book the sheet's curled edge goes across the page; scans fold over, with their shadow. Aa → Page turns (or the arrows button over scans) turns it off.
- **A text book is a book**: two pages on their spine, the leaves read on one side and those to come on the other, the chapter and the title at the head, a cover that opens. Aa → Pages → Plain for none of it.
- **E-ink look** (`E`): soft black on light grey paper, without colour, for text and scans. **Paper light** (`[` and `]`, or in Aa): how much light the page gives, apart from the screen's brightness; in a dim room a dimmer page is easier to read. What the research says is in [Washi's README](https://github.com/RPCU/washi#easy-on-the-eyes).
- **Webtoons are one strip** (`W`), known from their images when Komga wasn't told, in a column made for them. They open at the very place you left; scrolling on at the end opens the next chapter.
- **What is new**: the refresh button, `F5` or `Ctrl+R` asks the server and says how many books came in. Komga itself finds new files when it scans its folders.
- **Sign in**: Servers List → Add, your Komga's address, and your email and password; or leave the username empty and paste an API key (Komga → your account → API keys) as the password. The secret is kept in the keyring.
- **Offline**: the download button on a book keeps it in `~/.config/washi/offline-books`. Text EPUBs are kept too.
- **Reading with a mouse**: the pointer at the top or the bottom edge shows that bar; the ☰ button beside the window's own (or `M`, or a click in the middle of the page) keeps both. A click on a side or the wheel turns the page. Pointer and buttons go away when they rest.
- **Keys**: arrows, Space / Shift+Space and Page Up / Down turn the pages, Home / End go to the ends, `F` or F11 full screen, `+` / `-` size, Ctrl+F searches in a text book, Esc leaves the book and goes back in the library (so do Alt+← and the mouse's back button), Ctrl+F searches the library there.
- **Colours**: the desktop's, live, where nixbook-shell runs (Settings → Appearance → Color generation → Apps → Washi). The theme button goes on to light, dark and the system's.
- **Text EPUBs**: the Aa button (or `A`) has the text size, line spacing, margins, font, alignment and colours, kept for every book. By default: Literata where the book names no font, 19 px, lines of about 70 characters. `+` / `-` change the size too.
- **Search in a text book**: `Ctrl+F` (or the magnifier) lists every passage with your words beside the page, by chapter; click one, or `Enter` / `Shift+Enter` for the next and the one before. Accents and case don't matter (`cafe` finds _café_), and furigana doesn't get in the way of a Japanese word. Text selected first is searched at once. Looking doesn't move your place: **Back to where you were** returns, closing the book comes to the same, and only closing the list (`Esc`) or turning three pages goes on reading from there.
- **Time left**: at the foot of a text book's page, for the chapter and for the book, at the pace you read: an average one at first, then yours from the pages you turn (leafing through and long pauses don't count), Japanese apart. Your pace stays on this computer. Hidden with Aa → Time left.
- **Notes and the next book**: a click on a note's number shows the note in a bubble where you are (with a button to go to it). Past the last page, the next book of the series is offered: turn once more, or press `Enter`, to open it. The last six text books read open without being fetched again, as long as the server's file is the same.
- **Empty borders, misaligned pairs**: `C` (or the crop button) cuts off the white or black borders of manga pages, so the drawing is larger; `S` pairs the pages the other way, for a scan that lacks one, and is remembered for that book.
- **Quick on a slow link**: a library, a series or the dashboard shows what was there last time at once, then what changed; a book opens with its pages asked for first. Covers no longer make scrolling stutter.
- **Quick to start**: the window opens on the last start's library without waiting for the server, which is asked right after. A cover already seen comes from this computer and is checked again once its copy is six hours old, and the whole lists kept for offline use are fetched every six hours instead of at each start.
- **Manga and comics**: pages are shown as they were scanned; the book button (or `P`) brings back the app's paper look (yellowed tint, grain, shaded spine). The − and + buttons in the bottom bar size the page.
- **Changing it**: in its own repository; a release there is what the `washi` pin follows.

## ente-desktop

[Ente Photos](https://ente.com) with nixbook's additions to its interface, built from source as nixpkgs does (`customPkgs/ente-desktop.nix`, installed by `desktopApps`):

- **A timeline beside the gallery**, as Immich has: the years (and a dot per month) of what you look at. Click or drag to go there; the month is said beside the pointer, and while you scroll. It stands in for the scrollbar, in the library and in albums of 100 photos or more; not in search results, which aren't by date.
- **Photos in their own proportions**, in rows that fill the width, in place of squares; days with few photos share a row. A photo whose size Ente doesn't know (or has on its side) starts cropped and takes its shape once its thumbnail has been seen, without moving what you look at; that is remembered on the computer.
- **Their size**: `Ctrl` and the wheel (or `Ctrl` `+`, `-`, and `0` for the usual), remembered; the photo under the pointer stays there.
- **The keyboard**: the arrows go from photo to photo, `Home` and `End` to the first and last, `Enter` opens, `Space` selects, `Escape` leaves. `Ctrl+A` is Ente's own.
- **Undo after deleting**: `Delete` moves the photo, or the selection, to the trash, and a bar offers **Undo** (`Ctrl+Z`) for ten seconds, longer while the pointer is on it. Each photo goes back to every album it was in, Favourites included; several deletions in a row come back together. Up to 50 photos go without Ente's question first, since it can be undone; more, and a photo open in the viewer, still ask. Afterwards they are in Ente's trash, as always.
- **Back where you were**: closing a photo, the gallery shows the last one you looked at, pointed out for a moment.
- **The people in an open photo**: move the pointer over it and a thin square shows on each face Ente knows, with the name of the one under the pointer; click the name to see that person's photos (or to name them). The squares go when the pointer rests. They are the people of Ente's own list, found on your computer, so this needs its machine learning on; passers-by it doesn't list, and people you hid, have none.
- **A person's profile picture**: a named person's menu (⋯) → Profile picture shows their faces, latest first: click one, or let Ente choose again. In an open photo, the button beside their name uses that face. Ente only lets it be chosen on a phone; it is the same choice, so it changes there too.
- **The day stays at the top** while its photos scroll.
- **Videos play under the pointer**, without sound: Ente's streaming version when there is one (a few seconds fetched), the file when it is under 40 MB, else the picture alone.
- **Use a self-hosted server**, a button on the sign-in page, with the server in use under it. Ente only opens that dialog after seven clicks on the page's background. An address without `https://` or with a slash at the end is understood.
- **The storage card** in the theme's accent; the rest of the app follows the [shell's theme](../nixbook-shell/themes#app-colours).

**What these keep private**: they add no address Ente doesn't already talk to. Photos and videos are fetched and decrypted by Ente's own code, previews held in memory only and dropped with the gallery. Kept on the computer, until you log out: the zoom, and a file's number with its proportions. A server on the internet must be `https://` (`http://` only on your own network or VPN). Ente's window is treated as a password manager's by the [desktop agents](../nixbook-shell/desktop-agents): never read, no screenshot while it is in view, and it isn't started with the accessibility they read apps through.

**Signed in between starts**: Ente's key is kept in your keyring, encrypted, so it opens without your password while your session is unlocked. Log out of Ente to take it out.

An update of Ente may move the code these change: the build then stops, saying where, and the patch (`customPkgs/ente-desktop/interface.patch`) is made again.

## dux-music

[Dux Music](https://github.com/duxlabs-dev/dux-music) (`dmusic`), a music player for local files and YouTube Music (Subsonic and Jellyfin too, when you add them), from the makers of [Dux Files](#dux-files). Installed with nixbook-shell (`nixbookShellConfig.duxMusic.enable`, on by default on Linux); it takes the shell's colours, and is [the player of the right panel](../nixbook-shell/media#dux-music-the-player).

- **Upstream as it is**, but for three lines: the playing song's link in its media information, which the shell's lyrics and playlists go by, and the shell's colours and font without Dux Shell. The build stops if one of them has moved.
- **To update it**: the three pins and the hash at the top of `customPkgs/dux-music.nix`, then `bash nixbook-shell/tests/dux-music.sh BIN_DIR PYTHON`, which runs the real app with nixbook's commands (it needs the network, so CI doesn't run it).

## cerbos

[Cerbos](https://cerbos.dev/), a stateless authorization policy decision point (PDP), packaged from its upstream prebuilt Linux x86_64 release tarball (which ships the `cerbos` and `cerbosctl` binaries) instead of building the large Go project from source.

## rusty-teams

[Rusty Teams](https://github.com/danieldaeschle/rusty-teams), an unofficial native Microsoft Teams client in Rust (chats, channels, calendar; calls and meetings are still unstable upstream), packaged from its release `.deb`. Installed by `desktopApps` on Linux; the command is `teams`. It signs in through an installed Chromium- or Firefox-based browser, run headless with a profile of its own (Settings > General > Teams session browser picks which), or the Chromium that comes with it where none it knows is installed (it doesn't know Zen's twilight build), and doesn't update itself: bump the `rusty-teams` pin's URL.

## discord-phoenix

[Discord Phoenix](https://github.com/RoxasYTB/project-phoenix), an unofficial native Discord client in Rust, built from source with nixbook's patch and installed by `desktopApps` on every Linux machine, in Vesktop's place (the Mac keeps Vesktop). In its demo mode it uses about 150 MB and next to no CPU, where Vesktop takes several hundred MB. Discord's terms don't allow third-party clients, and an account can be limited for using one (its author's was, after a few messages sent in quick succession). DAI has no Discord tool.

**Colours**: the desktop's, live, light or dark, where nixbook-shell runs (Settings → Appearance → Color generation → Apps → Discord Phoenix).

What the patch adds, after the Vencord plugins of the same purpose:

- **petpet**: right-click someone → _Pet_, or `/petpet` from the `/` menu, then `@` and someone from the list: their avatar patted, as a GIF waiting in the message box;
- **Translate** in a message's menu: into English, under the message (the message's text goes to Google, only when you ask; a click hides it);
- **Ctrl+Up / Ctrl+Down** in the message box: reply to the newest message, then the one above, and back;
- links are sent without their tracking parameters, files under a random name;
- custom emoji you can't use are sent as a link to their picture;
- after a name in the chat: the username when it differs, a speaker while that person is in a voice channel, and what they are on (desktop, browser, phone, console), which the member list shows too;
- members online and in all, on top of the member list; how long you have been in a call; five quick reactions instead of three; a notice when a friend or a friend request is gone;
- games and other apps show as your activity (upstream's pull request 162);
- **screen sharing at the best quality**: every resolution and frame rate without Nitro, up to the screen's own size at 60 frames a second (the default is 1440p at 60; _Custom_ → _Source_ for the full size). The picture stays on the GPU from niri to the encoder (VA-API; x264 without one): on totoro, 2880×1800 at 60 takes about a tenth of a core. A shared window keeps its own size, and a still picture goes on sharpening. Discord's own client only offers these qualities with Nitro or in a boosted server, so this is one more way for an account to be noticed.

Not there: hidden channels (Phoenix would ask Discord for channels you can't read, which gets accounts noticed), DeArrow, previews of linked messages, the Spotify controls and the folder column.

It doesn't check for updates and doesn't take over `discord://` links. To update: see the top of `customPkgs/discord-phoenix.nix`.

## Adding a package

1. Add the source pin: `npins add github <owner> <repo>` (or `--branch main`).
2. Create `customPkgs/<name>.nix`, a function of `{ pkgs }` reading `(import ../npins).<name>`.
3. Use it as `pkgs.customPkgs.<name>` in a module.
4. `run-tests repo` instantiates every custom package.
