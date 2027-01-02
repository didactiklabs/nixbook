# Themes & colours

## Choosing a theme

The theme is `appearance.theme`. Switch it from:

- **Settings → Themes**;
- the desktop's right-click menu → _Theme_;
- the **launcher's theme mode** — **Mod+X**, or type the `@` prefix: every theme and variant, type to filter, Enter applies;
- an AI agent (`set_theme`: "switch to Persona 3 Reload").

| Theme       | Variants                                                  | Look                                                                                                                                                                                       |
| ----------- | --------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `material`  | —                                                         | The default: colours from the wallpaper on Liquid Glass panels (below)                                                                                                                     |
| `persona`   | `p5` (Royal, default), `p3r` (3 Reload), `p4` (4 Revival) | Black (navy, dark amber) and one loud colour: straight, sharp panels with an accent slash, a hairline edge and a short hard shadow, Oswald titles; notifications as the in-game phone chat |
| `chiikawa`  | `chiikawa` (default), `usagi`, `momonga`                  | Soft off-white and a muted pastel of the character: rounded titles, a wash of its colour and the character, small, in the side panels' corner                                              |
| `cyberpunk` | `yellow` (default), `red`, `cyan`                         | Cyberpunk 2077, after its UI art: near-black, one neon colour, hairline frames with cut corners, Rajdhani titles; in-world screen wallpapers and glitch effects in the cut-ins             |
| `ghibli`    | `totoro` (default), `spirited`, `mononoke`                | Studio Ghibli: painted wallpapers and the films' natural colours, soft Zen Maru Gothic titles, the film's spirit, small, in the side panels' corner                                        |

```nix
programs.nixbook-shell.settings.appearance = {
  theme = "chiikawa";          # an enum: a typo fails evaluation
  chiikawa.variant = "usagi";  # likewise for the variants
};
```

Each theme keeps its own variant (`appearance.<theme>.variant`), so switching away and back restores it. Themes with variants also have per-part switches — `palette`, `motion`, `shapes`, `fonts`, and theme extras such as Persona's `halftone`, Chiikawa's `mascot`, Cyberpunk's `glitch` and `frames` (the HUD frames behind the panels) or Ghibli's `spirits` — to take only part of a theme.

## Day and night

**Settings → Themes → A look for the day, another for the night** (`appearance.dayNight = { enable; day; night; }`) puts one look on at sunrise and another at sunset: any theme's variant (`"ghibli:totoro"`), or the wallpaper's colours light or dark (`"material:light"`, `"material:dark"`). The times come from the weather for your place, 7:00 and 19:00 without it. A theme picked by hand, or by a routine, stays until the next switch.

## Calm where you work

In every theme what you read and work in stays clean: straight panels, plain backgrounds, text in a face made for reading. A theme speaks through its colours, its titles, one signature line and small touches; its art is on the wallpaper, the loading screen and the cut-ins.

## Liquid Glass

Every theme but Persona draws its floating surfaces (popups, side panels, dock, launcher, notifications, OSD, menus) and the bar's capsules in a **Liquid Glass** look, after macOS Tahoe: a dark hairline, a light inner edge, a glint along the top and a faint sheen, over a soft shadow. Switches have a white lozenge knob on the accent track, small sliders a thin track and a white knob, buttons darken when pressed instead of rippling, and motion is a calm spring with a slight settle. Each theme tunes the glass in `themes.json` (`style.glass`): Chiikawa's is glossy with a shadow in its line colour, Cyberpunk's a neon rim and glow (seen with its HUD frames off), Ghibli's rim takes the variant's cloud colour. It goes with a theme's `shapes` switch; Persona keeps its comic frames and hard shadows.

The glass is plain static rectangles and a signed-distance shadow drawn only when its surface redraws: no blur pass, no texture, nothing animated, so a still screen costs nothing more. Desktop widgets and the wallpaper grid keep the flat look (their layers redraw often).

## Readability and motion

The shell's own windows (Settings, Calendar, Notes, Tasks, Contacts) are nearly solid, whatever the transparency chosen for the panels, so their text never fights the wallpaper. Cards, side bars and small text keep a minimum contrast in every theme.

Panels open and leave quickly, content that changes slides in from the side it comes from, and buttons give under the click. Nothing moves while you do nothing, so this costs no battery.

## Text and motion

**Settings → Appearance → Text and motion**:

- **Text size** (`appearance.textScale`): the shell's text and icons, from 90 % to 125 %; cards and panels grow with it.
- **Reduce motion** (`appearance.reduceMotion`): what appears fades in instead of sliding, growing or bouncing. Niri's window animations stop, and GTK apps and websites that ask the desktop (`prefers-reduced-motion`) follow.

## Corners

Settings > Appearance > Corners > **Corner roundness** sets how round the corners of panels, popups, cards and buttons are, whatever the theme: 0 square, 1 the theme's own (Chiikawa and Ghibli rounder, Cyberpunk near-square), up to 1.5. A theme's own switch (Ghibli's **Soft rounded corners**, Chiikawa's shapes) only moves between its radii and the plain ones, which are still round; this slider is the one for square corners. Pills, round buttons and switches stay round, except in Persona and Cyberpunk, where they follow the theme's tight corners.

## Wallpapers per theme

With `appearance.wallpaperPerTheme` (on by default), each variant keeps its **own desktop, lock-screen and login-screen wallpapers**: switching variant puts back what it had (the first time, the bundled wallpaper for Chiikawa, Cyberpunk and Ghibli), and a wallpaper picked while in a variant becomes that variant's. Settings → Themes shows them all in one table.

