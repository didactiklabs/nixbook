# Keybindings Reference

> **Maintenance note for humans & AI agents:** This file is hand-maintained. Whenever
> you add, remove, or change a keybind anywhere in the repo, update the matching
> table here. Sources to check:
>
> - `homeManagerModules/niri/niriConfig.nix` (`programs.niri.settings.binds`)
> - `homeManagerModules/sway/swayConfig.nix` (`wayland.windowManager.sway.config.keybindings` + `modes`)
> - `homeManagerModules/omniwmConfig.nix` (`customHomeManagerModules.omniwmConfig.hotkeys`, macOS)
> - `homeManagerModules/kittyConfig.nix` (terminal binds + the `Mod+Return` spawn bind for every compositor)
> - `homeManagerModules/mpv/upscale.lua` (mpv's picture modes)
> - `homeManagerModules/nixvim/default.nix` and `homeManagerModules/nixvim/plugins/*.nix`
> - Per-profile overrides in `profiles/*/*/{niriConfig,swayConfig}.nix`

`Mod` / `$mod` / `Mod4` / `SUPER` all refer to the **Super (Windows) key**.

Many compositor binds only exist with nixbook-shell (`nixbookShellConfig`),
nixbook's Quickshell desktop shell; the no-shell fallbacks are listed where they
differ.

Keyboards are configured for the **French (AZERTY)** layout. In Sway the
workspace digit keys are therefore bound to their AZERTY symbol names
(`ampersand`=1, `eacute`=2, `quotedbl`=3, `apostrophe`=4, `parenleft`=5, `minus`=6,
`egrave`=7, `underscore`=8, `ccedilla`=9, `agrave`=10).

---

## Niri (scrollable tiling compositor — totoro, tanjiro, nishinoya, hanamichi)

Source: `homeManagerModules/niri/niriConfig.nix`, terminal bind from `kittyConfig.nix`.
Niri is column/scroll based; it has no numbered workspaces (workspaces stack vertically).

### Applications & shell

| Keybind            | Action                                                                                       |
| ------------------ | -------------------------------------------------------------------------------------------- |
| `Mod+Return`       | Launch Kitty terminal                                                                        |
| `Mod+D`            | Launcher / search overlay                                                                    |
| `Mod+Q`            | Launcher in clipboard-history mode                                                           |
| `Mod+N`            | Toggle right sidebar (pinned: closes it, frees its room; again: pinned)                      |
| `Mod+M`            | What plays and your music: playlists, search (again / Escape: closes)                        |
| `Mod+B`            | Toggle top bar                                                                               |
| `Mod+O`            | Toggle workspaces overview                                                                   |
| `Mod+W`            | Open wallpaper selector                                                                      |
| `Mod+S`            | Scratchpad: show its windows over the workspace in use, or hide them                         |
| `Mod+Shift+S`      | Scratchpad: put the focused window in, or take it out for good                               |
| `Mod+Shift+D`      | Peek at the desktop widgets over the windows (again / Escape: back)                          |
| `Mod+Shift+J`      | Learning Japanese: the interface in your language, again: back to Japanese                   |
| `Mod+L`            | Session screen (power menu)                                                                  |
| `Mod+Space`        | DAI's chat window: open, call back, close                                                    |
| `Mod+I`            | Caffeine: no auto-lock or suspend                                                            |
| `Mod+Escape`       | Toggle Settings panel                                                                        |
| `Mod+X`            | Launcher in theme/variant switcher mode                                                      |
| `Mod+G`            | Launcher as window layout picker (restore / save / delete)                                   |
| `Mod+Shift+Escape` | Pause / allow AI desktop control (every agent)                                               |
| `Mod+C`            | Write to DAI in its speech bubble (again: put it away); without nixbook-shell: center column |
| `Mod+K`            | Kiroshi scan: a brief of what's going on, tasks to hand off                                  |
| `Mod+Alt+V`        | Smart clipboard: run the first action offered for a copy                                     |
| `Mod+Alt+N`        | totoro: the touchpad's NumberPad on/off (number keys drawn on the touchpad)                  |
| `Ctrl+Space`       | Toggle fcitx5 input method (when `fcitx5Config` enabled)                                     |

All but `Mod+Return` and `Ctrl+Space` exist only with nixbook-shell; they spawn `nixbook-shell ipc call <target> <function>`.

Inside the right sidebar (nixbook-shell): `Ctrl+P` pins it (open beside the windows, kept across reboots) or unpins it; `Escape` closes it unless it is pinned.

> Note: `Mod+I` is overloaded — it maps to **focus workspace up** _and_ to **toggle idle
> inhibitor**; the shell spawn bind is merged in last and wins. nixbook-shell exposes no
> idle IPC, so it starts/stops the `hypridle` user service directly, which is what actually
> auto-locks and suspends.

### Window management

| Keybind                     | Action                                                                |
| --------------------------- | --------------------------------------------------------------------- |
| `Mod+A`                     | Close window                                                          |
| `Mod+F`                     | Fullscreen window                                                     |
| `Mod+Z`                     | Maximize column                                                       |
| `Mod+C`                     | Center column (nixbook-shell: `Mod+Shift+C`, Mod+C asks DAI)          |
| `Mod+R`                     | Cycle preset column widths                                            |
| `Mod+E`                     | Consume / expel window to the left                                    |
| `Mod+Tab`                   | Toggle overview (all windows)                                         |
| `Mod+Shift+E`               | Quit niri (exit session)                                              |
| `Mod+Shift+P`               | Power off monitors                                                    |
| `Mod+F1`                    | niri's list of keybindings (hotkey overlay)                           |
| `Mod+Ctrl+Shift+F`          | Windowed fullscreen (the app thinks it is fullscreen, stays a window) |
| `Alt+Tab` / `Alt+Shift+Tab` | Recent windows switcher (niri default; `Mod+Tab` stays the overview)  |

### Focus navigation

| Keybind         | Action                        |
| --------------- | ----------------------------- |
| `Mod+Left`      | Focus column left             |
| `Mod+Right`     | Focus column right            |
| `Mod+Up`        | Focus workspace up            |
| `Mod+Down`      | Focus workspace down          |
| `Mod+U`         | Focus workspace down          |
| `Mod+I`         | Focus workspace up            |
| `Mod+Page_Down` | Focus workspace down          |
| `Mod+Page_Up`   | Focus workspace up            |
| `Mod+Ctrl+Up`   | Focus window up (in column)   |
| `Mod+Ctrl+Down` | Focus window down (in column) |

### Moving windows / columns / workspaces

| Keybind               | Action                        |
| --------------------- | ----------------------------- |
| `Mod+Shift+Left`      | Move column left              |
| `Mod+Shift+Right`     | Move column right             |
| `Mod+Shift+Up`        | Move column to workspace up   |
| `Mod+Shift+Down`      | Move column to workspace down |
| `Mod+Ctrl+Page_Down`  | Move column to workspace down |
| `Mod+Ctrl+Page_Up`    | Move column to workspace up   |
| `Mod+Ctrl+U`          | Move column to workspace down |
| `Mod+Ctrl+I`          | Move column to workspace up   |
| `Mod+Shift+Page_Down` | Move whole workspace down     |
| `Mod+Shift+Page_Up`   | Move whole workspace up       |
| `Mod+Shift+U`         | Move whole workspace down     |
| `Mod+Shift+I`         | Move whole workspace up       |

### Multi-monitor

| Keybind                | Action                       |
| ---------------------- | ---------------------------- |
| `Ctrl+Alt+Left`        | Focus monitor left           |
| `Ctrl+Alt+Right`       | Focus monitor right          |
| `Ctrl+Alt+Up`          | Focus monitor up             |
| `Ctrl+Alt+Down`        | Focus monitor down           |
| `Ctrl+Alt+Shift+Left`  | Move column to monitor left  |
| `Ctrl+Alt+Shift+Right` | Move column to monitor right |
| `Ctrl+Alt+Shift+Up`    | Move column to monitor up    |
| `Ctrl+Alt+Shift+Down`  | Move column to monitor down  |

### Media / brightness / screenshot

| Keybind                            | Action                                                                         |
| ---------------------------------- | ------------------------------------------------------------------------------ |
| `Print`                            | Screenshot: nixbook-shell region selector, or area-to-clipboard via grim+slurp |
| `Shift+Print`                      | nixbook-shell: record the screen (region selector in record mode; again: stop) |
| `XF86MonBrightnessUp`              | Brightness +10%                                                                |
| `XF86MonBrightnessDown`            | Brightness -10%                                                                |
| `XF86AudioRaiseVolume`             | Volume +3%                                                                     |
| `XF86AudioLowerVolume`             | Volume -3%                                                                     |
| `XF86AudioMute`                    | Toggle mute                                                                    |
| `XF86AudioMicMute`                 | Toggle microphone mute (nixbook-shell: every microphone)                       |
| `XF86AudioPlay`                    | Play / pause (nixbook-shell's chosen player, else playerctl)                   |
| `XF86AudioPause` / `XF86AudioStop` | Pause the music                                                                |
| `XF86AudioNext`                    | Next track                                                                     |
| `XF86AudioPrev`                    | Previous track                                                                 |

Volume, microphone, brightness and media keys also work on the lock screen (`allow-when-locked`).

### Screen sharing

In the app's share dialog, pick the window "niri Dynamic Cast Target" once; these keys then change what it shows.

| Keybind     | Action                                |
| ----------- | ------------------------------------- |
| `Mod+Alt+W` | Share the focused window              |
| `Mod+Alt+M` | Share the focused monitor             |
| `Mod+Alt+C` | Share nothing (the stream goes empty) |

#### nixbook-shell screenshot selector (open with `Print`)

| Key / click       | Action                                                                               |
| ----------------- | ------------------------------------------------------------------------------------ |
| Drag + left click | Copy the rectangle to the clipboard                                                  |
| `A`               | Annotate: the selection opens in satty to draw on; `Enter` there copies and saves it |
| Right click       | Annotate this selection                                                              |
| `W`               | Window selection: hovering a window selects it, a click takes it whole               |
| `S`               | Screen selection: hovering a screen selects it, a click takes it                     |
| `R` / `C`         | Rectangle / circle selection                                                         |
| `Esc`             | Cancel                                                                               |

The same selector opens to record the screen (`Shift+Print`, the bar's record button, or `nixbook-shell ipc call region recordWithSound`): a rectangle, `W` a window (the area it is shown in when clicked) or `S` a whole screen, recorded with the desktop audio. `Shift+Print` or the record button again stops it; the video is then copied to the clipboard as a file.

---

## OmniWM (macOS)

Source: `homeManagerModules/omniwmConfig.nix` (`customHomeManagerModules.omniwmConfig.hotkeys`), on talia.
niri's binds with **Option** as niri's `Mod` (OmniWM's own modifier; Command stays the apps'). An action
not listed keeps OmniWM's default (Settings → Keyboard Shortcuts); an OmniWM default on a chord taken here
is unassigned. Workspaces are numbered in OmniWM: `Option+1`–`9` switch, `Option+Shift+1`–`9` move the
window there (OmniWM defaults, by physical key, so AZERTY's digit row works too).

| Keybind                                      | Action                                            | niri                        |
| -------------------------------------------- | ------------------------------------------------- | --------------------------- |
| `Option+Return`                              | Open (or focus) kitty                             | same                        |
| `Option+D`                                   | Command palette: launcher                         | same                        |
| `Option+Q`                                   | Command palette: clipboard history                | same                        |
| `Option+B`                                   | Toggle the workspace bar                          | same                        |
| `Option+Tab`                                 | Toggle overview                                   | `Mod+Tab`                   |
| `Option+A`                                   | Close window                                      | same                        |
| `Option+F`                                   | Fullscreen                                        | same                        |
| `Option+Z`                                   | Column full width (maximize column)               | same                        |
| `Option+C`                                   | Center column                                     | same                        |
| `Option+R`                                   | Cycle preset column widths                        | same                        |
| `Option+Left` / `Option+Right`               | Focus column left / right                         | same                        |
| `Option+Up` / `Option+Down`                  | Previous / next workspace                         | same                        |
| `Control+Option+Up` / `Down`                 | Focus window up / down in the column              | `Mod+Ctrl+Up/Down`          |
| `Option+Shift+Left` / `Right`                | Move column left / right                          | same                        |
| `Option+Shift+Up` / `Down`                   | Move column to workspace up / down                | same                        |
| `Control+Option+Shift+Left` / `Right`        | Move window left / right (into / out of a column) | `Mod+E`                     |
| `Control+Option+Shift+Up` / `Down`           | Move window up / down in the column               | —                           |
| `Control+Option+Left` / `Right`              | Focus previous / next monitor                     | `Ctrl+Alt+Left/Right`       |
| `Control+Option+Shift+Page Up` / `Page Down` | Move window to the monitor on the left / right    | `Ctrl+Alt+Shift+Left/Right` |

### macOS shell keys

Source: `homeManagerModules/macosShellKeys.nix` (`customHomeManagerModules.macosShellKeys`), on talia: what nixbook-shell does on these keys, with macOS's own tools. skhd runs them (it needs Accessibility once); Option+N is macOS's own Notification Centre shortcut, set by Nix. A PC keyboard's `Print Screen` reaches macOS as `F13`.

| Keybind         | Action                                                                          | niri (nixbook-shell) |
| --------------- | ------------------------------------------------------------------------------- | -------------------- |
| `Option+W`      | Wallpaper picker: the files in `~/Pictures/Wallpapers` by name, on every screen | `Mod+W`              |
| `Option+L`      | Power menu: Lock, Sleep, Log out, Restart, Shut down                            | `Mod+L`              |
| `Option+N`      | Notification Centre                                                             | `Mod+N`              |
| `Option+Escape` | System Settings                                                                 | `Mod+Escape`         |
| `F13` (Print)   | Screenshot of a region: saved in `~/Pictures/Screenshots` and copied            | `Print`              |
| `Shift+F13`     | macOS's Screenshot toolbar (screen recording too)                               | `Shift+Print`        |

macOS's own `Command+Shift+4` / `Command+Shift+5` keep working.

Input sources (`homeManagerModules/macosInputSources.nix`, `customHomeManagerModules.macosInputSources.ctrlSpace`): macOS's own shortcuts, rebound to fcitx5's.

| Keybind               | Action                                    | Linux (fcitx5)     |
| --------------------- | ----------------------------------------- | ------------------ |
| `Control+Space`       | Next input source (Japanese, the layout…) | `Ctrl+Space`       |
| `Control+Shift+Space` | Previous input source                     | `Ctrl+Shift+Space` |

---

## Sway (SwayFX i3-like compositor — anya)

Source: `homeManagerModules/sway/swayConfig.nix`, terminal bind from `kittyConfig.nix`.
`Mod` = `Mod4` (Super). On **anya** the keybindings are cleared/overridden in
`profiles/anya/khoa/swayConfig.nix` (it is a headless streaming box), so the table
below reflects the shared default module.

### Applications & shell

| Keybind        | Action                                                   |
| -------------- | -------------------------------------------------------- |
| `Mod4+Return`  | Launch Kitty terminal                                    |
| `Mod4+n`       | Kitty with Neovim (nixbook-shell: toggle right sidebar)  |
| `Mod4+m`       | nixbook-shell: what plays and your music                 |
| `Mod4+d`       | nixbook-shell: launcher / search overlay                 |
| `Mod4+q`       | nixbook-shell: launcher in clipboard-history mode        |
| `Mod4+b`       | nixbook-shell: toggle top bar                            |
| `Mod4+o`       | nixbook-shell: toggle workspaces overview                |
| `Mod4+w`       | nixbook-shell: wallpaper selector                        |
| `Mod4+i`       | nixbook-shell: start/stop `hypridle` (idle inhibit)      |
| `Mod4+l`       | nixbook-shell: session screen (power menu)               |
| `Mod4+space`   | nixbook-shell: DAI's chat window                         |
| `Mod4+Escape`  | nixbook-shell: toggle Settings panel                     |
| `Ctrl+space`   | Toggle fcitx5 input method (when `fcitx5Config` enabled) |
| `Mod4+Shift+v` | Run `wlprop` (window property inspector)                 |

### Window management

| Keybind            | Action                         |
| ------------------ | ------------------------------ |
| `Mod4+a`           | Kill (close) focused window    |
| `Mod4+c`           | Reload Sway config             |
| `Mod4+Shift+r`     | Restart Sway                   |
| `Mod4+s`           | Stacking layout                |
| `Mod4+e`           | Toggle split layout            |
| `Mod4+z`           | Tabbed layout                  |
| `Mod4+Shift+space` | Toggle floating                |
| `Mod4+Shift+p`     | Move window to scratchpad      |
| `Mod4+x`           | Move workspace to output right |

### Focus & move

| Keybind            | Action            |
| ------------------ | ----------------- |
| `Mod4+Left`        | Focus left        |
| `Mod4+Down`        | Focus down        |
| `Mod4+Up`          | Focus up          |
| `Mod4+Right`       | Focus right       |
| `Mod4+Shift+Left`  | Move window left  |
| `Mod4+Shift+Down`  | Move window down  |
| `Mod4+Shift+Up`    | Move window up    |
| `Mod4+Shift+Right` | Move window right |

### Workspaces (AZERTY digit row)

| Keybind                     | Action                           |
| --------------------------- | -------------------------------- |
| `Mod4+<digit symbol>`       | Switch to workspace 1–10         |
| `Mod4+Shift+<digit symbol>` | Move container to workspace 1–10 |

Digit symbols: `ampersand`(1) `eacute`(2) `quotedbl`(3) `apostrophe`(4)
`parenleft`(5) `minus`(6) `egrave`(7) `underscore`(8) `ccedilla`(9) `agrave`(10).

### Modes

| Keybind        | Action                |
| -------------- | --------------------- |
| `Mod4+r`       | Enter **Resize** mode |
| `Mod4+Shift+t` | Enter **System** mode |

**Resize mode** (`Return`/`Escape`/`Mod4+r` to exit):

| Key           | Action             |
| ------------- | ------------------ |
| `j` / `Left`  | Shrink width 10px  |
| `l` / `Right` | Grow width 10px    |
| `k` / `Down`  | Grow height 10px   |
| `i` / `Up`    | Shrink height 10px |

**System mode** (`Return`/`Escape` to exit):

| Key       | Action                                              |
| --------- | --------------------------------------------------- |
| `l`       | Lock screen                                         |
| `e`       | Logout (exit Sway)                                  |
| `s`       | Lock + suspend (only where suspend is on: not anya) |
| `r`       | Reboot                                              |
| `Shift+s` | Shutdown / power off                                |
| `Shift+r` | Reboot into BIOS / firmware                         |

### Media / brightness / screenshot

| Keybind                        | Action                                                                     |
| ------------------------------ | -------------------------------------------------------------------------- |
| `Print`                        | Screenshot: nixbook-shell region selector, or `grimshot` area-to-clipboard |
| `Shift+Print`                  | nixbook-shell: record the screen (again: stop)                             |
| `XF86MonBrightnessUp`          | Brightness +10%                                                            |
| `XF86MonBrightnessDown`        | Brightness -10%                                                            |
| `Mod4+equal` / `XF86AudioNext` | Next track (playerctl, works while locked)                                 |
| `Mod4+minus` / `XF86AudioPrev` | Previous track (playerctl, works while locked)                             |
| `XF86AudioPlay`                | Play/pause (works while locked)                                            |
| `XF86AudioRaiseVolume`         | Volume +3% (works while locked)                                            |
| `XF86AudioLowerVolume`         | Volume -3% (works while locked)                                            |
| `XF86AudioMute`                | Toggle mute (works while locked)                                           |

> Note: `Mod4+minus` is bound both to "previous track" and to workspace 6; the later
> workspace binding wins. Use the media keys for track control.

---

## Kitty terminal

Source: `homeManagerModules/kittyConfig.nix`.

| Keybind            | Action                            |
| ------------------ | --------------------------------- |
| `Ctrl+Shift+S`     | Vertical split (in current dir)   |
| `Ctrl+Shift+Enter` | Horizontal split (in current dir) |
| `Ctrl+Shift+W`     | Close tab                         |
| `Ctrl+Shift+Right` | Next tab                          |
| `Ctrl+Shift+Left`  | Previous tab                      |
| `Alt+Left`         | Focus split to the left           |
| `Alt+Right`        | Focus split to the right          |
| `Alt+Up`           | Focus split above                 |
| `Alt+Down`         | Focus split below                 |
| `Shift+Left`       | Move/reorder split left           |
| `Shift+Right`      | Move/reorder split right          |
| `Shift+Up`         | Move/reorder split up             |
| `Shift+Down`       | Move/reorder split down           |

---

## Zsh

Source: `homeManagerModules/zshConfig.nix` (`zshConfig`). Emacs keymap
(`defaultKeymap = "emacs"`; without it zsh switches to vi mode because `$EDITOR`
is nvim), so the usual readline keys work: `Ctrl+A`/`Ctrl+E` line start/end,
`Ctrl+K`/`Ctrl+U` kill to end/start, `Ctrl+W` delete word, `Alt+B`/`Alt+F` word
back/forward. The editing keys (Home, End, Insert, Delete, Backspace, arrows,
Page Up/Down, Ctrl+arrows, Shift+Tab) are bound from the terminal's own
description (terminfo), as bash does, so they work in any terminal.

| Keybind         | Action                                  |
| --------------- | --------------------------------------- |
| `Up` / `Down`   | History search on what is already typed |
| `Ctrl+Right`    | Forward word                            |
| `Ctrl+Left`     | Backward word                           |
| `Delete`        | Delete the character under the cursor   |
| `Home` / `End`  | Line start / end                        |
| `Insert`        | Overwrite mode on / off                 |
| `PgUp` / `PgDn` | First / last line of the history        |
| `Ctrl+Delete`   | Delete next word                        |
| `Shift+Tab`     | Previous completion                     |
| `Ctrl+X Ctrl+E` | Edit the command line in `$EDITOR`      |
| `Ctrl+R`        | Atuin history search                    |
| `Ctrl+T`        | fzf: insert a file path                 |
| `Alt+C`         | fzf: cd into a directory                |

---

## mpv (and the Jellyfin player)

Source: `homeManagerModules/mpv/upscale.lua`, `tracks.lua` and `cast.lua`
(`desktopApps`). Picture modes, off until asked. modernx's control bar has
the same as menus: the **HD** button (left of info) opens the picture menu
(right click: upscaling off), and the **audio** and **subtitle** buttons open
the track menu, each track with its language's flag (right click: the next
track), and the **cast** button (left of HD) sends the video to the TV or phone
(right click: pick another TV or phone). On AZERTY, Ctrl and the digit-row key (`&` `é` `"` `'` `(` … `à`)
work too.

| Keybind  | Action                                                       |
| -------- | ------------------------------------------------------------ |
| `Ctrl+1` | Anime A: restore, then upscale (blurry, compressed sources)  |
| `Ctrl+2` | Anime B: soft restore, then upscale (already sharp sources)  |
| `Ctrl+3` | Anime C: denoise and upscale (noisy, grainy sources)         |
| `Ctrl+4` | Film: a clean upscale for live action (FSRCNNX)              |
| `Ctrl+5` | Sharpen: a bit of bite for soft sources (adaptive-sharpen)   |
| `Ctrl+0` | Upscaling off                                                |
| `Ctrl+M` | Smooth motion on/off (frame interpolation, with any mode)    |
| `g` `a`  | Track menu: audio                                            |
| `g` `s`  | Track menu: subtitles                                        |
| `C`      | Cast to the TV or phone from here (`cast-to-tv`), mpv pauses |

In the track menu:

| Keybind                 | Action                                |
| ----------------------- | ------------------------------------- |
| `↑` / `↓`, wheel        | Move (`PgUp` `PgDn` `Home` `End` too) |
| `←` / `→`, `Tab`        | Switch between audio and subtitles    |
| `Enter`, click          | Pick the track                        |
| `Esc`, `q`, right click | Close (or a click beside the menu)    |

---

## Ente Photos (the gallery)

`customPkgs/ente-desktop/` (nixbook's build of Ente).

| Key                          | Action                                                        |
| ---------------------------- | ------------------------------------------------------------- |
| `Arrows`                     | From photo to photo (the first time: the first one on screen) |
| `Home` / `End`               | The first / last photo                                        |
| `Enter`                      | Open it                                                       |
| `Space`                      | Select it, or no longer                                       |
| `Escape`                     | Leave it (Ente also clears the selection)                     |
| `Delete`                     | Move it, or the selection, to the trash                       |
| `Ctrl+Z`                     | Undo that, while its bar is shown                             |
| `Ctrl+wheel`, `Ctrl++` / `-` | Larger / smaller photos                                       |
| `Ctrl+0`                     | Their usual size                                              |

## Discord Phoenix

What nixbook's patch adds (`customPkgs/discord-phoenix/nixbook.patch`); the rest are Discord's own shortcuts (Ctrl+/ lists them).

| Key         | Action (in the message box)                             |
| ----------- | ------------------------------------------------------- |
| `Ctrl+Up`   | Reply to the newest message, then the one above at each |
| `Ctrl+Down` | Back to the one below, then no reply                    |

## Power menu (nixbook-shell)

Source: `nixbook-shell/src/modules/ii/sessionScreen/SessionScreen.qml`.
Opened with `Mod+L`. Each action shows its letter. `L` and `T` act at
once; the others need a **hold** of about half a second (a bar fills under
the button): let go before and nothing happens, a tap only selects the
button.

| Keybind          | Action                             |
| ---------------- | ---------------------------------- |
| `L`              | Lock                               |
| Hold `S`         | Sleep                              |
| Hold `X`         | Log out                            |
| `T`              | Task manager                       |
| Hold `P`         | Shut down                          |
| Hold `R`         | Reboot                             |
| Hold `F`         | Reboot to firmware settings        |
| Arrows / `Enter` | Move between the buttons / run one |
| `Esc`            | Close                              |

---

## Neovim (NixVim)

Sources: `homeManagerModules/nixvim/default.nix` and `homeManagerModules/nixvim/plugins/*.nix`.
**Leader** = `Space`.

### Core (default.nix)

| Keybind            | Action                     |
| ------------------ | -------------------------- |
| `<leader>a`        | LSP code action            |
| `Shift+H`          | Previous buffer            |
| `Shift+L`          | Next buffer                |
| `Ctrl+L`           | Clear search highlight     |
| `Ctrl+Shift+Up`    | Resize split +2 (height)   |
| `Ctrl+Shift+Down`  | Resize split -2 (height)   |
| `Ctrl+Shift+Left`  | Vertical resize -2 (width) |
| `Ctrl+Shift+Right` | Vertical resize +2 (width) |

### LSP (plugins/lsp.nix)

| Keybind     | Action                |
| ----------- | --------------------- |
| `gd`        | Go to definition      |
| `gD`        | Go to references      |
| `gt`        | Go to type definition |
| `gi`        | Go to implementation  |
| `K`         | Hover docs            |
| `<F2>`      | Rename symbol         |
| `<leader>k` | Previous diagnostic   |
| `<leader>j` | Next diagnostic       |

### Telescope (plugins/telescope.nix)

| Keybind      | Action       |
| ------------ | ------------ |
| `<leader>ff` | Find files   |
| `<leader>fg` | Live grep    |
| `<leader>b`  | Buffers      |
| `<leader>fh` | Help tags    |
| `<leader>fd` | Diagnostics  |
| `<leader>p`  | Recent files |
| `Ctrl+p`     | Git files    |
| `Ctrl+f`     | Live grep    |

### File tree / diagnostics

| Keybind      | Action                            | Plugin           |
| ------------ | --------------------------------- | ---------------- |
| `<leader>n`  | Focus & reveal in Neo-tree        | neo-tree         |
| `<leader>nt` | Toggle Neo-tree width (20 ↔ 40)   | neo-tree         |
| `<leader>t`  | Toggle Trouble diagnostics        | trouble          |
| `<leader>y`  | Focus Trouble diagnostics         | trouble          |
| `<leader>m`  | Markdown preview (markdown files) | markdown-preview |

### Buffers (barbar)

| Keybind     | Action          |
| ----------- | --------------- |
| `Tab`       | Next buffer     |
| `Shift+Tab` | Previous buffer |
| `Ctrl+W`    | Close buffer    |

### Editing — mini.nvim

| Keybind                   | Action                         |
| ------------------------- | ------------------------------ |
| `gsa`                     | Surround add                   |
| `gsd`                     | Surround delete                |
| `gsf` / `gsF`             | Surround find (right/left)     |
| `gsr`                     | Surround replace               |
| `gsh`                     | Surround highlight             |
| `gsn`                     | Surround update n_lines        |
| `Ctrl+Left/Right/Up/Down` | Move line/selection            |
| `f` / `F`                 | Jump forward / backward        |
| `t` / `T`                 | Jump till forward / backward   |
| `;` / `,`                 | Repeat jump forward / backward |

### OpenCode AI (plugins/opencode.nix)

| Keybind        | Action                           |
| -------------- | -------------------------------- |
| `Ctrl+a`       | Ask OpenCode (normal/visual)     |
| `Ctrl+x`       | Execute OpenCode action          |
| `Ctrl+o`       | Toggle OpenCode (normal/term)    |
| `go`           | Add range to OpenCode (operator) |
| `goo`          | Add line to OpenCode             |
| `Ctrl+Shift+u` | Scroll OpenCode up               |
| `Ctrl+Shift+d` | Scroll OpenCode down             |

### 99 plugin (plugins/99.nix)

| Keybind      | Action                   |
| ------------ | ------------------------ |
| `<leader>9`  | 99: Visual (visual mode) |
| `<leader>9x` | 99: Stop all requests    |
| `<leader>9s` | 99: Search               |
| `<leader>9m` | 99: Select model         |
| `<leader>9p` | 99: Select provider      |
