# Niri

[Niri](https://github.com/YaLTeR/niri) is a scrollable-tiling Wayland compositor: windows are arranged in **columns on an infinite horizontal strip**, and workspaces stack vertically per monitor. It is Nixbook's preferred compositor.

## Enable it

```nix
# NixOS (profile)
customNixOSModules.niri.enable = true;

# Home Manager (user)
customHomeManagerModules.niriConfig.enable = true;
```

## System module

`customNixOSModules.niri`:

- the niri-flake NixOS module (pinned with npins) running nixpkgs' Niri, with the niri.cachix.org binary cache;
- **polkit-gnome** as authentication agent — set `polkitAgent = false` when the shell provides its own (nixbook-shell does);
- Wayland utilities: fuzzel, grimblast, wl-clipboard, libnotify, **xwayland-satellite** for X11 apps;
- `nm-applet` / `nm-connection-editor` (WPA Enterprise prompts), the GTK file chooser portal, the GNOME portal backend and the Secret portal → GNOME Keyring;
- a hyprlock PAM service with U2F and keyring re-unlock;
- `accessibility` (on by default): the at-spi accessibility bus;
- on NVIDIA, the driver profile that keeps Niri's VRAM usage in check.

## User configuration

`homeManagerModules/niri/niriConfig.nix` manages the whole Niri configuration declaratively:

- **key bindings** — see [Keybindings](./keybindings#niri-scrollable-tiling-compositor-totoro-tanjiro-nishinoya-hanamichi);
- **window rules**: windows at 85 % opacity with per-app exceptions, rounded corners, and **xray blur** for every window (the wallpaper blurred once and cached — cheap on integrated GPUs); a few popups (e.g. a video call) stay opaque;
- 10 px gaps, a focus ring, a soft drop shadow outside each window, client-side decorations disabled, hot corners off;
- the **Alt+Tab** window switcher (niri's recent windows) in the theme's colours;
- volume, microphone, brightness and **media keys** (play/pause, next, previous; nixbook-shell's chosen player, else playerctl) that also work on the lock screen;
- niri's own list of shortcuts on **Mod+F1**, every shell bind with a readable title;
- [screen sharing](#screen-sharing) helpers;
- idle management with [hypridle](./#idle-and-locking-niri);
- the desktop shell's panels bound to keys through `nixbook-shell ipc call …`;
- `swaybg` for the wallpaper only when nixbook-shell (which paints its own) is off;
- **theme-coloured window animations** with nixbook-shell: the shell rewrites an included `nixbook-shell-animations.kdl` with its palette, so open/close animations (e.g. the Persona slash) follow the theme live.

## Screen sharing

Screen sharing goes through `xdg-desktop-portal-gnome`, which niri drives: its dialog offers whole screens and single windows. Some apps (Zoom, some Electron apps) only ask for screens, and then the dialog has no Window tab.

- **Dynamic cast target**: pick the window "niri Dynamic Cast Target" in the dialog once. It starts empty; **Mod+Alt+W** then shows the focused window, **Mod+Alt+M** the focused monitor and **Mod+Alt+C** nothing, without sharing again.
- The window being shared (a window share or the dynamic target) gets a **red frame**.
- **Blocked out** for viewers (a black box; your screen and screenshots are unchanged): password managers, authenticators and password prompts (pinentry, the keyring's), private browsing windows, and the shell's notification popups, cut-ins, DAI's bubble and smart clipboard chips.
- **Mod+Ctrl+Shift+F**: windowed fullscreen. The app thinks it is fullscreen but stays a normal window, to share a slideshow without the browser's toolbars.

Blocking out covers the screencast portal only. The shell's screenshot selector shows a frozen copy of the screen, so while you take a screenshot during a share, viewers may briefly see a blocked window.

## Windows that reopen in place

Some apps close their window and open a new one in its place: **Moonlight** hides its window while a game streams and opens a stream window, then does the reverse when the game ends; **Discord** (Vesktop) restarts itself (updates, the Electron bridge) through its splash. Niri sees a new window each time, so it used to come back at the default width, next to whatever had focus, on whichever workspace you were looking at.

The `niri-keep-place` user service fixes that for the apps in `customHomeManagerModules.niriConfig.keepPlace.apps` (default: Moonlight and Vesktop). A new window of one of them that opens while another window of the same app is open, or less than 30 seconds after one closed, gets that window's place: its workspace, floating or tiled like it, its size, and its column or floating position. Nothing is kept longer: an app you start later, or after a reboot, opens like any other window.

- The column is only restored while the new window has the focus (niri can only move the focused column).
- If the old window's workspace is gone (niri removes an empty one you've left), the new window stays where it opened, still at its size.
- `titles` limits an app to its main window: Vesktop's is titled `Discord…`, so its splash and popouts open as usual.

```nix
customHomeManagerModules.niriConfig.keepPlace.apps = {
  "com.moonlight_stream.Moonlight" = { };
  vesktop.titles = [ "Discord( \\||$)" ];
  "some.other.App" = { }; # niri msg windows shows each window's app id
};
```

Set it to `{ }` to turn the service off.

Per-user and per-machine overrides (monitor layout, scales, extra binds) live in the profile, e.g. `profiles/totoro/khoa/niriConfig.nix`.

## Scratchpad

niri has no scratchpad; nixbook-shell gives it one (as Dux Shell does). **Mod+Shift+S** puts the focused window aside; **Mod+S** calls the windows put aside over the workspace you are on, floating, and hides them again. **Mod+Shift+S** on one of them takes it out for good, at the width it had among the tiles.

They wait on a workspace named `scratchpad`, which exists only while it holds some. From scripts: `nixbook-shell ipc call scratchpad toggle|move|status`.

## Concepts

| Term      | Meaning                                                         |
| --------- | --------------------------------------------------------------- |
| Column    | A vertical stack of windows; the strip scrolls column by column |
| Workspace | A strip; workspaces are stacked vertically on each monitor      |
| Output    | A physical monitor, each with its own workspaces                |
| Overview  | A zoomed-out view of every workspace (**Mod+Tab**)              |