## Sounds and cut-ins

Each theme has its own **notification chime** and **critical sound** — Persona 5's by default, the Velvet Room's chime and the Evoker in Persona 3 Reload, the Midnight Channel's TV in Persona 4, the characters' little voices in Chiikawa, a message ping and an alert in Cyberpunk, the films' sounds in Ghibli. Apart from Persona 5's and Cyberpunk's two, which are audio files, they are **synthesized from scratch** at build time (no sample or melody is taken from the originals); a sound file set in the settings wins.

Important notifications get the theme's **cut-in** — see [Notifications](./notifications#cut-ins).

## Window animations

Under Niri, windows move like the shell's own panels, in every theme: they fade in while growing into place, leave faster than they came, and follow your hand without a bounce when you move, resize or switch workspaces. It is plain niri configuration (`homeManagerModules/niri/animations.nix`); **Reduce motion** turns it off.

## Fonts

Inter (main text, titles, numbers: the closest free face to Apple's SF Pro; a config still on the former default, Google Sans Flex, moves to it once), Google Sans Flex (the digital clock style's default face), Space Grotesk (desktop clock and date) and Readex Pro (AI chat), plus each theme's faces, are shipped with the shell and on the login screen, so nothing falls back to the system font (`appearance.fonts`).

## App colours

Other apps can follow the palette the shell shows (the wallpaper's or the theme's), each switched on under **Settings → Appearance → Color generation → Apps**:

| App             | How it gets the new colours                                                                                                                 |
| --------------- | ------------------------------------------------------------------------------------------------------------------------------------------- |
| Qt & KDE        | Live: `kdeglobals` and a palette-changed signal; Qt apps through qt6ct/qt5ct (`programs.nixbook-shell.appTheming.qt.enable`)                |
| Vesktop         | Live, through its themes folder                                                                                                             |
| YouTube Music   | Live, through its Electron bridge; always dark (the app has no light look), in the theme's colours: surfaces, text, menus, the progress bar |
| Gmail (Meru)    | Live, through Meru's Electron bridge, in every account's Gmail page; light or dark as the palette is                                        |
| Anki            | Live, through nixbook-shell's Anki add-on: its windows and pages, light or dark as the palette is ([Anki](./anki#in-anki-itself))           |
| MangaBox        | Live: [MangaBox](/packages/#mangabox)'s library and both readers, light or dark as the palette is                                           |
| Discord Phoenix | Live: [Discord Phoenix](/packages/#discord-phoenix) under Discord's own colour names, light or dark as the palette is                       |
| Ente Photos     | Live: the library and albums, light or dark as the palette is; an opened photo is still seen on black                                       |
| Websites (Zen)  | Live: every web page in the palette's surface, text and accent (Dark Reader's engine in nixbook's Zen extension); off by default            |
| Zen Browser     | At startup (its `userChrome.css`); while Zen runs, a notification offers to restart it                                                      |

The palette is made **readable** first: text colours get at least 4.5:1 contrast against every surface (outlines 3:1), so a pastel accent that works as a fill never becomes unreadable link or tab text. While the Qt switch is on, colour schemes that a KDE app pinned for itself are removed so it follows the shell. Slack is deliberately not themed.

**Websites (Zen)** puts every page you open in Zen in the theme's colours: [Dark Reader](https://darkreader.org)'s library (MIT, pinned in `nixbook-shell/npins`) runs in nixbook's Zen extension (`zen/pages-theme.js`) on the palette's surface and text colours (a dark palette makes pages dark, a light one light), with links and focus rings in its accent. A new palette reaches open pages at once (sent through the extension's bridge); a Zen started later gets the last one from its bridge. It changes how every site looks, so it is off until you turn it on; private windows are left alone. Sites with their own dark mode may look different than with it.

Gmail's colours come from [Catppuccin's Gmail userstyle](https://github.com/catppuccin/userstyles/tree/main/styles/gmail) (MIT), which follows Gmail's pages as they change: `nixbook-shell/scripts/gmail-template.py` compiles it with each Catppuccin colour mapped to a palette role (base → surface, text → on_surface, the accent → primary…) into `app-templates/gmail.css`. Its icon filters become a grey at the text's lightness (`.gray` in the templates). When Gmail changes and their style follows, bump the script's `REV` and run it again.

Catppuccin's style is made for Gmail's own dark theme, and each Meru account keeps its own Gmail theme. The script adds rules of its own (`EXTRA`) so an account left on a light theme is coloured too: the message list, the search box, the side panel (Calendar, Keep, Tasks…), the compose window opened on its own and the contact suggestions under To. They match elements by their accessibility role and Gmail's long-lived class names, not Google's header classes, which change.

## Adding a theme

Themes are declared once, in `src/modules/common/themes.json`, which the shell, the Nix options, the login screen and Niri's first frames all read:

1. Add an entry: `id`, `name`, `icon`, `description`, `variants` (each with an optional `palette`), optional `defaultVariant` and `style` — corner rounding, fonts and motion curves as data — plus optional `wallpaper` and `sounds`.
2. With variants, add its `appearance.<id>` block in `src/modules/common/Config.qml` and regenerate the defaults with `nixbook-shell config builtin > builtin-defaults.json`.
3. For anything data can't express, add a singleton gated on `Themes.is("<id>")` and an options section in the Appearance page. Theme lists, variant pickers and menus come from the registry automatically.
