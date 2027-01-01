# Desktop widgets & wallpapers

## Desktop widgets

Widgets live on the desktop, behind your windows, and never take a click there; [peek](#peek-over-the-windows) to see them over the windows. Toggle and arrange them from the desktop's **right-click menu → Widgets** or **Settings → Desktop widgets**:

| Widget      | What                                                                     |
| ----------- | ------------------------------------------------------------------------ |
| Clock       | Digital, or the Material "cookie" clock with a second hand               |
| World clock | Up to four cities                                                        |
| Weather     | Current conditions and forecast                                          |
| Calendar    | Month view with event dots ([Calendar](./calendar))                      |
| Next event  | The next meeting with a _Join_ button                                    |
| To-do       | Your task list                                                           |
| Notes       | Sticky notes                                                             |
| Timers      | Pomodoro, stopwatch, countdown and alarms (once or daily, with snooze)   |
| Media       | Now playing                                                              |
| Visualizer  | Audio spectrum ring or bars                                              |
| Resources   | CPU, memory…                                                             |
| Screen time | Today, the week as bars, the apps used most ([below](#screen-time))      |
| User card   | Your account picture and greeting                                        |
| Custom text | Any text                                                                 |
| Images      | Your pictures, framed and styled                                         |
| Anki        | Today's cards ([Anki](./anki))                                           |
| Contacts    | Birthdays coming up and starred contacts                                 |
| Activity    | Time trained, streak, 12-week heatmap ([SparkyFitness](./sparkyfitness)) |
| Nutrition   | Calories, macros, water ([SparkyFitness](./sparkyfitness))               |

- **Drag** to move and resize; widgets can be placed **per monitor** — each monitor has its own position, size and on/off switch (the menu's switches apply to the monitor it was opened on).
- Widgets can follow the wallpaper's **calm areas** so they don't cover the busy parts.
- **One grid**: cards are whole cells of 132 × 120 px with 12 px between them (2 × 2 = 276 × 252: Notes, Next event, World clock), and dragging snaps to 12 px, so cards placed side by side or one under another line up. Resizing steps a whole cell at a time, live: the To-do list any number of columns and rows (2 × 2 at least), Activity, Nutrition, Anki and Contacts 2 to 4 columns. A card whose content needs more room than its size (the romaji under Japanese while learning it, a long list) grows by just that, never by an empty band; it is back on the grid when its text fits; the others switch between their sizes (1 × 1, 2 × 2…). A size saved before the grid is read as the nearest.
- **Card opacity** (Background → Widgets → Canvas, 0.75 by default) makes cards translucent; **Rounded widget corners** (same place, on by default) off makes the cards and the tiles in them square (buttons keep their shape; the whole shell's corners are **Appearance → Corners**).
- After login, widgets fade in one at a time once the shell has loaded.
- The visualizer **pauses behind windows** (and cava stops), which matters a lot for GPU load. It also **rests while saving power** — the power-saver profile, a low battery, a charger that can't keep up — like a live wallpaper: on a visible desktop it keeps the shell and niri redrawing the whole screen 60 times a second. It follows what plays on this computer: music on your phone, which KDE Connect only relays, doesn't start it. cava is started again by itself when it ends on its own (the audio output changed, PipeWire or EasyEffects restarted). If a visualizer stays flat, `nixbook-shell ipc call mediaControls visualizerStatus` says what feeds it: the player, whether it plays, whether a visualizer can be seen, and whether cava runs.

AI agents can read and edit notes and tasks, set timers and alarms and arrange widgets through the [`widget` tool](./desktop-agents#what-agents-can-do).

### Notes

The Notes card and the **Notes** window (launcher) hold the same notes, in Markdown: the first line is the title, `## ` a heading, `- ` a list, `- [ ] ` a checklist, `**bold**`, links. In the window, a note with any of these opens **as it reads**, its items to tick; **Ctrl+E** (or a double click) edits it. While editing, the buttons at the top or Ctrl+B / Ctrl+I format the selection and Enter goes on with a list (twice ends it). Ctrl+N new, Ctrl+F search, Ctrl+P pin, Up / Down the other notes while reading. They can be [synced with Google Keep](./keep).

### Screen time

Today's total against your other days, the last seven days as bars (click one for that day's apps) and the four apps used most. It reads the [usage habits](./desktop-agents) recorded on this computer: app names and times only, kept here. Where they are off, the widget offers to turn them on; Settings > AI assistant > Memory pauses or clears them. Read when the widget comes on screen and every 10 minutes while it is, never otherwise.

### Peek over the windows

The **Widgets** quick toggle in the right panel (in the quick toggles by default; else add it from their edit mode), **Mod+Shift+D** or `nixbook-shell ipc call widgetsPeek toggle` bring the widgets over the windows, on every screen, the windows dimmed a little behind them. They work as on the desktop: read them, drag them, type in a note, tick a task. A click on the empty space, **Escape**, the toggle again, a workspace switch, another popup opening or the lock puts them back behind the windows, so they are never left in the way. While peeking, _Blur widgets_ has nothing to blur (the wallpaper is behind the windows).

## Adding widgets

Right click the desktop → _Widgets_ → **Add widgets…** (or Settings → Desktop widgets): a tray shows the widgets that aren't on this monitor as they really look. Drag one to where it should be, or click it to put it in the middle. Meanwhile each widget on the desktop has an **×** that takes it off this monitor, with Undo. _Done_, Escape or a click on the empty desktop closes the tray.

## Wallpapers

**Mod+W** opens the **wallpaper selector** (the arrows go through the wallpapers at any time, also while you type a search; Enter applies one): browse folders with thumbnails (regenerated automatically when missing), or fetch wallpapers from **online providers** — downloads continue in the background and can be applied to the desktop or the lock screen. Picking a wallpaper regenerates the palette (Material theme) with a smooth transition. The transition plays on the desktop, and the blurred wallpaper seen through windows and the pinned side panels fades to the new one over the same second instead of switching at once.

In folders, the **back arrow** beside the title (or Alt+Left, or the mouse's back button) returns to the previous folder, Alt+Right goes forward again and Alt+Up opens the parent folder.

- Separate wallpapers for the **desktop**, **lock screen** and **login screen** (empty falls back to the lock screen's, then the desktop's), and [per theme variant](./themes#wallpapers-per-theme).
- A **centred wallpaper** mode draws the image inside a Material shape (heart, cookie…) over a colour.
- **Live (video) wallpapers** are picked like images: the selector lists videos (mp4, webm, mkv, avi, mov) beside the images, with a thumbnail and a **Live** badge, and previews them with their first frame. Applying one transitions to that frame like any wallpaper, then the video starts from it, with nothing on the desktop disappearing or moving on the way. Changing the wallpaper while a video plays starts the transition from the frame on screen, not from the video's first frame. Settings → Wallpaper → Live Wallpaper Folder adds a **Live** button among the selector's folders. The video plays behind the desktop with mpvpaper, at 60 fps and sharp, for little battery:
  - **Prepared ahead of time**: the videos of the wallpaper folders (Pictures/Wallpapers, the Live Wallpaper Folder, the current one's) get their still frame and, only while plugged in, a copy for each screen at exactly its size (lanczos scaling, cropped to cover it) and at 60 fps: under ~47 fps they are motion-interpolated to 60 at the screen's own size (a 4K video keeps its detail; a smaller one is interpolated at its size, then scaled up), faster ones brought down to 60. This runs at idle priority in a systemd unit of its own (`nixbook-live-wallpapers-prepare`; pieces of a video are converted side by side only while enough memory is free — at least 2 GB left for your apps — and one goes back in the queue when they need it), the current wallpaper first, a while after login, when AC power comes back, when screens change and after a video is applied; the first run over a large library takes a while (to interpolate, about 18 s of CPU per second of 1080p video, ~50 s at 2880×1800). A video not prepared yet plays as it is; once its copy is ready, the playing video switches to it on the spot, from the same moment (it just gets sharper). The player draws at the screen's own pixels, also on a fractionally scaled screen (nixbook patches mpvpaper for it: it used to draw at the next whole scale and have the compositor shrink it, which softened the picture). With nothing left to scale, mpv draws the copy the cheapest way: about 13 % of the GPU instead of ~55 % for a 1080p video on a 2880×1800 screen, with no dropped frame.
  - **Instant switching**: going from one live wallpaper to another changes the file inside the running player (no new window, nothing to re-stack); the new video waits on its first frame under the transition, then plays.
  - **Paused when it can't be seen**: while windows cover the whole desktop of that screen (they show its blurred still frame, not the video) — or all the room a pinned side panel leaves, the video then holding still behind the panel —, while locked and with the screens off — and while saving power: in power-saver mode or on a low battery. Unplugging stops the conversion at once (systemd stops its unit); it resumes once plugged in again, skipping what is done — within a video too: interpolation goes in 4-second pieces, kept until the copy is whole. A charger that can't keep up counts as unplugged: when the battery level falls 3 points while plugged in without rising, or stays under the low-battery threshold for 10 minutes without rising, the shell notifies "Charger not keeping up", stops the conversion and pauses the video until the battery charges again (a low-power USB-C charger once let the conversion empty the battery while it showed as charging).
  - Windows blur its still frame, so the GPU doesn't re-blur every frame. Copies live in `~/.cache/nixbook-shell/live-wallpapers` and go with their video.
- **Overview backdrop**: niri's overview (`Mod+Tab`) shows the wallpaper, blurred, around the workspaces instead of a flat colour; for a video, its still frame. It is a picture drawn once by `swaybg` (the shell blurs it and starts it), so it costs nothing while the overview is closed. Without nixbook's niri configuration, add a layer rule with `match namespace="^wallpaper$"` and `place-within-backdrop true`.
- Agents can set the wallpaper (`set_wallpaper`), e.g. from a [folder DAI may write](./ai-assistant#what-dai-can-and-can-t-do) (`ai.writableFolders`).

## Night light

The night-light toggle runs `wlsunset` at the chosen temperature, manually or automatically, without flickering.
