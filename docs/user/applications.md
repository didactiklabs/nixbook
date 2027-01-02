# Desktop applications

## Curated apps

`customHomeManagerModules.desktopApps`:

| Category           | Apps                                                                                                                                                                         |
| ------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Documents & images | **zathura** (PDF), **imv** (images, default viewer), **Ente** (end-to-end encrypted photo library)                                                                           |
| Office             | **LibreOffice** (Writer, Calc, Impress, Draw…)                                                                                                                               |
| Communication      | **Vesktop** (Discord with Vencord) or [**Discord Phoenix**](/packages/#discord-phoenix) (`desktopApps.discord`), [**Rusty Teams**](/packages/#rusty-teams) (Microsoft Teams) |
| Music              | **Spotify**                                                                                                                                                                  |
| Creation           | **OBS Studio**, **Pinta**                                                                                                                                                    |
| Displays           | **wdisplays** (arrange monitors)                                                                                                                                             |
| Browser            | **Firefox** (default for web links unless Zen is enabled)                                                                                                                    |
| Files              | [**Dux Files**](#files), GParted (`filesConfig`)                                                                                                                             |
| Video              | **mpv** with thumbfast, MPRIS and modernx; yt-dlp, [ytui](/packages/#ytui) (YouTube) and [jtui](/packages/#jtui) (Jellyfin) TUIs (`mpvConfig`)                               |

**mpv** plays at its high-quality profile (sharper upscaling, debanding, chroma from luma for cleaner colour edges) with a deep network cache for direct play. **On battery** it uses mpv's default scaler (spline36) without the chroma shader, as long as no picture mode below is chosen: on a Radeon 680M, a 1080p film filling a 2880×1800 screen draws 4 W less (20 → 16 W, a fifth more battery). Back on the charger the high-quality settings return within 30 s. modernx's control bar has menus: the **audio** and **subtitle** buttons open the track menu (right click: the next track), and the **HD** button opens the picture menu, everything off until asked:

- **Anime A, B, C** (Anime4K, drawn art): restore then upscale (blurry or compressed sources), a softer restore (sharp ones), or denoise and upscale (grainy ones).
- **Film** (FSRCNNX): a clean upscale for live action, without Anime4K's painted look.
- **Sharpen** (adaptive-sharpen): a bit of bite for soft sources.
- **Smooth motion**: frame interpolation, 24 fps without judder on a 60 Hz screen; with any of the above, at a GPU and battery cost.

For a YouTube video (anything yt-dlp plays that comes in several qualities), a **gear** button left of HD opens the **quality** menu: one line per size and frame rate (2160p60, 1080p60, 720p…), the playing one marked, and **Every format…** for each codec and bitrate. Picking one goes on from the same moment, and stays for the next videos of the session; right click the gear for the default again. For **Jellyfin**, the same gear lists the copies the server can convert on the fly (1080p 20 Mbps down to 320p) and **Original (direct play)**, which every film starts with. The quality YouTube videos start at is nixbook-shell's setting (Settings > Apps & accounts > YouTube videos, `media.videoQuality`: best, or a height such as 1080), the best without it.

The **track menu** shows each audio and subtitle track with its language's **flag**, its name in English and in the language itself (Japanese 日本語), then the track's title, codec, channels and marks (Forced, SDH, Default, External); the one playing is marked, and the tabs switch between audio and subtitles. Every language gets something: a flag where a country stands for it (French → France, Japanese → Japan; a track tagged with a region gets that region's: en-US → United States, pt-BR → Brazil, zh-Hant → Taiwan, es-419 → Mexico; English → United Kingdom, Portuguese → Portugal, Arabic → the Arab League, Catalan, Basque, Galician, Welsh and Scottish Gaelic their own), and a badge with its code otherwise (Esperanto, Kurdish, Tibetan, Latin…, `?` for an unknown one). mpv draws its text with libass, which can't draw colour emoji, so the flags (from [flag-icons](https://github.com/lipis/flag-icons)) are turned into vector drawings at build time, and the language names come from CLDR. The same menu opens with **g a** (audio) and **g s** (subtitles), in YouTube videos and in the Jellyfin player too. In the Jellyfin player it lists what Jellyfin's web page lists, **external subtitles** included (the player loads one only once it is picked, so mpv alone didn't see them), and a subtitle the server has to burn into the picture is marked **Burned in**.

The keys: **Ctrl+1…5** for the modes, **Ctrl+0** off, **Ctrl+M** smooth motion ([keybindings](/desktop/keybindings)). `desktopApps.mpvUpscaleQuality` picks the networks: `fast` (default, for integrated GPUs) or `hq` (for a dedicated GPU). The Jellyfin player uses the same mpv, controls and menus.

## Cast to a TV or phone

Smart TVs (LG webOS, Samsung, Sony…: DLNA), Chromecasts and your phone (KDE Connect) on the same network can play what plays here, with apps that already do it (`desktopApps`, Linux):

- **In mpv, the cast button** (left of HD in the control bar) **or `C`** (Shift+C): the file or link playing goes to the TV or phone, from where you were, with the external subtitle shown (TVs); mpv pauses. Hovering the button names where it goes; a right click lists the TVs and phones found to pick another one (remembered). The YouTube tab's videos, links, local files and the Jellyfin player all work.
- **`cast-to-tv FILE|LINK`** does the same from a terminal (`--start SECONDS`, `--sub FILE`, `--tv NAME`). `cast-to-tv list` (`--json`) shows the TVs and phones found (`*` the chosen one), `cast-to-tv use NAME` picks another, `cast-to-tv stop` stops a DLNA TV.
- **Go2TV** (launcher): pick a file and a TV in its window, with a playlist, internet radio and an experimental desktop cast.
- **The screen**: **GNOME Network Displays** (launcher) mirrors it over Miracast (on an LG TV, open the **Screen Share** app first so the TV can be found) or to a Chromecast.

How `cast-to-tv` sends each thing:

- **YouTube links** play in the **TV's own YouTube app**, at full quality, once linked: on the TV, YouTube → Settings → **Link with TV code**, then `cast-to-tv pair CODE` (`cast-to-tv unpair` forgets it). Until then they go through go2tv at the best quality YouTube offers in one stream (often 360p).
- **To a phone** (paired and reachable in KDE Connect), the phone gets something to open: a **YouTube** link at the same moment (its YouTube app opens there), a **Jellyfin** item's page on your server (the app or web page offers to resume where the player stopped; the stream link, which holds a key, is never sent), other links as they are. A **local file** is streamed from this computer, nothing copied: the phone gets a private page (a random token, that file only) with a **Play in video player** button, which opens the stream in the phone's **default video player** (a link alone always goes to the browser on Android, the button marks it as a video), from the same moment in players that take a start position (MX Player, mpv-android); the page can also play it itself. It stops working once nothing asked for it for 20 minutes. Android 10 and later don't let KDE Connect open a screen by itself: unless its app is in front, the phone shows a **"Tap to open"** notification with the link, which opens it. If none appears, allow KDE Connect's notifications on the phone (Settings → Apps → KDE Connect → Notifications, the high-priority category included).
- **Files and other links** to a TV go through [go2tv](https://github.com/alexballas/go2tv), in a terminal that is its remote: **p** pause, **←/→** back 10 s / forward 30 s, **PgUp/PgDn** volume, **Esc** stop. A format the TV can't play is converted on the fly (ffmpeg); a web page is resolved with yt-dlp first.

The first time, an LG TV asks whether to allow this computer: accept on the TV. The chosen TV or phone is remembered in `~/.local/state/cast-to-tv/`. A machine with the [firewall](/system/security) on must let the TV reach go2tv's port (3500), and the phone the file's (a random port).

Default applications (MIME): PDF → zathura, images → imv, video → mpv, folders and archives → Dux Files, text → VS Code when installed, else NixVim in kitty.

## Files

[Dux Files](https://github.com/duxlabs-dev/dux-files) (`dfiles`, from the makers of Dux Shell, formerly DankMaterialShell) is the file manager: tabs, a split view, list/grid/column views, archives browsed like folders (zip, 7z, rar, tar…), network shares (sftp, smb, WebDAV, nfs…), the trash, previews with PDFs, search by name or content, and undo.

- With nixbook-shell it takes the shell's **colours and font**, live (Settings > Appearance > Color generation > **Files (Dux)**, `appearance.wallpaperTheming.apps.dux`).
- It also serves the **open and save dialogs** of the apps that go through the desktop portal (Zen, Flatpak apps, nixbook-shell's own pickers…), with GTK's behind it, and "show in folder" (`nixosModules/files.nix`, on machines with a user who has `desktopApps`).
- It starts hidden with the session (`dfiles` user service, ~80 MB) so windows and dialogs open at once.
- Its settings are its own, in its menu (`~/.config/dfiles/ui-settings.json`).
- A phone's files (Phone Connect in the bar, **Browse**) are mounted by KDE Connect and open in it.

## Zen Browser

`customHomeManagerModules.zenBrowserConfig` installs [Zen](https://zen-browser.app) (twilight), a privacy-focused Firefox fork, as the **default browser**, with telemetry, studies and Pocket disabled, tracking protection on and smooth scrolling. It does not offer to save passwords unless `offerToSaveLogins = true`.

With nixbook-shell, Zen follows the shell's colours ([app colours](/nixbook-shell/themes#app-colours)).

### Links that open in an app

`zenBrowserConfig.openInApps` (host → the command opening such a link) sends the links of some sites to their desktop app instead of a tab. On hanamichi, **YouTube Music links** (`music.youtube.com`) play in the YouTube Music app:

```nix
customHomeManagerModules.zenBrowserConfig.openInApps = pear-desktop.nixbookOpenLinks or { };
```

(`pear-desktop` being the package from `nixbookShellConfig.electronA11y`, bridged where nixbook-shell runs.)

- **Clicked or typed in Zen**: a small force-installed extension stops the page load and hands the link to the app (through its native messaging host). The page you clicked from stays as it was; a tab opened just for the link (a link opening a new tab, a middle click) is closed. Private windows are left alone, and when the app can't be started the page loads in Zen as usual.
- **Opened by other apps** (a link in Discord, Slack, a notification, `xdg-open`, `$BROWSER`): `http`/`https` links go through `nixbook-open-url`, which sends the listed hosts to their app and everything else to Zen.

Most Electron apps, YouTube Music included, ignore a link on their command line: the app opens it through nixbook-shell's [bridge](/nixbook-shell/desktop-agents#apps-and-browser-through-the-page), which loads it in the app's page, whether the app was already running (its window comes to the front) or is starting. Without nixbook-shell the app is not bridged, so `nixbookOpenLinks` is empty and links stay in Zen.

## Thunderbird

`customHomeManagerModules.thunderbirdConfig` installs Thunderbird; accounts are configured in its UI, since mail credentials are sensitive.

## Clean app launcher

`customHomeManagerModules.desktopEntriesConfig` (on by default) hides launcher entries that are not real apps — daemons, helpers, settings tools and duplicates (fcitx5 helpers, KDE Connect daemon entries, pinentry, portals, geoclue demos, `nixos-manual`, qt5ct/qt6ct…) — so the launcher shows only what you actually open.

## Per-profile apps

Profiles add their own packages with `home.packages`, for example Slack, Moonlight, Anki, and nixbook's [Actual Budget](/packages/#actual-budget) (AppImage) and [Pear Desktop](/packages/#pear-desktop) (YouTube Music) and [MangaBox](/packages/#mangabox) (Komga) on totoro.

## KDE Connect

KDE Connect runs for every user: phone notifications, clipboard sync, file sharing, remote input and media control. nixbook-shell adds a [Phone Connect bar widget](/nixbook-shell/media#phone-connect).
