# Bar, launcher & panels

## The bar

The bar's layout (left, centre, right) is edited in **Settings → Bar** (or pinned in Nix); it can sit at the top or bottom, or be vertical, and be shown on chosen monitors. **Mod+B** toggles it.

On the left or right, the bar is read bottom-up by default (`bar.verticalReversed`, Settings → Bar → Positioning & Styles): the end of the layout (the right section: updates, power, battery, tray…) is on top, its start (launcher, workspaces) at the bottom, and every section's order is flipped; the layout editor names the sections after where they land.

### Styles

**Settings → Bar → Positioning & Styles** sets the bar's shape (`bar.cornerStyle`: Hug — flush with the screen edge, its corners curving into the screen, the default —, Float, Islands, M3, Panel) and how its widget groups are drawn (`bar.borderless`: none — the default, the widgets straight on the bar —, Pills, Separated, Segmented). Under the Liquid Glass look (every theme but Persona, see [Themes](./themes#liquid-glass)): Float is a floating glass slab with a soft shadow; group capsules lying on the bar are one tonal step above it, with a light edge and no outline, and capsules floating over the wallpaper (Islands, M3, the background switched off) get the glass outline; Separated capsules are 4 px apart; a widget with nothing to show (Phone Connect with no phone, the VPN while off…) leaves no empty capsule.

### Widgets

