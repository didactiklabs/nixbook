# nixbook-shell

**nixbook-shell** is nixbook's own desktop shell for [Niri](/desktop/niri), written in QML with [Quickshell](https://quickshell.outfoxxed.me): bar, dock, sidebars, launcher, notifications, lock and login screens, desktop widgets, an AI chat, and a choice of themes.

It started as a fork of [pctrade/end4-pC](https://github.com/pctrade/end4-pC), itself a fork of end-4's _illogical-impulse_; it is now its own project, Niri-only, with no upstream to track (credits and licence in `nixbook-shell/src/`).

## Highlights

|                                                          |                                                                                                                         |
| -------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------- |
| [Settings](./settings)                                   | Every option editable in a Settings window — and lockable from Nix, key by key                                          |
| [Themes](./themes)                                       | Material (from the wallpaper), Persona, Chiikawa, Cyberpunk 2077, Studio Ghibli — with their own art, sounds and motion |
| [Bar, launcher & panels](./bar-and-panels)               | ~25 bar widgets, a fuzzy launcher with prefixes, two sidebars, dock, OSD, overview                                      |
| [Notifications](./notifications)                         | Inline replies, cut-ins for important messages, de-duplication, quiet rules, a searchable history                       |
| [Calendar & tasks](./calendar)                           | Your accounts' calendars, reminders and tasks: the Calendar window, the bar, sidebar and desktop                        |
| [Desktop widgets & wallpapers](./desktop-and-wallpapers) | Clock, weather, notes, to-do, timers, visualiser… per monitor; live video wallpapers                                    |
| [Media & phone](./media)                                 | Player selection, per-player volume, equalizer, KDE Connect                                                             |
| [Screenshots & recording](./screenshots)                 | Rectangle, circle, window or screen selection; annotation; recording with audio                                         |
| [Window layouts](./window-layouts)                       | Save where every window is and restore it in one key                                                                    |
| [Lock & login screens](./lock-and-login)                 | Themed lock screen and greeter, security-key cues, a seamless loading screen                                            |
| [AI chat & config assistant](./ai-assistant)             | An offline assistant that answers from your configuration, and DAI in the side panel                                    |
| [Desktop control for AI agents](./desktop-agents)        | An MCP server that lets agents see and drive the desktop, with guardrails and memory                                    |

None of the themes blur a shadow, keeping the shell light on integrated GPUs; the shell has been profiled for latency, idle CPU and GPU cost (popups stay mapped and open in ~40 ms, animations stop when nothing is visible, background work pauses when the screens are off).

## Enable it in nixbook

```nix
# Home Manager (profiles/<host>/<user>/default.nix)
customHomeManagerModules = {
  niriConfig.enable = true;
  nixbookShellConfig.enable = true;
};

# NixOS (profiles/<host>/default.nix)
customNixOSModules = {
  niri = {
    enable = true;
    polkitAgent = false;      # the shell has its own polkit prompt
  };
  greetd.enable = true;       # its login screen becomes the default greeter
};
```

`nixbookShellConfig` wraps the shell's own Home Manager module: it applies the settings shared by every nixbook machine (`homeManagerModules/nixbookShellConfig/settings.nix`, as defaults a profile can override key by key), passes nixbook's Quickshell pin, binds the panels to Niri keys, and gives the assistant this machine's context (host, enabled modules, profile paths, how to deploy).

## How it runs

- The shell is the `nixbook-shell` **user service**, bound to the graphical session.
- `nixbook-shell` is the launcher; `nixbook-shell ipc call <target> <function>` drives it from key bindings and scripts:

```bash
nixbook-shell ipc call search toggle          # launcher
nixbook-shell ipc call sidebarLeft toggle     # AI chat / translator
nixbook-shell ipc call sidebarRight toggle    # notifications & quick settings
nixbook-shell ipc call settings toggle        # Settings window
nixbook-shell ipc call search themeToggle     # theme switcher
nixbook-shell ipc call lock activate          # lock the screen
```

The IPC targets include `ai`, `bar`, `background`, `brightness`, `calendar`, `desktopControl`, `equalizer`, `images`, `layouts`, `lock`, `mediaControls`, `mpris`, `notes`, `notificationHistory`, `osk`, `overlay`, `region`, `screenTranslator`, `search`, `session`, `settings`, `sidebarLeft`, `sidebarRight`, `theme`, `timers`, `todo`, `wallpaper`, `wallpaperSelector`, `widgets`.

See the [keybindings](/desktop/keybindings#applications-shell) for what is bound by default.

### The runtime

The shell's QML runs on [dux-qt-runtime](https://github.com/duxlabs-dev/dux-qt-runtime), Dux Labs' fork of [Quickshell](https://quickshell.outfoxxed.me) with a renderer of its own: it redraws only the part of a window that changed, in step with the screen, and keeps the compiled QML on disk. Against the patched Quickshell nixbook-shell used before, on the same machine: the bar shows after about 3 s instead of 4.5, and the shell holds about 30 % less memory. It uses 50 to 120 MB more graphics memory, and about the same CPU.

To go back to the previous runtime:

```nix
customHomeManagerModules.nixbookShellConfig.runtime = "quickshell";
```

To turn off only the new renderer or the QML cache, set `QS_DISABLE_RENDER_CONTROL=1` or `QS_DISABLE_DISK_CACHE=1` in the shell's environment (`systemctl --user edit nixbook-shell`).

If the shell crashes while the screen is locked, it starts again and locks again by itself. The screen may be plain red for a few seconds: that is niri keeping it locked meanwhile.

### Animations follow the screen's frames

This section is about the `quickshell` runtime; dux-qt-runtime's renderer does the same on its own.

Qt Quick steps animations with the frames of a window only while a single window is shown. A shell keeps dozens of surfaces mapped, so Qt fell back to a 16 ms timer on a 60 Hz screen: 62.5 steps a second for 60 frames, a double step about twice a second, animations 4% too fast, and every mapped surface redrawn each time an animation started from rest. nixbook-shell's Quickshell is patched (`patches/quickshell-frame-synced-animations.patch`) to step animations once after each frame a window was drawn for, and by a timer only while nothing is drawn. Only the surfaces that change are redrawn, and an animation that starts (a hover, a panel opening) shows in the very next frame.

Set `QS_FRAME_SYNCED_ANIMATIONS=0` in the shell's environment to get Qt's own pacing back (to compare, or if a compositor other than Niri misbehaves):

```bash
systemctl --user edit nixbook-shell   # [Service] Environment=QS_FRAME_SYNCED_ANIMATIONS=0
```

### Memory

A shell that keeps its panels ready holds a lot of surfaces: about 27 on one screen. Each costs memory twice: in the shell's process, and in graphics memory, which on an integrated GPU is ordinary RAM that no process's own figure shows (`drm-resident-gtt` in `/proc/<pid>/fdinfo/*`). What nixbook-shell does about it (the allocator is the `quickshell` runtime's; dux-qt-runtime uses glibc's, trimmed), none of which changes what is drawn or how fast a panel opens:

- **One OpenGL context per surface, not two.** Qt's Wayland plugin keeps a second context for every window, to draw a title bar of its own. The launcher sets `QT_WAYLAND_DISABLE_WINDOWDECORATION=1` (niri draws no client-side title bars): 75 fewer driver threads.
- **An allocator set for a desktop.** Quickshell's allocator (jemalloc) defaults to four arenas per CPU core and only hands freed memory back when the thread that freed it allocates again. nixbook-shell's Quickshell is built with 4 arenas, a background thread that returns freed memory, and smaller per-thread caches (`patches/quickshell-malloc-conf.patch`; the `MALLOC_CONF` environment variable still overrides them).
- **Wallpapers decoded at the screen's real size.** Qt rounds a fractional scale up (1.6 becomes 2), so a 2880×1800 panel was treated as 3600×2250 and every wallpaper was decoded 56% larger than the screen, then scaled down while drawing. The shell asks niri for the real scale; the picture is resized once, to the pixels of the screen.
- **Smaller icon atlases.** Qt Quick keeps one texture per window for its small images, sized from the window: 32 MB for a full-screen surface holding a dozen icons. They are 1024×512 (2 MB) here (`QSG_ATLAS_WIDTH`, `QSG_ATLAS_HEIGHT` in `shell.qml`).

Measured with the `quickshell` runtime on a 2880×1800 screen at scale 1.6, two minutes after start: 552 → 429 MB in the shell's process and 717 → 578 MB of graphics memory. Panels open in the same time (first frame after 55–60 ms before and after).

To see where the graphics memory of a process goes on an AMD GPU, buffer by buffer:

```bash
sudo cat /sys/kernel/debug/dri/*/amdgpu_gem_info | less   # one block per process
```

## Using it outside nixbook

The `nixbook-shell/` directory is **self-contained** — nothing in it refers to the rest of the repository, and CI checks that by evaluating a copy of it alone. Use it in any Home Manager configuration:

```nix
{ pkgs, ... }:
{
  imports = [ ./nixbook-shell/hm-module.nix ];

  programs.nixbook-shell = {
    enable = true;
    settings = {
      bar.bottom = true;
      appearance.theme = "persona";
    };
  };
}
```

`import ./nixbook-shell { }` returns:

| Attribute                    | What                                                                        |
| ---------------------------- | --------------------------------------------------------------------------- |
| `package`                    | The `nixbook-shell` launcher                                                |
| `homeManagerModules.default` | The Home Manager module above (`programs.nixbook-shell`)                    |
| `nixosModules.default`       | Optional NixOS module: the login screen, and system facts for the assistant |
| `lib`                        | The settings helpers                                                        |

Arguments: `pkgs`, `runtime` (`"dux-qt-runtime"` or `"quickshell"`), `duxQtRuntimeSrc` / `quickshellSrc` (another pin of either), `withTailscale` / `withNetbird` (leave a VPN CLI out of the shell's PATH — done automatically on NixOS when the service is off).

### Home Manager options

| Option                                   | Default | What                                                              |
| ---------------------------------------- | ------- | ----------------------------------------------------------------- |
| `programs.nixbook-shell.enable`          | `false` | Install and run the shell                                         |
| `programs.nixbook-shell.settings`        | `{}`    | Typed shell settings, [locked in the Settings window](./settings) |
| `programs.nixbook-shell.cliphist.enable` | `true`  | Run the cliphist daemon behind the clipboard history              |

| `programs.nixbook-shell.appTheming.qt.enable` | `false` | Qt apps follow the shell's palette ([App colours](./themes#app-colours)) |
| `programs.nixbook-shell.desktopMcp.*` | | The [desktop control server](./desktop-agents#configuration) |
| `programs.nixbook-shell.assistant.*` | | What the [assistant](./ai-assistant#teaching-it-about-your-machine) knows |

## Source layout

| Path                              | What                                                                                       |
| --------------------------------- | ------------------------------------------------------------------------------------------ |
| `default.nix`                     | Entry point                                                                                |
| `package.nix`                     | The launcher: runtime `PATH`, QML import path, `config` CLI                                |
| `qml.nix`                         | The installed QML tree, with theme art and sounds built at build time                      |
| `dux-runtime.nix`                 | The runtime: dux-qt-runtime from its pin plus `patches/dux-*`                              |
| `quickshell.nix`                  | The previous runtime: Quickshell from its pin plus `patches/`                              |
| `accounts.nix`                    | `nixbook-accounts`: the accounts, contacts, tasks and calendars                            |
| `fonts.nix`                       | Fonts nixpkgs lacks (Google Sans Flex, Space Grotesk, Rajdhani, Zen Maru Gothic, Klee One) |
| `lib.nix`                         | Typed settings options generated from `builtin-defaults.json`                              |
| `hm-module.nix`                   | `programs.nixbook-shell`                                                                   |
| `nixos-module.nix`, `greeter.nix` | NixOS side: system facts, the login screen                                                 |
| `scripts/`                        | `config` CLI, assistant facts, desktop control MCP server, greeter theme…                  |
| `src/`                            | The QML tree                                                                               |
| `tests/`                          | Script tests, lib unit tests, the self-containment check                                   |
