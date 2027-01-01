# Media & phone

## Players

**Mod+M**, a click on the dock's media card or on the bar's media widget opens the **media popup**: what plays with its controls and, once YouTube Music is signed in, your [playlists and its search](#youtube-music-in-the-background) right under it. Type to search at once, pick a song or a playlist, and Escape or a click elsewhere closes it: no need to keep a panel open for music.

The shell follows every MPRIS player (Spotify, browsers, mpv, YouTube Music, phone players via KDE Connect) and lets you pick which one the controls drive:

- a **source selector** — _Auto_ plus one chip per player, with its icon and a playing pulse — at the top of the media popup and the sidebar player; **scroll** the bar's media widget or the dock card to switch;
- _Auto_ follows your preferred player, then the last one that started playing; a source you picked hands back to _Auto_ while it is closed or has nothing loaded (an idle Jellyfin player) and another player has a track, and scrolling skips players with nothing loaded;
- **per-player volume**: the volume controls act on the player's own PipeWire stream (browsers and Electron players ignore MPRIS volume);
- transport controls: previous/next, ±10 s seek, shuffle, repeat, and **Stop** (ends playback instead of pausing it; the YouTube Music tab, the YouTube tab's video card and the Jellyfin tab's playing bar have the same button);
- a **⋯ menu** with what the player supports: stop, fullscreen, the track link (copy, open, **send to your phone**), play a link from the clipboard, _Up next_, playlists, raise or quit the player.

## YouTube Music in the background

Your YouTube Music playlists, played without a window: the **Music** page of the right sidebar's Media tab (Mod+N; Settings > Panels turns it off) lists them, Liked Music first. Click one for its songs, then **Play**, **Shuffle**, or a song to start from. In one of your own playlists, hover a song for its **remove** button: a first click asks, a second within 3 seconds takes the song out (in Liked Music, the like is taken back). To **delete** one of your playlists, open it and click the bin beside Play, then again within 3 seconds (YouTube Music can't bring it back; Liked Music can't be deleted). Playlists made by others have neither button. The **Search YouTube Music** field above them searches the whole catalogue, songs first and then videos (covers, live versions, what isn't released as a song), once you stop typing or on Enter. Click a result to play it, with the rest of that list after it. Escape or the cross clears the search. It plays in mpv, audio only, and shows like any player: the bar, the media controls, the media keys and the synced lyrics. The tab has shuffle, previous, play/pause, next, repeat (off, the playlist, one song), the lyrics of the song it plays (whatever other player is open; timed by YouTube Music's own lyrics for that recording when it has them, else by [lrclib](https://lrclib.net)'s entry of the song's length), a **playlist** button that adds the song playing to one of your playlists (Liked Music likes it, **New playlist** makes a private one), and the player's own volume: a slider and a mute button under the controls, which set this player's volume only, not the system's, and are kept for the next time.

What the background player plays goes in your **YouTube history**, as it would from YouTube Music's own player (a song heard less than 5 seconds doesn't). **Settings > Apps & accounts > YouTube Music** has the switch (`media.youtubeHistory`, on by default).

### Offline listening

Songs can play without network:

- **Songs you listen to:** a song heard for 30 seconds is downloaded to this computer (turn it off with **Keep the songs I listen to**).
- **Whole playlists:** open a playlist and click its download button to keep all of it; new songs added to it come down too (it is looked at again every 3 hours).
- **On this computer** (after Liked Music) lists every downloaded song, the last played first.
- **Without network**, the tab says **Offline**: your playlists show as they were the last time, and only the downloaded songs play (the others are dimmed).

The download button next to Refresh opens **Offline listening**: the space used, how much it may use (1 to 32 GB, 4 GB by default), what is downloading, the kept playlists, **Free space** (the songs no kept playlist has) and **Remove everything**. When the space is full, the songs played longest ago make room; a kept playlist's songs never do (if the kept playlists alone fill it, the rest of them waits, and the page says so). The songs are yt-dlp's best audio as it comes (Opus or AAC, about 3–5 MB each), in `~/.cache/nixbook-ytmusic/offline`, downloaded one at a time at low priority by the player's service. From the command line: `nixbook-ytmusic offline status|keep ID|unkeep ID|set limit MB|set auto on|off|clear [--all]`.