| Widget              | What it does                                                                                                                                                                                                                                                            |
| ------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Launcher button     | Opens the launcher                                                                                                                                                                                                                                                      |
| DAI's chat button   | Opens DAI's chat window (and the translator)                                                                                                                                                                                                                            |
| Workspaces          | Niri workspaces of the monitor                                                                                                                                                                                                                                          |
| Active window       | Title and app of the focused window                                                                                                                                                                                                                                     |
| Clock               | Time and date; resting on it shows the date in full and what comes next; click opens the right panel's Overview, middle click the Calendar                                                                                                                              |
| Next event          | "in 12 min" and the title; joins the meeting when it is about to start ([Calendar](./calendar))                                                                                                                                                                         |
| Media               | Now playing; scroll switches player ([Media](./media))                                                                                                                                                                                                                  |
| Visualizer          | Audio spectrum                                                                                                                                                                                                                                                          |
| Weather             | Current weather                                                                                                                                                                                                                                                         |
| Resources           | CPU, memory, temperatures                                                                                                                                                                                                                                               |
| Network speed       | Up/down throughput, read every 3 s together with the resources                                                                                                                                                                                                          |
| System icons        | Volume, muted microphone, network, Bluetooth: each its own button — click opens its dialog in the right panel (sound output, microphones, Wi-Fi networks, Bluetooth devices), right click mutes or switches it, scroll on the volume changes it; each with a hover card |
| Notifications       | The bell: opens the right panel on the notifications (again: closes it), right click: a Do not disturb menu under it (30 min to tomorrow morning, off); the unread count on it                                                                                          |
| [Battery](#battery) | Charge and state; its panel sets the power profile and the charge limit                                                                                                                                                                                                 |
| Bluetooth           | Connected devices                                                                                                                                                                                                                                                       |
| Keyboard layout     | The active layout / input method                                                                                                                                                                                                                                        |
| Tray                | System tray                                                                                                                                                                                                                                                             |
| Util buttons        | Screenshot, colour picker and screen recording (with its timer)                                                                                                                                                                                                         |
| [Updates](#updates) | Whether the machine is behind the repository; runs the update                                                                                                                                                                                                           |
| [VPN](#vpn)         | Tailscale and NetBird status and control                                                                                                                                                                                                                                |
| Phone Connect       | KDE Connect devices ([Media & phone](./media#phone-connect))                                                                                                                                                                                                            |
| Claude usage        | Remaining Claude quota in the 5-hour and weekly windows, and any one-model weekly limit (Fable)                                                                                                                                                                         |
| Desktop control     | AI agents' activity and the pause button ([Desktop control](./desktop-agents#the-desktop-control-widget))                                                                                                                                                               |
| Dock to panel       | The dock's apps inside the bar                                                                                                                                                                                                                                          |
| Dynamic island      | A compact pill that expands for media, notifications, volume/brightness, timers and the session                                                                                                                                                                         |
| Power button        | Session menu                                                                                                                                                                                                                                                            |
| Divider             | Spacing                                                                                                                                                                                                                                                                 |

The bar tells you what the pointer can do while you hover a widget: an **accent notch** on the side means hovering opens a popup, a **hand cursor and soft highlight** means clicking does something.

Popups come up after a very short wait, so crossing the bar opens none, and go about a third of a second after the pointer left: time enough to reach a panel with controls, not enough to wait for it. Moving to another widget swaps its popup for the last one, and reading along the icons shows each at once.

### Updates

The _Updates_ widget compares `/etc/nixos/version` with the repository (`updates.repoUrl`; nixbook sets its own). Hovering it (or a click, with popups shown on click) opens its panel, which closes a moment after the pointer leaves it, like the battery's: the status and the latest revision, the deployed revision and branch, whether it was deployed from a dirty tree, the last run's result, and **Check**, **Execute** (runs the update service, passwordless through polkit), **Next restart** (installs it as the system the next boot starts: nothing running changes until then; the widget then says it is installed and waiting for a restart, and **Apply now** switches to it at once), the changelog and a live, copyable journal of the run; right-click re-checks. The same controls are in **Settings → Services**.

**Automatic updates** (Settings → Services → System updates → _Install updates automatically_; off by default, or `updates.auto.enable` in the shell's Nix settings): once a check finds a newer revision, the update starts on its own in the background. It waits until:

- main's build of that revision is done for this machine and pushed to the cache (the check reads the `build (<host>)` and `push-cache` jobs from GitHub), so it downloads instead of compiling and a revision whose build failed is never installed; for a repository whose build can't be asked, an hour after the revision appeared;
- the laptop is on the charger (_Also on battery_: over 50 %);
- no window is fullscreen (a game, a film) and no meeting is under way;
- the system was deployed from `main` without local changes.

With _Only from the next restart_ (`updates.auto.nextBoot`), automatic updates are installed that way: nothing restarts in your session, and the update takes effect when you next reboot. A notification says when it starts and when it ends. One that fails isn't retried on its own: **Execute** retries it, and the next revision is tried as usual. The widget's panel says what an update is waiting for. With automatic updates on, the checks run even when _Enable update checks_ is off, and every 10 minutes while main is still building the revision.

An update that brings a new shell restarts it in the background: the bar and wallpaper blink back after a second or two, with no loading screen (see [Loading screen](./lock-and-login#loading-screen)).

### Battery

Hover or click the _Battery_ widget for its panel: charge, time left, health and power draw, and two things to choose (the panel stays open while the pointer is on it):

- **Power profile** — Power saver, Balanced or Performance, the profiles of power-profiles-daemon (also on the power profile quick toggle).
- **Charge limit** — 60 %, 80 % or 100 %: the level at which the battery stops charging. A lithium battery kept at 100 % on the charger ages much faster than one kept at 80 %, so keep 80 % day to day and pick 100 % before a trip. The choice survives reboots. While the charger is plugged in and the limit is reached, the panel says "Plugged in · held at 80%".

The charge limit shows on laptops whose firmware has one (the kernel's `charge_control_end_threshold`: ASUS, Framework, ThinkPad…). Setting it goes through a system unit of [`laptopProfile`](/system/hardware#laptops), without a password for the person at the computer; where that unit is missing and the file isn't writable, the panel shows the limit without letting you change it.

The time left is the shell's own estimate, not UPower's. UPower divides the energy left by one reading of the battery's current every 30 seconds, and that current swings by a third from one second to the next, so its figure jumped (between 3 h and 4.6 h on a ZenBook, half a minute apart), and its time to full ignored the charge limit. The shell averages those readings over time (about five minutes) and, once the battery has dropped a few steps, also measures the energy between its level steps over the last half hour, which is the true drain; the time left uses the mean of the two, or the average alone when they disagree (the load just changed, and the steps are measured again). It counts until the computer suspends itself on a low battery (_Automatic suspend_, Settings → General → Battery) or, while charging, until the charge limit. For the first minute after plugging or unplugging it says _Estimating…_; past an hour it is rounded to 5 minutes. The draw in the panel is the same average.

### Resources

### Only when needed

Some widgets are hidden until they have something to say, so what shows is worth a look: what plays (and five minutes after a pause), the phone while connected, Claude's usage at 25% or less left, the VPN while connected, the microphone while something records, the recording button while it records (Shift+Print starts one), the agents' pause button while one acts or while they are paused, and the updates when there is one to install, one running or one that failed. **Settings → Bar → Only when needed** keeps any of them always there (`bar.onlyWhenNeeded.*`).

The **VPN**, **Phone** and **Updates** tiles of the right panel have the same controls in a dialog of their own; Updates checks at once, and can install what it finds, or update anyway. The DAI robot opens its bubble; a right click, its chat window.

Hovering the resources opens a panel with the memory, swap, processor, disk and network speed, then the **five apps using the processor most now**, each with its memory. An app's processes count as one line, a browser's tabs with the browser. The cross at a line's end asks the app to close (a second click within 3 s confirms); the session's own programs have none. Nothing is measured while the panel is closed. **Mod+L** then **T** opens the task manager for every process.

### VPN

Hover shows Tailscale and NetBird status, IPs and exit node. The panel toggles each VPN, switches tailnet or NetBird profile and sets or clears the exit node, updating optimistically and reverting on failure.

A connect or a switch that needs a sign-in waits for it in your browser (up to 3 minutes): **Cancel**, beside the progress bar, stops it and drops the half-done login (`netbird down` / `tailscale down`), so you can open the right browser workspace or account and connect again. A try left running is ended before the next one starts. From a terminal: `nixbook-shell ipc call vpn status|toggle tailscale|toggle netbird|cancel`.

## Launcher

**Mod+D** opens the launcher. It searches apps with a tiered, typo-tolerant scorer (name, executable, keywords, description…) ranked by how often you use them, and switches mode with a prefix:

| Prefix | Mode                                | Shortcut |
| ------ | ----------------------------------- | -------- |
| _none_ | Apps (and default actions)          | Mod+D    |
| `>`    | Apps only                           |          |
| `;`    | Clipboard history                   | Mod+Q    |
| `:`    | Emoji                               |          |
| `.`    | Symbols                             |          |
| `=`    | Calculator                          |          |
| `$`    | Run a shell command                 |          |
| `?`    | Web search                          |          |
| `/`    | Shell actions                       |          |
| `@`    | Themes and variants                 | Mod+X    |
| `#`    | [Window layouts](./window-layouts)  | Mod+G    |
| `~`    | [Find it](./desktop-agents#find-it) |          |

The launcher also adds tasks to the to-do list.

## Sidebars

Besides their shortcuts and bar buttons, both open from the middle of their screen edge: click the pill to open one to stay, or hold the pointer against the edge a moment (`sidebar.edgeHandles.hoverDelay`, 200 ms by default, or turn `hoverToOpen` off; Settings → Panels) for a peek. A peek is only a glance until you use it, by moving into it and staying a moment or by clicking it: until then your keyboard stays with the window you were in, and moving off the panel closes it at once. A used peek takes the keyboard, and closes shortly after the pointer leaves it. With the bar vertical on that side, the edge is still the trigger — the screen's own edge, over the bar's outer border, so throwing the pointer against it works as with a horizontal bar — and the pill shows just outside the bar (clickable too); with the bar auto-hiding, the edge reveals the bar instead.

### Right sidebar — Mod+N

Quick settings on top, and one page at a time below them, so each gets the whole height:

- **the header** — who you are and the uptime, over your wallpaper, with the buttons to edit the panel, pin it, open Settings and open the session menu. While editing (Escape ends it): the toggles, a reload button, and the picture, a click to choose another, a right click to go back to the wallpaper (`sidebar.banner` off: no picture);
- **the tabs**, always at the same place, and under them the page. The toggles and sliders belong to the first page, the Overview; the other pages have the whole height (**Ctrl+Down** shows the controls there too, **Ctrl+Up** hides them);
- **quick toggles** — network, Bluetooth, sound and microphone mute, dark mode, night light, idle inhibitor, Do Not Disturb, power profile, EasyEffects, on-screen keyboard, screenshot, colour picker — in a classic or Android-style panel, with details pages for **Wi-Fi networks**, **Bluetooth devices** and the **volume mixer**;
- **sliders** for brightness, volume and microphone, each with its value: the icon mutes, the wheel over the row changes it, the arrow at the end picks the device;
- **the small arrow under them** folds both to one row of icons on the Overview (**Ctrl+Up**, **Ctrl+Down** back); it stays as you left it;
- **microphone mute** (the quick toggle, the bar's mic button, the mic-mute key) mutes every microphone at once — the built-in one, a headset, the echo-cancelled one — not only the default input, and a microphone connected while muted stays muted; unmuting turns them all back on;
- **the pages**, picked in the tab strip (a click, or the wheel on it), with Ctrl+Tab or with Ctrl+Page Up/Down: an **Overview** of your day first (the date and weather, what comes next, what plays, the tasks due, the latest notifications, the computer's load, disk and battery; a card's title opens its page; `sidebar.overviewTab` off: without it), the **notification centre** with its [history](./notifications#history), **Media** (Music, YouTube and Jellyfin, picked just under the strip), a **calendar** with the day's events under the month (click a day to list its events, click it again to go back to today; a click on an event opens it in the Calendar, the camera joins its call), the **to-do list** (type in the field at the top and press Enter, with Today, Tomorrow… as you type; one list, deadlines first, what is done folded at its end; a click opens the task in Tasks), with the **pomodoro timer** as its second page. Other tabs say what they have for you: notifications, events left today, tasks due or late, and a dot while a timer or your music runs.

**Pinned** (the pin in the header, or **Ctrl+P**), the panel stays beside your windows, at the same width (340 px), on the page you chose. Otherwise it opens on the Overview, or on the notifications when something arrived; opened again within a minute of closing it, it is as you left it.

**Jellyfin**, a page of Media (once Jellyfin is signed in on this computer; Settings → Panels → Right Sidebar → Jellyfin tab turns it off): _Up next_ — what you started, then the next episode of each series you follow — as wide thumbnails with how far you got, and _Recently added_ as posters, three a row; the field on top searches the whole library's films and series by title (Enter takes the first). A click plays it in mpv on this computer (jellyfin-mpv-shim), where you stopped; a series (or an episode's list button) opens its episodes by season — watched ones ticked, the next one marked, _Play next_ on top — to pick one, the first say. How a play goes (starting, playing, or why it couldn't) shows at the bottom of the tab. The refresh button (or every 10 minutes while it shows) updates the list. While something plays on this computer's Jellyfin player, a bar at the bottom of the tab shows it with pause and a volume slider: the player's own volume (mpv's, not the system output's), remembered for the next film.

_Downloads, to watch offline_: the download arrow on a card or a film's poster you point at, or on an episode's row, keeps it on this computer (the button beside _Play next_: the whole season shown). The file is the server's own, not converted, with its external subtitles; downloads run in the background one at a time, outlive the shell, and go on from where they stopped. **Downloads** (the round arrow beside the search field) lists what is here: size, how each download goes, the space used and free; a click plays one, the bin removes it (a second click confirms), the cross cancels a download. What is downloaded plays from its file in mpv, from where you stopped, with or without the server — when Jellyfin can't be reached, the tab shows your downloads by itself. How far you watched goes to Jellyfin the next time it answers, and what you watched elsewhere comes back (the later of the two wins). Files are in `~/.local/share/jellyfin-offline`.

The panel remembers the page you left it on, but opens on Notifications when something arrived while it was closed; from another page, a badge on the bell counts them. Settings → Panels → Right Sidebar turns off the pages other than Notifications.

It can be **pinned** too: the pin in its header, or Ctrl+P inside it (`nixbook-shell ipc call sidebarRight pin|unpin|togglePin`). Pinned, it stays open beside your windows, which make room for it, on the monitor it was pinned on, even across reboots; Escape and clicks elsewhere don't close it; **Mod+N** does, freeing its room, and Mod+N again opens it pinned, on its monitor (even after a restart). Notification popups show beside it while it is open, pinned or not, unless its Notifications page is the one in view.

**Airplane mode** is among the quick toggles to add (the pencil at the top of the panel): every radio off (rfkill), and back as they were, so one you had already turned off stays off.

### DAI's chat — Mod+Space

The [AI chat](./ai-assistant), and a **translator** when it is on (Settings → Panels), are in a [window of their own](./ai-assistant) since January 2027, not a panel on the left edge.

## Dock

A dock with pinned and running apps (pins can be set from Nix), magnifying and bouncing icons, and a media card with full playback controls.

Rest the pointer on an app for its name and its open windows: click one to go to it, or its × to close it. A **right click** opens the app's menu: its windows, the actions the app itself offers (a private window, a new message…), a new window, _Keep in the dock_ or _Remove from the dock_, and closing. A click opens the app or goes to its next window, a middle click opens a new one, and pinned apps are moved by dragging them. Windows are listed by their titles: Niri gives no picture of a window that isn't on screen.

## Undo

What you delete can be taken back for a few seconds: a bar at the bottom of the screen says what went, with **Undo**. It covers tasks (everywhere they show), the desktop's notes, notifications cleared in the right panel and apps removed from the dock; the Notes and Calendar windows have their own. Resting the pointer on the bar keeps it there. A task is only really deleted from your account once the bar is gone, so it comes back whole. A notification that comes back can be read, without its buttons.

## Other panels

| Panel              | Opens with                   | What                                                                                                                                                                                                                                  |
| ------------------ | ---------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Overview           | Mod+O                        | Workspaces overview                                                                                                                                                                                                                   |
| Session menu       | Mod+L                        | Lock, log out, suspend, reboot, power off — warns when an update or GC is running; L locks and T opens the task manager at once, hold S, X, P, R or F to run theirs, see [KEYBINDS.md](/desktop/keybindings#power-menu-nixbook-shell) |
| Wallpaper selector | Mod+W                        | [Wallpapers](./desktop-and-wallpapers#wallpapers)                                                                                                                                                                                     |
| OSD                | volume / brightness keys     | On-screen indicator                                                                                                                                                                                                                   |
| Media controls     | bar / IPC                    | [Players](./media)                                                                                                                                                                                                                    |
| Equalizer          | media controls               | [EasyEffects equalizer](./media#equalizer)                                                                                                                                                                                            |
| Desktop menu       | right-click on the desktop   | Wallpaper, widgets, theme, window layouts                                                                                                                                                                                             |
| Screen translator  | IPC                          | Translate text on screen                                                                                                                                                                                                              |
| On-screen keyboard | IPC (`osk`)                  | Virtual keyboard                                                                                                                                                                                                                      |
| Polkit prompt      | when an app needs privileges | Themed authentication dialog (takes the keyboard at once)                                                                                                                                                                             |

Panels take the keyboard focus as soon as they open, close when you click outside or switch workspace, and only one dismissable popup is open at a time.