The song playing has a seek bar with its time in the tab, and the dock's media card a thin progress line along its bottom edge: click or drag it to seek, hover it for the time.

**Signing in** (the tab, or Settings > Apps & accounts > YouTube Music):

1. Sign in to YouTube Music in your browser (Zen, Firefox, LibreWolf, Floorp, Waterfox, Mullvad Browser, Chrome, Chromium, Brave, Vivaldi, Edge, Opera, Thorium; Flatpak and Snap ones too) or in the YouTube Music app.
2. Click **Use my browser's session**. When several have a login, pick one (the most recent is the default).

The session (that login's YouTube cookies) is kept in your keyring, never in a file; **Sign out** takes it out (your browser stays signed in). Your browser renews those cookies as you use it, and YouTube Music then refuses the copy kept here (edits answered "401 not authorized", an empty library): the player copies the session again from the same browser, the same account only, and tries once more, so you only sign in again when that browser has signed out. The songs play without it; it's only tried for a song that won't play otherwise (age-restricted…).

### Dux Music as the player

[Dux Music](/packages/#dux-music) is a full music app (local files and YouTube Music) whose player keeps going with its window closed. Where it is installed (`nixbookShellConfig.duxMusic.enable`), **Settings → Apps & accounts → YouTube Music → Play music with Dux Music** makes it the player of this page too: one queue, started in the app or here, managed from either, from **Mod+M**, the media keys, the bar or DAI.

- **Signed in by itself** with the session above, the first time something plays; a source you signed in yourself in the app is left alone.
- **Offline listening** is then Dux Music's: the playlists to keep are chosen again, songs already downloaded don't move over.
- **Last.fm** is its own sign-in (the button here opens its page; no API key needed). Local files are scrobbled too.
- **YouTube history** follows the switch below; Dux Music starts it once you have answered its question about online services, in its window.
- **The end of a list** is the end, as before: the similar songs Dux Music can add after it are a setting in the app, turned off the first time.
- It never uses your account to fetch the sound: a song YouTube only plays signed in may not play.

**Last.fm**: **Sign in to Last.fm** opens Last.fm's page where you allow nixbook, then click **I've allowed it**. Last.fm asks for an API key: the YouTube Music app's is used when it is installed; on another computer, **Create an API key** (free, at once) and paste the key and the secret. **Use the YouTube Music app's sign-in** takes its Last.fm sign-in as it is. A song is scrobbled once it has played half its length or 4 minutes (songs over 30 seconds), and shown as now playing when it starts.

Under the hood: `nixbook-ytmusic` (`programs.nixbook-shell.ytmusic.enable`, on by default) reads the library with [ytmusicapi](https://github.com/sigma67/ytmusicapi) and plays through mpv and yt-dlp, the next song's stream resolved while the current one plays (no pause between songs); its player (the `nixbook-ytmusic` user unit) starts when something plays and is the MPRIS player "YouTube Music (background)" only while a song is loaded. `nixbook-ytmusic control next|toggle|shuffle|repeat…` drives it from a terminal or a shortcut.

## YouTube videos

The **YouTube** page of the right sidebar's Media tab (Mod+N; Settings > Panels turns it off) is YouTube without a browser:

- **Home**: the videos of your YouTube home page, as YouTube picks them for you.
- **New**: your subscriptions' videos you haven't seen yet, newest first, from the last 30 days. The chip shows how many there are, and each channel in **Subscriptions** shows its own count ("2 new"). Elsewhere (a channel's page, Home, a search) a video you haven't seen carries a **NEW** badge on its picture, and a channel's page says how many of its videos are new beside its subscribers. A video leaves New once it is in your YouTube watch history (watched anywhere: phone, TV, browser), once you play it from the tab, or when you hover it and click the **tick** (Mark as seen); the **double tick** at the top marks them all seen.
- **Subscriptions**: the channels you're subscribed to (picture, name, subscribers); click one for its latest videos.
- **Search YouTube**: any video; the results come once you stop typing. **Paste a YouTube link** there instead (`watch?v=`, `youtu.be/`, Shorts, live, music.youtube.com) and that video shows at once: Enter (or a click) plays it, from the time in the link (`t=90`, `t=1m30s`) when it has one.

Every video shows its channel, its views and when it came out ("3 d ago", "5 mo ago", "6 y ago"): approximate, as YouTube itself says it; shorts have no date.

Click a video to play it in **mpv**, your mpv with its settings (controls, upscaling…), in a window as wide as the free space, as `Mod+Z` would make it (beside the side panel when it is pinned; `f` for fullscreen); the music playing [in the background](#youtube-music-in-the-background) pauses. While it plays, a card at the top of the tab shows it with **play/pause** and **its own volume** (mpv's, not the system's); the next video starts at the volume you left there. Videos start at the quality chosen in **Settings > Apps & accounts > YouTube videos** (Best, or 2160p down to 360p: the best format that isn't larger), and mpv's **gear** button changes it for the video playing ([the player](/user/applications)).

Click a video's **channel name** (or a channel in Subscriptions) to open its page, with its tabs: **Latest** (newest first), **Popular** (its most viewed, YouTube's own list), **Shorts**, **Live** (its streams) and **Playlists** (click one for its videos); **More videos** goes further. While a channel is open the search field searches **in that channel**. The arrow (or Escape) goes back: out of a playlist, then out of a search, then out of the channel. A channel's page has **Subscribe** (or **Subscribed**: click it, then **Unsubscribe?** to confirm), your YouTube subscriptions themselves.

**Copying links**: hover a video or a channel and click its link button; the playing video's card copies its link at the current moment (`&t=`), so whoever opens it lands where you are. **More videos** at the end of a list loads 30 more (150 at most), and the refresh button asks YouTube again; each page otherwise shows its last copy at once and is asked again when it's more than 10 minutes old. Live streams are marked **LIVE**.

A video you play goes in your **YouTube history** too, and is marked **watched** once you reach its end. It also opens again **where you stopped**: the position is kept on this computer (`~/.local/state/nixbook-ytmusic/video-positions.json`), because YouTube doesn't take a resume point from a player that isn't its own (a link with `&t=` still starts where it says). The same switch, `media.youtubeHistory`, turns the history off.

DAI can do all of this for you too (its `youtube_videos` tool): what's new from your subscriptions, find or play a video, list a channel's latest, popular, shorts, live streams or playlists, search in a channel, pause, seek or change the video's volume, subscribe to a channel or no longer.

Home, New and Subscriptions need your YouTube session: the one [YouTube Music in the background](#youtube-music-in-the-background) signs in with (the same Google login), so there is nothing more to sign in to. Searching works without it.

Under the hood: `nixbook-ytmusic videos home|subscriptions|search` lists them through [yt-dlp](https://github.com/yt-dlp/yt-dlp) (its `:ytrec`, `:ytsubs` and `ytsearch` lists), which follows YouTube's pages as they change; the session is given to it as a cookie file only while it runs. `nixbook-ytmusic videos new` reads the subscriptions feed (`:ytsubs`, with yt-dlp's approximate upload dates) and your watch history (`:ythis`, its latest 300) side by side and keeps the videos in neither; what it has seen in the history, what `watch` played and what `videos seen ID…` marked are kept in `~/.local/state/nixbook-ytmusic/videos-seen.json` (120 days), so a video stays seen once it scrolls out of the history. `nixbook-ytmusic videos channels` lists your subscriptions (YouTube's channels page), `videos channel URL|VIDEO` a channel's Videos tab (a video's channel is found through YouTube's oEmbed when the list didn't give it). `nixbook-ytmusic watch ID --volume N` starts mpv, through niri, so it keeps playing when the shell restarts; the card finds it by the YouTube link mpv publishes over MPRIS and sets mpv's own MPRIS volume (`MprisController` never takes an mpv's PipeWire stream: every mpv shares the binary).

### Watch and listen together

[RPCU Party](https://party.rpcu.io) plays a video or a song at the same instant for everyone, each in their own player: mpv here, a browser for friends who have no nixbook.

- **Start**: hover a video (YouTube tab) or a song (YouTube Music tab) and click the button with **people and a plus**. The party starts playing and its invite link is copied: send it, friends catch up. After a song come the ones below it in the list, as when you play it alone (up to 50); a video plays alone. The first time, your browser opens to link this computer to your account.
- **From the video you are watching**: the same button on the playing video's card makes a party of it, from where you are, in the same mpv window. The window stays yours when you leave.
- **Join**: paste an invite link in the YouTube tab's search field. Your own parties with someone in them show at the top of both tabs.
- **In a party**: a card at the top says who is there and who is still loading, with pause and next (for everyone), your own volume, the invite link, and leaving. Clicking a video or a song adds it to the party. Pausing or seeking in mpv does it for everyone; closing its window leaves.

What was playing here pauses first. Songs play without a window. Live streams can't be shared. Turn it off in **Settings > Apps & accounts > RPCU Party** (`media.party.enable`); `media.party.server` is for a server of your own.

Under the hood: `party follow --json` (`party.nix`) opens your mpv and keeps it within a frame or two of the others. The link to your account is in `~/.config/rpcu-party/token`; revoke it on RPCU Party's page. The shell's `party` IPC target has `share ID youtube|music`, `join LINK`, `toggle`, `next`, `leave` and `status`.

### YouTube links open here

Off by default. Turn it on in **Settings > Apps & accounts > YouTube links** (_Open YouTube links here instead of the browser_), or in Nix with the shell's settings, `nixbookShellConfig.settings.media.youtubeLinks.enable = true`, which locks it in the menu. While it's on, YouTube links open in the shell instead of a browser tab, wherever they are opened:

- a **video** link (`youtube.com/watch?v=`, live, embed, `youtu.be/`) opens the video's page in Zen as usual, so you can read its description and comments; pressing **play** on that page's player plays it in mpv, from where the page was (or the link's time), and the right sidebar's YouTube tab shows it (the panel isn't opened over mpv's window). The page doesn't play on its own meanwhile: YouTube's autoplay is paused. A press is a click or tap on the player or its play button, <kbd>K</kbd>, <kbd>Space</kbd> or the play/pause media key. Shorts play in the page. When the shell can't take the video (not running), it plays in the page. Turn off _Open the video's page in the browser first_ (`media.youtubeLinks.onPlay`) to send video links straight to mpv without the page;
- a **YouTube Music song** link (`music.youtube.com/watch?v=`) plays in the [background player](#youtube-music-in-the-background) and the right sidebar opens on its YouTube Music tab; a song played from a playlist (`&list=`) plays that playlist from the song;
- a **YouTube Music playlist** link (`music.youtube.com/playlist?list=`) plays the playlist (YouTube Music must be signed in).

The same page turns each part off: video links, the page first, YouTube Music links, and opening the right panel (`media.youtubeLinks.videos`, `.onPlay`, `.music`, `.openPanel`). A link of a kind turned off opens in the browser or app as before. Changes apply at once, in Zen too.

In Zen an extension takes the links clicked or typed, and, on a video's page, the press on play. With the page-first switch off it also takes a click on a video inside youtube.com (YouTube changes its page in place there, so the extension catches the click itself). Every other app (Discord, Slack, mail, a terminal: `xdg-open`, `$BROWSER`) goes through nixbook's link router `nixbook-open-url`, which asks the shell first. Both are installed with nixbook-shell and `zenBrowserConfig`, and do nothing while the setting is off. Other YouTube pages (the home page, channels, searches, youtube.com playlists) open in the browser as before. A link the shell can't take also opens in the browser: the shell not running, or a playlist while YouTube Music isn't signed in. Private windows are left alone, so a private window is the way to watch one in the browser anyway. For music.youtube.com, songs and playlists the shell takes go to it, and everything else still goes to `zenBrowserConfig.openInApps`' app (YouTube Music on totoro).

Under the hood: the shell writes its choice to `$XDG_RUNTIME_DIR/nixbook-shell/youtube-links.json`. The extension's native host stays running, watches that file and tells the extension at once, so links the shell doesn't want are never held up. `nixbook-youtube-link URL` (the native host and the router both run it) answers at once while the setting is off, and otherwise calls the shell's `youtubeMusic openLink URL` IPC (`--played`: `openPlayed`, play was pressed on the video's page); it exits 0 when the shell took the link. What a link is is decided once, in `youtube_links.js`, which the shell and both Zen extensions load.

### Jellyfin links open in mpv

**Settings → Apps & accounts → Jellyfin links** (off by default; `media.jellyfinLinks.enable` in Nix): a link to a film, an episode or a series of the Jellyfin server you signed in to plays in mpv on this computer instead of opening Jellyfin's web page. It works for links opened by any app and for links clicked in Zen on another site. Browsing inside Jellyfin's own web page (and reloading it) stays in the browser. When the shell can't play the link, it opens in the browser as before.

## Equalizer

The equalizer panel drives **EasyEffects**: presets or a 10-band curve with preamp, or **Auto**, which picks a curve from the song's Last.fm genre tags. Its optional **agent mode** has a small Claude Code task (Haiku by default) tune the curve for each new song (`equalizer.agent`, `equalizer.agentModel`). The curve it makes for a song is remembered (the last 500 songs, in `~/.local/state/quickshell/user/eq/agent-curves.json`): when that song plays again, the same curve comes back at once, with no new agent run.

## EasyEffects and the volume

With EasyEffects running, every app plays into its sink and EasyEffects plays the result on the default output, which is always a real device: the one you pick in the output list (right click the sound quick toggle), or the one WirePlumber picks when a device comes or goes. The volume slider, the volume keys and the mute are that device's, and EasyEffects' sink stays at 100 % underneath, so there is one volume.

EasyEffects' sink itself is not in the output list, and it is never left as the default output. If it becomes the default (picked in another mixer such as pavucontrol; WirePlumber then also came back to it each time the chosen device went away), the shell clears WirePlumber's stored output choices a second later and a real device takes over. With the sink as the default, EasyEffects chose the device by priority alone (speakers picked, earphones plugged in: the sound went to the earphones), and the device's own volume and mute stayed hidden under the sink's.

An app whose sound gets connected to nothing (it can happen when EasyEffects restarts) is connected back to the default output after 5 seconds, without switching the output by hand.

When the device EasyEffects plays on goes away (Bluetooth earbuds switched off), EasyEffects stays on it instead of following the default output, and nothing is heard at all. The shell notices when apps play into EasyEffects but none of it reaches a device for 5 seconds, and restarts EasyEffects, which then plays on the default output (at most once every 2 minutes).

The volume popup follows the default output's volume. If the shell ever loses track of the default output (it showed as "Unknown" at 0 %, and the popup stopped appearing), it reads the default from PipeWire after 4 seconds and follows it again.

## Echo cancellation

For calls: what plays on the computer (music, a film, the other side of the call) stays out of your microphone, and background noise is reduced. It is a setting for the whole computer, every app: **Settings → Sound → Echo cancellation**, or the **Echo cancellation** quick toggle (add it from the quick toggles' edit mode), or the switch in the audio input dialog (right click the microphone toggle). While it is on, an **Echo-cancelled microphone** is your default input, and calls using the default input move to it; turning it off brings your microphone back. It stays on across logins until you turn it off. To change which microphone it cleans while it is on, pick it in the audio input dialog: the canceller moves onto it (a second's gap) and stays your default input; the list then shows only real microphones. It stays on that microphone: when it disappears for a while (a suspend, unplugged) and comes back, the canceller goes back to it, and EasyEffects' input processing can't pull it away (that used to make a loop with no microphone in it, so apps recorded silence).

It is PipeWire's own WebRTC echo canceller (`module-echo-cancel`, with noise suppression), in the `nixbook-echo-cancel` user service: what the default output plays is the reference it removes, so nothing is rerouted, and switching to headphones keeps working. It works with EasyEffects (your microphone's effects come first). No AI. `programs.nixbook-shell.echoCancel.enable` (on by default) installs it; `nixbook-shell ipc call echoCancel on|off|toggle|status`.

It **rests while nothing records the microphone**: the canceller, its voice stage and the microphone itself only run while an app (a call, a recorder, a level meter) takes sound from the Echo-cancelled microphone, and stop a few seconds after the last one left. Leaving it on costs nothing while you only listen to music (it used to run whenever any sound played: 18 % of a processor core on totoro, with the microphone powered). Nothing to set; `status` says `recorded` and `resting`.

## Clearer voices in calls

While echo cancellation is on, voices in calls are made clearer in both directions, without AI: an equalizer, a compressor and a limiter. Two switches under **Settings → Sound → Echo cancellation**, both on by default; changing one restarts echo cancellation (about a second without microphone).

- **Mine, for the others** — before call apps record you, your voice is equalized for speech (nothing under 100 Hz, less of the boxy 300 Hz, more presence around 3 kHz and air above 8 kHz), then evened out: a quiet voice comes up about 13 dB, a loud one about 8, and nothing goes over −2 dB. Apps still record the **Echo-cancelled microphone**.
- **The others', for me** — call apps play through a **Call voices** output with the same treatment tuned for listening: a quiet speaker comes up about 19 dB and a loud one about 11 (two speakers 21 dB apart end up 13 dB apart). It then plays on your output device, and has its own line in the volume mixer.

Call apps are the ones whose name contains a word of **Call apps** (Settings → Sound → Echo cancellation; `audio.calls.apps`: Vesktop, Discord, Slack, Zoom, Teams, Element, Signal, Telegram… by default). They never go through EasyEffects: its equalizer is tuned for the music playing (a different curve per song in Auto mode, with a negative preamp), not for voices. Without **Call voices** (echo cancellation or the switch off) they play straight on your output device. The rule is read when the sound server and each app start, so a change of the list restarts the sound server (pipewire-pulse): sound pauses a moment, and apps already playing may need a restart to follow it. Under the hood: `nixbook-echo-cancel call-rules` writes it to `~/.config/pipewire/pipewire-pulse.conf.d` and `client.conf.d`.

Calls in the web browser count too, in Zen and the other Firefox-based browsers: a tab whose title is one of **Call sites** (`audio.calls.sites`, regular expressions on the whole title; Google Meet, Jitsi Meet and Microsoft Teams by default) plays on **Call voices** like a call app. These browsers name each tab's sound after the tab's title, which is how a call tab is told from the others, when its sound starts: a YouTube or music tab isn't touched and keeps playing through EasyEffects as before. Chromium browsers give every tab's sound the same name, so their calls can't be told apart and are left as they are.

If the others find your voice too processed, turn the first switch off, or turn off the call app's own noise suppression and automatic gain: two of each in a row is often what sounds worse.

## Phone Connect

The **Phone Connect** bar widget brings KDE Connect into the bar:

- the device icon with its battery (red at 15 % or less unless charging);
- a panel with each device's battery and signal, and actions — **ring / find**, ping, **send the clipboard**, **share a file**, **browse** the phone's files, open SMS, take a photo — limited to what the device supports;
- pairing requests with the verification key (accept, reject, unpair).

Phone players appear in the media source selector, and notifications mirrored from the phone are [de-duplicated](./notifications#duplicates) against the desktop's.
