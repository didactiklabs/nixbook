# Nixbook Custom Module Options

> **Auto-generated** from the Nix module definitions.
> Run `nix-build docs/generate-docs.nix && cp result/MODULES.md docs/MODULES.md` to regenerate.

## Table of Contents

### NixOS Modules

- [bluetoothAutoConnect](#bluetoothautoconnect)
- [caCertificates](#cacertificates)
- [core](#core)
- [fcitx5-lotus](#fcitx5-lotus)
- [firewall](#firewall)
- [gamingConfig](#gamingconfig)
- [getRevision](#getrevision)
- [greetd](#greetd)
- [lanzaboote](#lanzaboote)
- [laptopProfile](#laptopprofile)
- [moonlightCompanion](#moonlightcompanion)
- [netbird-tools](#netbird-tools)
- [niri](#niri)
- [printTools](#printtools)
- [rgbLighting](#rgblighting)
- [simracing](#simracing)
- [sunshine](#sunshine)
- [sway](#sway)
- [tailscale](#tailscale)
- [tools](#tools)
- [vmSupport](#vmsupport)

### Home Manager Modules

- [atuinConfig](#atuinconfig)
- [cliTools](#clitools)
- [desktopApps](#desktopapps)
- [desktopEntriesConfig](#desktopentriesconfig)
- [devTools](#devtools)
- [fastfetchConfig](#fastfetchconfig)
- [fcitx5Config](#fcitx5config)
- [fontConfig](#fontconfig)
- [foxblatConfig](#foxblatconfig)
- [gitConfig](#gitconfig)
- [gojiConfig](#gojiconfig)
- [gtkConfig](#gtkconfig)
- [kittyConfig](#kittyconfig)
- [kubeConfig](#kubeconfig)
- [kubeTools](#kubetools)
- [kubeswitchConfig](#kubeswitchconfig)
- [macosInputSources](#macosinputsources)
- [macosShellKeys](#macosshellkeys)
- [moonlightCompanion](#moonlightcompanion)
- [niriConfig](#niriconfig)
- [nixbookShellConfig](#nixbookshellconfig)
- [nixvimConfig](#nixvimconfig)
- [ocmConfig](#ocmconfig)
- [omniwmConfig](#omniwmconfig)
- [opencodeConfig](#opencodeconfig)
- [oversteerConfig](#oversteerconfig)
- [rbwConfig](#rbwconfig)
- [rtk](#rtk)
- [sshConfig](#sshconfig)
- [starship](#starship)
- [stylixConfig](#stylixconfig)
- [swayConfig](#swayconfig)
- [thunderbirdConfig](#thunderbirdconfig)
- [vscode](#vscode)
- [zenBrowserConfig](#zenbrowserconfig)
- [zshConfig](#zshconfig)

---

# NixOS Modules (`customNixOSModules`)

## bluetoothAutoConnect

### `customNixOSModules.bluetoothAutoConnect.attempts`

- **Type:** `positive integer, meaning >0`
- **Default:** `12`

Reconnection attempts at login.

### `customNixOSModules.bluetoothAutoConnect.enable`

- **Type:** `boolean`
- **Default:** `true`

Remember the last connected Bluetooth audio device (speaker, headset) per user and reconnect to it automatically at login. A user service watches BlueZ on the system bus and records the most recently connected device exposing an Audio Sink / Headset profile (`~/.local/state/bluetooth-autoconnect/last-audio-device`); another one reconnects it after PipeWire is up, retrying for `attempts * interval` seconds (it needs the adapter powered — `hardware.bluetooth.powerOnBoot`, set per profile). BlueZ is also told to retry after a lost link.

### `customNixOSModules.bluetoothAutoConnect.interval`

- **Type:** `positive integer, meaning >0`
- **Default:** `10`

Seconds between reconnection attempts.

---

## caCertificates

### `customNixOSModules.caCertificates.bealv.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to install the Bealv internal CA certificate system-wide. Adds assets/certs/bealv-ca.crt to the system PKI trust store and exposes it at /etc/ssl/certs/bealv-ca.crt so tools like curl, git, and browsers trust internal Bealv HTTPS endpoints without warnings.

### `customNixOSModules.caCertificates.didactiklabs.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to install the DidactikLabs internal CA certificate system-wide. Adds assets/certs/didactiklabs-ca.crt to the system PKI trust store and exposes it at /etc/ssl/certs/didactiklabs-ca.crt so all system tools trust internal DidactikLabs HTTPS endpoints (e.g. the Atuin sync server, private container registries, etc.).

### `customNixOSModules.caCertificates.logicmg.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to install the LogicMG internal CA certificate system-wide. Adds assets/certs/logicmg-ca.crt to the system PKI trust store so all system tools trust internal LogicMG HTTPS endpoints. Used on: nishinoya (aamoyel's machine).

### `customNixOSModules.caCertificates.rpcu.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to install the RPCU internal CA certificate system-wide. Adds assets/certs/rpcu-ca.crt (RPCU VPN CA 2027, limited to *.rpcu.vpn names) to the system PKI trust store and exposes it at /etc/ssl/certs/rpcu-ca.crt so tools like curl, git, and browsers trust internal RPCU HTTPS endpoints without warnings. Zen, Firefox, Chrome and Chromium get every CA turned on here through their enterprise policies.

---

## core

### `customNixOSModules.core.amdgpuPsr`

- **Type:** `one of "off", "no-su", "on"`
- **Default:** `"off"`

AMD Panel Self Refresh (eDP panels): lets the display pipe sleep while the screen content is static, a real idle-battery saving on laptops. - "off": PSR disabled (amdgpu.dcdebugmask=0x10), the long-standing workaround for amdgpu freezes (commit ac1c7574 "amd freeze"). - "no-su": PSR on, only Selective Update disabled (dcdebugmask=0x200), the part behind most Rembrandt/Phoenix freezes and flicker. - "on": the kernel default. Ignored with the AMD gaming profile, which sets its own dcdebugmask.

### `customNixOSModules.core.enable`

- **Type:** `boolean`
- **Default:** `true`

Whether to enable the core NixOS module. This is the foundational system module that configures: - Boot: systemd-boot UEFI loader, plymouth splash screen (silent boot: only errors on the console, no cursor), latest kernel, LVM support, LUKS dm-crypt modules, keyboard backlight on initrd, IOMMU, NTFS + exFAT filesystem support for external drives - Kernel hardening: sysctl security settings (restrict BPF, perf events, ICMP redirects, source routing, suid dumps, kexec, TTY ldisc autoload, mmap ASLR entropy, etc.) and boot parameters (slab_nomerge, page allocator randomisation) - Boot: kernel command-line editor disabled (systemd-boot and lanzaboote) - Locale: Europe/Paris timezone, en_US locale for everything (messages, dates, numbers, units), French keyboard layout - Audio: PipeWire with ALSA and PulseAudio compatibility (PulseAudio disabled) - Hardware: firmware, Intel/AMD CPU microcode, Bluetooth (bluez), uinput - Security: rtkit, polkit (power actions without a password for the local user), U2F PAM (login + sudo), passwordless sudo for wheel, sudo executable by wheel members only - XDG portals: enabled (backends come from the compositor modules) - Nix daemon: lix package, weekly GC via nh clean (keeps the last 5 generations and 7d), store optimisation at 03:45, nix-command + flakes features, custom S3 binary cache, OOM-managed nix-daemon slice, builds at idle CPU/IO priority (no desktop stutter during updates) - Display: xserver disabled (Wayland-only), fonts dir enabled - Env: NIXOS_OZONE_WL=1, NIXPKGS_ALLOW_UNFREE=1 - System state version: 24.05

---

## fcitx5-lotus

### `customNixOSModules.fcitx5-lotus.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable Fcitx5 Lotus — an open-source Vietnamese input method for fcitx5. Unlike a plain fcitx5 addon, Lotus relies on a privileged uinput server that injects key events, so it needs system-level support: a udev rule granting the server access to /dev/uinput, a `uinput_proxy` system user, and a per-user `fcitx5-lotus-server@<user>.service` instance. Set `users` to the list of login users that should get a Lotus server. The Lotus fcitx5 addon is added to i18n.inputMethod.fcitx5.addons, so add "lotus" to the user's fcitx5 input-method group to use it. https://github.com/LotusInputMethod/fcitx5-lotus .

### `customNixOSModules.fcitx5-lotus.package`

- **Type:** `package`
- **Default:** `pkgs.fcitx5-lotus`

The fcitx5-lotus package to install.

### `customNixOSModules.fcitx5-lotus.users`

- **Type:** `list of string`
- **Default:** `[]`

Login users to start a system-level fcitx5-lotus-server instance for. Each user gets one fcitx5-lotus-server@<user>.service.

---

## firewall

### `customNixOSModules.firewall.allowedTCPPorts`

- **Type:** `list of 16 bit unsigned integer; between 0 and 65535 (both inclusive)`
- **Default:** `[]`

List of TCP port numbers to allow inbound through the firewall. Example: [ 22 80 443 ]

### `customNixOSModules.firewall.allowedUDPPorts`

- **Type:** `list of 16 bit unsigned integer; between 0 and 65535 (both inclusive)`
- **Default:** `[]`

List of UDP port numbers to allow inbound through the firewall. Example: [ 51820 ] # WireGuard

### `customNixOSModules.firewall.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable the NixOS stateful firewall (nftables/iptables). Configures a deny-by-default inbound policy: all incoming connections are silently dropped (rejectPackets = false) unless explicitly listed in allowedTCPPorts or allowedUDPPorts. Refused connection attempts are logged to the journal (logRefusedConnections = true). Dropping rather than rejecting packets avoids leaking network topology to external scanners. Outbound traffic is unrestricted. Disabled by default — enable per-machine in profiles/{hostname}/configuration.nix and set the port lists as needed.

---

## gamingConfig

### `customNixOSModules.gamingConfig.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable the gaming-oriented NixOS configuration. This module provides a production-grade gaming setup inspired by Jovian-NixOS (Steam Deck / SteamOS). It bundles: - Steam with remote play, Proton GE and Proton CachyOS compatibility, and extest - GameMode performance daemon - 32-bit graphics and driver support - Gamepad / controller udev rules (uinput, Valve HID devices) GPU-specific tuning (AMD kernel boot parameters and early modesetting) is gated behind the `gpu` option below, so this module is usable on both AMD and NVIDIA machines. Used on: anya (AMD gaming/streaming desktop), hanamichi (NVIDIA desktop), totoro (AMD laptop, `gpu = "none"`: the AMD tuning is for desktops). Reference: https://github.com/Jovian-Experiments/Jovian-NixOS

### `customNixOSModules.gamingConfig.gpu`

- **Type:** `one of "amd", "nvidia", "none"`
- **Default:** `"amd"`

Which GPU vendor the machine uses. Controls vendor-specific tuning: - "amd": applies AMD GPU kernel boot parameters (TDR timeouts, TTM page pool, scheduler submission depth, IOMMU off) and early `amdgpu` modesetting in initrd. - "nvidia": skips all AMD-specific tuning. Configure the proprietary driver (`hardware.nvidia`, `services.xserver.videoDrivers`) in the machine profile. - "none": GPU-agnostic; only the common gaming stack (Steam, GameMode, 32-bit graphics) is applied.

---

## getRevision

### `customNixOSModules.getRevision.enable`

- **Type:** `boolean`
- **Default:** `true`

Whether to embed git metadata about the applied configuration into the system. At build time, reads the local .git directory (if present) and writes a JSON file to /etc/nixos/version containing: - url: the git remote URL (from .git/config) - branch: the checked-out branch (from .git/HEAD) - rev: the full commit SHA (via builtins.fetchGit; for a tree with uncommitted changes, the commit they were made on) - dirty: whether the tree had uncommitted changes - lastModifiedDate: the commit timestamp This allows runtime inspection of exactly which nixbook commit is running, e.g. via: jq . /etc/nixos/version Also consumed by the osupdate script to show the "last applied revision" before pulling a new one. Enabled by default on all machines.

---

## greetd

### `customNixOSModules.greetd.cursorUser`

- **Type:** `null or string`
- **Default:** `null`

With the `nixbook-shell` greeter: the user whose cursor (home.pointerCursor) the login screen shows.

### `customNixOSModules.greetd.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable the greetd display manager. The greeter is chosen with `greeter` (by default nixbook-shell's login screen when a user runs nixbook-shell, else tuigreet): - `tuigreet`: a TUI greeter with a clock, the last session and user remembered, an asterisk-masked password field and a user menu. Its --sessions are built from whichever Wayland compositors are enabled (niri, sway), niri sessions are wrapped with niri-session. - `nixbook-shell`: nixbook-shell's own login screen (Quickshell, in niri or cage) following a user's shell settings: the theme and variant (Material palette from the wallpaper, Persona, Chiikawa…), fonts, account picture, cursor and the login screen wallpaper chosen in the shell's Settings menu (`nixbook-shell.greeter`, nixbook-shell/greeter.nix). It remembers the last user and session, lists the sessions of the enabled compositors, and falls back to tuigreet if it can't start. Either way the greetd PAM service has U2F (YubiKey), fingerprint and GNOME Keyring unlock; both greeters show PAM's prompts ("touch your security key", fingerprint). Depends on at least one compositor module being enabled (customNixOSModules.niri or .sway).

### `customNixOSModules.greetd.greeter`

- **Type:** `one of "tuigreet", "nixbook-shell"`
- **Default:** `"tuigreet"`

The greeter greetd runs (see `enable`).

### `customNixOSModules.greetd.themeUser`

- **Type:** `null or string`
- **Default:** `null`

With the `nixbook-shell` greeter: the user whose nixbook-shell settings the login screen follows (null: the shell's default look, e.g. on a machine whose users run DankMaterialShell).

---

## lanzaboote

### `customNixOSModules.lanzaboote.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable lanzaboote for UEFI Secure Boot. Lanzaboote replaces systemd-boot and signs the kernel and initrd with a machine-specific key so that Secure Boot can verify them. Automatic provisioning is enabled by default: - On first boot, a systemd service generates signing keys. - Another service prepares Authenticated Variables on the ESP, re-signs all boot artifacts, and triggers a reboot. - On the next boot, systemd-boot enrolls the keys into the firmware and Secure Boot enforcement begins. This is a trust-on-first-use model: the first boot is unsigned, subsequent boots are signed and verified. After provisioning, verify with: bootctl status (should show Secure Boot: enabled) sudo sbctl verify (all boot entries should be signed) When this option is enabled: - boot.loader.systemd-boot.enable is forced to false (they are mutually exclusive). - boot.lanzaboote.enable is set to true with automatic key generation and enrollment. - The configurationLimit defaults to 10. Disable this option on machines that do not use Secure Boot.

---

## laptopProfile

### `customNixOSModules.laptopProfile.chargeLimit`

- **Type:** `null or integer between 20 and 100 (both inclusive)`
- **Default:** `null`

Level (%) at which the battery stops charging, on laptops whose firmware has such a limit (`charge_control_end_threshold`: ASUS, Framework, ThinkPad…). A lithium battery kept at 100 % on the charger ages much faster than one kept at 80 %. null sets no limit. This is the limit a boot starts with until one is chosen at run time: `systemctl start battery-charge-limit@<percent>.service` (what nixbook-shell's battery panel does; no password for the person at the computer) applies another one and remembers it across reboots (/var/lib/battery-charge-limit/limit; delete it to come back to this option). Applied at boot and after each resume: some firmwares forget it. On ASUS laptops using nixos-hardware's battery module, its battery-charge-threshold unit is turned off (it wrote its own limit at the same time) and a hardware.asus.battery.chargeUpto other than 100 is the default when this is null.

### `customNixOSModules.laptopProfile.cpuBoost`

- **Type:** `boolean`
- **Default:** `true`

Whether the CPU may run above its nominal frequency (turbo, Core Performance Boost). false caps every core at the nominal frequency its firmware reports (ACPI CPPC `nominal_freq`; on totoro 2.7 GHz instead of 4.77 GHz): cooler, and where the CPU and an integrated GPU share one power budget more of it is left to the GPU in games, for slower single-thread work everywhere. The cap is each core's `scaling_max_freq`, not the global `cpufreq/boost` switch: with that one off the kernel refuses every write to the per-core `boost` files, which power-profiles-daemon writes at each profile change, so the profile could no longer be changed ("Failed to activate CPU driver 'amd_pstate'").

### `customNixOSModules.laptopProfile.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable laptop-specific power and display optimisations. Configures: - logind lid-switch behaviour: suspend on close, lock when on external power, ignore when docked - power-profiles-daemon: dynamic CPU frequency scaling (performance / balanced / power-saver profiles, switchable from nixbook-shell's battery panel) - thermald: Intel thermal management daemon to prevent CPU throttling (Intel CPUs only: the hardware configuration loads kvm-intel) - scx_lavd: sched_ext CPU scheduler built for interactivity and battery life (latency-critical tasks first, fewer cores awake) - Wi-Fi power save on battery, off on the charger (wifiPowerSaveOnBattery) - powerManagement: general power management framework - powertop: power consumption analyser available in the system PATH Enable this on machines that are laptops (totoro, nishinoya, tanjiro). Leave disabled on desktop/server machines (anya).

### `customNixOSModules.laptopProfile.powerProfileOnBoot`

- **Type:** `null or one of "power-saver", "balanced", "performance"`
- **Default:** `null`

Power profile set at every boot, whatever was chosen before. null (the default): power-profiles-daemon keeps the last profile chosen (the bar's battery panel, the power button) across reboots and deploys. Set one to start each boot from it instead (performance left on by a single click cost totoro 23 W instead of 6-11 W at the same light load).

### `customNixOSModules.laptopProfile.wifiPowerSaveOnBattery`

- **Type:** `boolean`
- **Default:** `true`

Wi-Fi power save on battery and off on the charger, switched as the charger is plugged in or out and each time NetworkManager brings a connection up (it applies its own `networking.networkmanager.wifi.powersave` at every activation, which this then corrects). Power save lets the radio doze between packets: less power, but late wake-ups that can make a steady stream (game streaming with Moonlight, a video call) stutter (seen on totoro's MediaTek MT7922). This keeps the radio awake while plugged in and lets it doze on battery. false: NetworkManager's setting alone, whatever the power source.

---

## moonlightCompanion

### `customNixOSModules.moonlightCompanion.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether this machine tells the machines watching its games through Moonlight which Steam game runs (their Discord activity) and, with `musicRadioDir`, what the Cyberpunk 2077 mod Music Radio asks of its companion program (their game radio): the counterpart of `customHomeManagerModules.moonlightCompanion`. It opens no port and needs no login: Sunshine serves each app's cover picture to paired clients, so the `moonlight-companion` user service keeps `linkFile`, a copy of Sunshine's Desktop cover with a few text lines after the picture's end. The Sunshine app whose cover carries it must have `image-path = linkFile` (anya's Desktop app does). Used on: anya.

### `customNixOSModules.moonlightCompanion.linkFile`

- **Type:** `string`
- **Default:** `"/run/user/1000/moonlight-companion/desktop.png"`

The cover picture the service keeps (Sunshine only serves `.png` names). On a tmpfs: it is rewritten up to 20 times a second while the game's radio plays.

### `customNixOSModules.moonlightCompanion.musicRadioDir`

- **Type:** `null or string`
- **Default:** `null`

The `data` folder of the Music Radio mod (Nexus 38098, its in-game files without its own companion program), or `null` for no game radio.

---

## netbird-tools

### `customNixOSModules.netbird-tools.enable`

- **Type:** `boolean`
- **Default:** `true`

Whether to enable NetBird VPN client with the nswitch helper. NetBird is a WireGuard-based overlay network tool for connecting machines across different networks without port-forwarding or static IPs. This module: - Enables services.netbird (daemon only, no systray UI); the daemon starts with the system but connects only on `netbird up` (or nswitch, or the desktop shell's VPN widget), and a daemon restart disconnects - Installs nswitch: an fzf-based TUI that lists available NetBird network IDs (via `netbird networks list`) and switches to the selected one with `netbird network select && netbird up` Enabled by default on all machines.

---

## niri

### `customNixOSModules.niri.accessibility`

- **Type:** `boolean`
- **Default:** `true`

Whether to run at-spi2-core, the accessibility bus: apps publish their widgets (buttons, fields, texts) on it for screen readers, and nixbook-shell's desktop agents read and press them through it (the `ui` tools: a few hundred tokens a window instead of a screenshot). Off, NixOS sets `NO_AT_BRIDGE=1` and `GTK_A11Y=none` and no app publishes anything.

### `customNixOSModules.niri.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable the Niri scrollable-tiling Wayland compositor. Niri is a modern Wayland compositor where windows are arranged in an infinite horizontal scrollable strip rather than traditional workspaces. This module: - Imports the niri-flake NixOS module (sourced from npins, not nixpkgs) - Enables programs.niri with the nixpkgs niri package - Disables the niri-flake bundled polkit agent and replaces it with polkit-gnome as a systemd user service (required for privilege-escalation dialogs) - Installs essential Wayland utilities: fuzzel (launcher), grimblast (screenshots), wl-clipboard, libnotify, xwayland-satellite (X11 app compatibility layer) - Installs networkmanagerapplet (nm-applet + nm-connection-editor) for WPA Enterprise credential prompts and advanced network configuration - Adds xdg-desktop-portal-gtk for FileChooser (avoids Nautilus dependency) - Ensures the GNOME portal backend auto-starts with the session and restarts on crash - Adds the niri.cachix.org binary cache for fast pre-built niri packages - On NVIDIA machines, installs the driver application profile that stops niri's VRAM usage from ballooning (GLVidHeapReuseRatio = 0) Used on: totoro (primary), tanjiro (primary), nishinoya (primary). See also: homeManagerModules/niri/ for per-user compositor configuration.

### `customNixOSModules.niri.polkitAgent`

- **Type:** `boolean`
- **Default:** `true`

Whether to run polkit-gnome as the session's polkit authentication agent. Only one agent can hold the polkit registration per session. Quickshell desktop shells ship their own — nixbook-shell has `services/PolkitService.qml` — and whichever registers first wins. In practice polkit-gnome starts first, so the shell's agent fails on every start with "An authentication agent already exists for the given subject" and its (themed, in-shell) prompt is never used. So off by itself where a user runs nixbook-shell. With another shell that has an agent of its own, set it to false.

### `customNixOSModules.niri.xrayOpaque`

- **Type:** `boolean`
- **Default:** `true`

Whether to build niri with niri-xray-opaque.patch: a window with xray blur says it is opaque (inside its rounded corners) when the workspace background colour is, as niri's own FIXMEs in xray.rs ask. Nothing on screen changes: those pixels already hid what is underneath (a window's opacity rule applies to its content, never to the blur behind it). But niri then: - stops re-rendering every window above a change it can't show: a video wallpaper on the Bottom layer (visible in the gaps, so always playing), desktop widgets under windows; - stops waking what is fully hidden behind such windows (no frame callbacks until it shows again); - draws the blur without blending (no read of what is underneath). niri is then built from source on the machine (no binary cache), on each nixpkgs niri update. On by default.

---

## printTools

### `customNixOSModules.printTools.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable printing and scanning support. Configures a full CUPS + SANE stack for local and network printers/scanners: - CUPS printing daemon (services.printing) - ipp-usb: IPP-over-USB daemon for driverless USB printer/scanner access - Avahi mDNS/DNS-SD (with nssmdns4) for auto-discovery of network printers - SANE scanner framework with the airscan backend for WiFi/IPP scanners - simple-scan: GTK scanning GUI cups-browsed is explicitly disabled: modern CUPS does driverless / IPP-Everywhere discovery natively via Avahi/DNS-SD, and browsed's legacy "implicitclass://" auto-queues silently drop jobs when they can't resolve a destination host. Add discovered driverless printers directly through the CUPS web UI (http://localhost:631) instead. Enable on machines that have a physical printer or scanner attached, or that need to discover network printers via mDNS.

---

## rgbLighting

### `customNixOSModules.rgbLighting.devices`

- **Type:** `attribute set of (submodule)`
- **Default:** `{}`

Lighting per device, keyed by the name `openrgb --list-devices` prints (or 3+ characters of it). Devices not listed are left as they are.

### `customNixOSModules.rgbLighting.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable RGB lighting control through OpenRGB: its server (so the `openrgb` window can change the lights live) and the settings of `devices`, applied at boot and at each switch. What the window changes lasts until the next boot or switch. The lights' state lives in the hardware: under another OS on the same machine (Windows) they keep what this set until that OS's own tool changes them.

---

## simracing

### `customNixOSModules.simracing.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable sim racing hardware support. This module provides comprehensive configuration for direct-drive wheelbases and sim racing peripherals, targeting Moza Racing (VID 346e) and Fanatec (VID 0eb7) hardware: - Moza & Fanatec udev rules for serial (Foxblat config), HID (FFB), USB, and input device access - Foxblat — Linux Moza configuration tool (fork of boxflat, Pit House alt) - Oversteer — generic steering wheel manager (rotation, FFB gain, autocenter, combine pedals, etc.); also supports Fanatec wheels - Joystick and FFB testing utilities (evtest, fftest, jstest) - USB autosuspend disabled for Moza/Fanatec devices to prevent drops - CDC ACM kernel module for Moza serial communication The kernel PIDFF (PID Force Feedback) driver handles all FFB for Moza, Fanatec, and other direct-drive wheelbases natively since kernel 6.15+. Used on: anya (gaming/streaming desktop), hanamichi (gaming desktop). Reference: https://github.com/JacKeTUs/universal-pidff Reference: https://github.com/giantorth/foxblat (fork of Lawstorant/boxflat)

---

## sunshine

### `customNixOSModules.sunshine.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable the Sunshine game-streaming / remote-desktop server. Sunshine is an open-source implementation of the NVIDIA GameStream protocol, compatible with Moonlight clients on any device. This module: - Runs sunshine as a user systemd service tied to the graphical session target (starts/stops with the desktop session, restarts on crash) - Wraps the sunshine binary with cap_sys_admin capability so it can capture the display and audio without running as root - The web UI is available at https://localhost:47990 after first launch to pair with Moonlight clients Used on: anya (gaming/streaming machine).

---

## sway

### `customNixOSModules.sway.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable the Sway i3-compatible tiling Wayland compositor. Sway is a drop-in Wayland replacement for the i3 X11 window manager, using the same configuration syntax and keyboard-driven workflow. This module uses the SwayFX fork (programs.sway.package = pkgs.swayfx) which adds visual effects (blur, rounded corners, shadows) on top of vanilla Sway while remaining fully compatible with standard sway configs. Used on: anya (primary). See also: homeManagerModules/sway/ for per-user compositor configuration.

---

## tailscale

### `customNixOSModules.tailscale.enable`

- **Type:** `boolean`
- **Default:** `true`

Whether to enable Tailscale VPN with exit node support and native nftables. Tailscale is a mesh VPN built on WireGuard. This module configures: - services.tailscale with useRoutingFeatures = "both" for full exit node and subnet router support - Native nftables backend via TS_DEBUG_FIREWALL_MODE=nftables to avoid iptables-compat translation layer issues - IP forwarding (IPv4 + IPv6) and loose reverse-path filtering for exit node traffic - Firewall: trusts the tailscale0 interface and allows the Tailscale UDP port through - tswitch (fzf-based TUI): interactive CLI tool to list and switch between Tailnets using `tailscale switch`, surfaced via fzf for fuzzy selection Enabled by default on all machines.

---

## tools

### `customNixOSModules.tools.enable`

- **Type:** `boolean`
- **Default:** `true`

Whether to enable the tools NixOS module. Provides system-level tooling and services: - Container runtime: Podman with Docker compatibility alias, DNS-enabled default network, weekly auto-prune, and OCI container backend - Kernel modules: netfilter (conntrack, ipvs) for container networking - System packages: openvpn, gnupg, yubikey tools (yubico-piv-tool, yubioath-flutter, yubikey-personalization), podman/podman-compose, wlsunset, cups-pk-helper, ginx, osupdate, efibootmgr, colmena, update-systemd-resolved, pinentry-qt, lsof - YubiKey: udev rules, yubikey-touch-detector, GnuPG agent with SSH support - FIDO2: libfido2 package and udev rules for SSH security keys (ed25519-sk/ecdsa-sk) - DualShock 4 controllers: udev rules (the kernel has the driver) - osupdate: shell script that applies the latest nixbook main branch via ginx + colmena apply-local (`--boot`: installed for the next boot only); the nixos-upgrade-manual and nixos-upgrade-boot units run it for the desktop shell - udev: game-devices rules, and uinput for the users (the uinput group, which every nixbook user is in, and the active seat), not every local account Note: User-level packages belong in homeManagerModules (devTools, cliTools, etc.).

---

## vmSupport

### `customNixOSModules.vmSupport.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable VirtIO paravirtual driver support in the initrd. Adds the following kernel modules to boot.initrd.availableKernelModules so the system can boot inside a QEMU/KVM or other virtio-based hypervisor: - virtio_pci — VirtIO PCI bus driver - virtio_blk — VirtIO block device (virtual disk) - virtio_scsi — VirtIO SCSI host controller - virtio_net — VirtIO network interface Enable this when building a VM image (e.g. via nixos-generators) or when testing the configuration with `test-iso` in QEMU. Not needed on bare-metal.

---

# Home Manager Modules (`customHomeManagerModules`)

## atuinConfig

### `customHomeManagerModules.atuinConfig.didactiklabs.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable Atuin shell history sync against the DidactikLabs server. Atuin replaces the standard shell history with a searchable, syncable SQLite database. The base atuin program is always enabled via commonShellConfig; this option additionally configures: - sync_address: https://atuin.didactik.labs (private DidactikLabs instance) - enter_accept: pressing Enter on a selected history item runs it immediately - sync.records: enables the newer record-based sync protocol Enable this on machines that belong to the DidactikLabs environment and where you want cross-machine shell history synchronisation. Requires the Atuin account to be set up via `atuin register` / `atuin login`.

---

## cliTools

### `customHomeManagerModules.cliTools.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable essential CLI utilities for day-to-day shell work. Installs lightweight, focused command-line tools: - jq — JSON processor / query language - yq-go — YAML/TOML/XML processor (jq-compatible syntax) - unzip — ZIP archive extraction - wget — HTTP/FTP file downloader - dig — DNS query tool (from bind-tools) - tree — Recursive directory listing This module is intentionally minimal: container-inspection tools (dive, skopeo) live in kubeTools, and richer shell integrations live in zshConfig / commonShellConfig.

---

## desktopApps

### `customHomeManagerModules.desktopApps.discord`

- **Type:** `one of "vesktop", "phoenix"`
- **Default:** `"vesktop"`

The Discord client: `vesktop` (Discord's own page with Vencord), or `phoenix` (Discord Phoenix, native, a fraction of the memory and CPU, in the shell's colours). Discord's terms allow neither, and an account was limited for using Phoenix: for who chooses it. nixbook-shell's agents read and write on Discord through Vesktop only.

### `customHomeManagerModules.desktopApps.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable a curated set of GUI desktop applications. Installs and configures: Documents / media viewers: - zathura — lightweight keyboard-driven PDF viewer - imv — minimal Wayland image viewer (set as default for images) - ente-desktop — Ente Photos (end-to-end encrypted photo library) Office: - libreoffice — office suite (Writer, Calc, Impress, Draw…) Learning: - anki — flashcards (with Review Heatmap; AnkiConnect and nixbook-shell's add-on where nixbook-shell runs) Communication & entertainment: - meru — Gmail as a desktop app (mailto: links; Gmail links from Zen open in it) - Discord — Vesktop (with Vencord), or Discord Phoenix: see `discord` - rusty-teams — native Microsoft Teams client (Linux; unofficial) - spotify — music streaming client Creation & recording: - obs-studio — screen/audio recording and streaming - pinta — simple Paint-like image editor Casting to a TV (Linux): - cast-to-tv — a file or link to the TV (mpv's C key): YouTube links to the TV's own YouTube app, the rest through go2tv - go2tv — DLNA smart TVs and Chromecasts (window and CLI) - gnome-network-displays — the screen over Miracast/Chromecast Display management: - wdisplays — Wayland display arrangement GUI (arandr equivalent) Browser: - firefox — set as default for http/https/text/html MIME types File management (filesConfig.nix, active when this is enabled): - dux-files — tabs, split panes, archives, network shares, previews; also the open and save dialogs of other apps (nixosModules/files.nix) - gparted, ntfs3g Media playback (mpvConfig.nix, active when this is enabled): - mpv with thumbfast, mpris, and modernx scripts - yt-dlp (YouTube/media downloader) - ytui (YouTube TUI), jtui (JSON viewer TUI)

### `customHomeManagerModules.desktopApps.mpvUpscaleQuality`

- **Type:** `one of "fast", "hq"`
- **Default:** `"fast"`

Which networks mpv's picture modes (modernx's HD menu, Ctrl+1…5) load: `fast` (Anime4K's M and S, FSRCNNX 8-0-4-1; for integrated GPUs such as a Radeon 680M) or `hq` (Anime4K's VL and M, FSRCNNX 16-0-4-1; for a dedicated GPU).

---

## desktopEntriesConfig

### `customHomeManagerModules.desktopEntriesConfig.enable`

- **Type:** `boolean`
- **Default:** `true`

Whether to hide desktop launcher entries for non-user-facing utilities, settings tools, background daemons and duplicate launchers (e.g. kvantummanager, fcitx5 daemon/helpers/config GUIs, KDE Connect daemon entries, geoclue demos, pinentry, nm-connection-editor, xdg portals, khal, umpv, imv-dir, kbd-layout-viewer, quickshell, nixos-manual). Implemented via hiPrio desktop-item packages with NoDisplay=true that shadow the originals in the user profile. System-wide qt5ct/qt6ct are hidden separately in lib/userConfig.nix.

---

## devTools

### `customHomeManagerModules.devTools.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable a curated set of development and DevOps tools. Installs: Language runtimes: - python3 Build / Nix tooling: - gnumake, devenv, nix-eval-jobs, nixos-generators Infrastructure-as-Code / deployment: - terraform - google-cloud-sdk (with gke-gcloud-auth-plugin for GKE access) Code generation / API: - cobra-cli — Go CLI framework scaffolding - openapi-generator-cli — OpenAPI client/server generator - templ — Go HTML templating compiler - bruno / bruno-cli — open-source API client (Postman alternative) AI assistants: - antigravity-cli (`agy`) — Google's agent CLI (successor of gemini-cli, which nixpkgs is removing) - claude-code — Anthropic Claude Code CLI Developer utilities: - devbox — portable development environments via Nix - go-task — Makefile alternative (Taskfile) - runme — runnable Markdown notebooks - npins — Nix dependency pinning tool - openchoreo-cli — OpenChoreo internal developer platform CLI (occ) - opencode-manager (`ocm`) — k9s-style TUI to manage isolated OpenCode workspaces in containers; seeds the built-in module catalogue into ~/.config/opencode-manager/modules on activation Telemetry: sets CHECKPOINT_DISABLE (HashiCorp version/usage pings from terraform) and DO_NOT_TRACK (honoured by devbox, runme and other CLIs).

---

## fastfetchConfig

### `customHomeManagerModules.fastfetchConfig.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable Fastfetch system information display. Fastfetch is a neofetch-style system info tool written in C, significantly faster and more accurate than neofetch. This configuration: - Deploys a custom ~/.config/fastfetch/config.jsonc with a boxed layout: ┏━━━━━━━━━━━━━━━━┓ OS, Kernel, Packages, WM, Terminal, Shell ┣━━━━━━━━━━━━━━━━┫ Host, CPU, GPU, Memory, Disk ┗━━━━━━━━━━━━━━━━┛ - Deploys a custom ASCII-art NixOS snowflake logo to ~/.config/fastfetch/logo - Installs fastfetch and imagemagick (for image logo rendering) - Adds shell aliases: `fastfetch` (prepends a blank line) and `neofetch` → `fastfetch` (drop-in replacement)

---

## fcitx5Config

### `customHomeManagerModules.fcitx5Config.addons`

- **Type:** `list of package`
- **Default:** `[ pkgs.fcitx5-mozc pkgs.fcitx5-gtk ]`

Fcitx5 addon packages to install (IME engines and integrations). Defaults to the Japanese Mozc engine plus GTK integration.

### `customHomeManagerModules.fcitx5Config.defaultIM`

- **Type:** `string`
- **Default:** `"keyboard-us"`

Name of the input method activated by default (should be one of the entries in `inputMethods`).

### `customHomeManagerModules.fcitx5Config.defaultLayout`

- **Type:** `string`
- **Default:** `"us"`

XKB layout used as the group's default layout.

### `customHomeManagerModules.fcitx5Config.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable Fcitx5 input method framework. Fcitx5 is a modern input method framework for CJK (Chinese, Japanese, Korean), Vietnamese and other complex scripts on Linux. This configuration: - Input method type: fcitx5 with Wayland frontend - Addons and input methods are configurable via the `addons`, `inputMethods`, `defaultLayout` and `defaultIM` options below. Environment variables set: - QT_IM_MODULE=fcitx — Qt application input method - XMODIFIERS=@im=fcitx — X11 input method (for XWayland apps) - INPUT_METHOD=fcitx — generic fallback Switch input methods at runtime with Ctrl+Space. The trigger key cycles forward through all input methods in the group (not just the last two), via globalOptions.Hotkey.EnumerateWithTriggerKeys. Used on: totoro, nishinoya (Japanese), hanamichi (German + Vietnamese).

### `customHomeManagerModules.fcitx5Config.inputMethods`

- **Type:** `list of string`
- **Default:** `["keyboard-us","mozc"]`

Ordered list of fcitx5 input-method engine names making up the "Default" input group. The first entry is used as the active default. Common values: - "keyboard-us" US/English XKB layout - "keyboard-de" German XKB layout - "keyboard-fr" French XKB layout - "mozc" Japanese - "unikey" Vietnamese (Telex/VNI)

### `customHomeManagerModules.fcitx5Config.lotus`

- **Type:** `boolean`
- **Default:** `false`

Whether to add the Fcitx5 Lotus Vietnamese input method addon. When enabled, the Lotus addon is appended to `addons`; add "lotus" to `inputMethods` to put it in the switch cycle. IMPORTANT: Lotus also needs system-level support (a uinput server, udev rule and per-user service). Enable the matching NixOS module on the host: customNixOSModules.fcitx5-lotus = { enable = true; users = [ "<username>" ]; }; https://github.com/LotusInputMethod/fcitx5-lotus

### `customHomeManagerModules.fcitx5Config.schnelleUmlaute`

- **Type:** `boolean`
- **Default:** `false`

Whether to install the "Schnelle Umlaute" fcitx5 addon, which types umlauts and eszett with a hold-letter + Space gesture, Telex-style: hold a + Space → ä hold o + Space → ö hold u + Space → ü hold s + Space → ß (Shift+letter + Space → uppercase Ä/Ö/Ü) Releasing the key without Space types the normal letter, so ordinary typing is unaffected. Mappings/leader keys can be tweaked with the bundled `schnelle-umlaute-editor` GUI. https://github.com/Maik-0000FF/schnelle-umlaute

---

## fontConfig

### `customHomeManagerModules.fontConfig.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable font installation and fontconfig defaults. Installs a curated set of fonts and sets system-wide defaults: Default font families (fontconfig): - Monospace: Roboto Mono - Sans-serif: Roboto - Serif: Roboto Serif - Emoji: Noto Color Emoji Nerd Fonts (patched with icons for terminal use): - FiraCode Nerd Font - JetBrains Mono Nerd Font Regular fonts: - Inter — clean sans-serif UI font - Roboto / Roboto Mono / Roboto Serif — primary font family - Material Design Icons — icon font used by shell widgets - Font Awesome — icon font used by various bars and prompts Enables fonts.fontconfig so the user-level fontconfig cache is managed by Home Manager.

---

## foxblatConfig

### `customHomeManagerModules.foxblatConfig.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable Foxblat presets for Moza Racing wheelbases. Foxblat is a fork of Boxflat — the Linux configuration tool for Moza Racing hardware (alternative to Pit House). This module places game-specific FFB presets into ~/.config/foxblat/presets/ tuned for the Moza R9 (9 Nm): - r9-acc.yml — Assetto Corsa Competizione (transparent FFB, 15% damper, 25% friction for anti-oscillation on direct-drive) - r9-ac.yml — Assetto Corsa 1 (25% damper, 25% friction) - r9-cyberpunk2077.yml — Cyberpunk 2077 with cp2077-wheel-mod-moza (720°, mod-generated FFB at 250 Hz; spring/damper pass-through at 100%) All presets include pedal sections with game-appropriate response curves. All values are stored in raw wire format (what is sent to the hardware), not UI percentages. Key conversions: - ffb-strength, damper, friction, inertia, speed: wire = UI% * 10 - natural-inertia: 1:1 (factory default KS/GS = 1100) - set-*-gain: wire = UI% * 2.55 - equalizers: 1:1, neutral = 100 Requires customNixOSModules.simracing.enable = true on the machine. Used on: anya.

---

## gitConfig

### `customHomeManagerModules.gitConfig.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable Git configuration and related tooling. Configures: Core git (programs.git): - gitFull package with LFS enabled - GPG signing available but off by default (signByDefault = false) - pull.rebase = true, push.autoSetupRemote = true - defaultBranch = "main", remote.prune = true - .vscode and .direnv added to global ignores - Aliases: lg (graph log), d (diff), s (status), sw/swcr (switch), save (add+commit), undo (reset HEAD~1), lazy (add+commit+push), pushmr (branch+commit+push MR), purge (delete merged branches) Difftastic (programs.difftastic): - Structural diff tool that understands syntax, used as git's diff driver GitHub CLI (programs.gh): - Extensions: gh-eco, gh-notify, gh-poi, gh-f gh-dash (programs.gh-dash): - TUI GitHub dashboard with pre-configured PR/issue sections: DidactikLabs org PRs, My PRs, Needs Review, Participating Extra packages: - tig — ncurses git history browser - git-extras — collection of git utility scripts - difftastic — also available as a standalone binary

---

## gojiConfig

### `customHomeManagerModules.gojiConfig.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable Goji conventional-commit tooling with AI assistance. Goji is a TUI/CLI tool for writing Conventional Commits with emoji. This module installs two tools: goji — interactive commit helper that prompts for type, scope, and subject, then formats the message as: <emoji> <type>(<scope>): <subject> Supported types: feat, fix, docs, refactor, chore, test, hotfix, deprecate, perf, wip, package (configured via ~/.goji.json) goji-ai — AI-powered wrapper that: 1. Runs `git diff --cached` to collect staged changes 2. Sends the diff to opencode (must be installed + authenticated) 3. Parses the JSON response to extract type/scope/subject 4. Invokes goji with the generated values Supports -t/--type, -s/--scope, -a/--add, --amend flags Requires opencode to be configured (opencodeConfig.enable = true) Also installs Zsh completion for goji (installed by the goji package, loaded via fpath). Shell aliases (from commonShellConfig): gfix, gfeat, gchore. Used on: totoro, nishinoya.

---

## gtkConfig

### `customHomeManagerModules.gtkConfig.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable GTK appearance and theming configuration. Configures a consistent dark GTK theme across GTK2, GTK3, and GTK4: - Icon theme: Papirus-Dark - Cursor theme: Numix-Cursor (size 10) - Prefer dark theme flag set for all GTK versions - Font rendering: antialias + light hinting, RGB subpixel - Toolbar: BOTH_HORIZ style, LARGE_TOOLBAR icon size - GTK modules: gail and atk-bridge (accessibility) Installed theme packages: - numix-gtk-theme — Numix GTK2/3 theme - papirus-icon-theme — Papirus SVG icon set - material-design-icons — Material Design icon font - numix-icon-theme-square — Square variant of Numix icons - numix-cursor-theme — Numix cursor set - dconf — GNOME settings daemon CLI Note: Stylix (stylixConfig) overrides some GTK colours at the system level; this module controls layout/UX preferences that Stylix does not manage.

---

## kittyConfig

### `customHomeManagerModules.kittyConfig.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable Kitty terminal emulator configuration. Kitty is a GPU-accelerated terminal emulator with tiling support. Configures: Appearance & behaviour: - Roboto Mono 10pt font, copy-on-select, no OS window close prompt - Cursor blink interval 0.5s, cursor trail effect with smooth decay - Bottom powerline tab bar (shown even for a single tab) - Splits layout only (kitty's built-in window splitting, no tmux needed) Keybindings: - Ctrl+Shift+S / Ctrl+Shift+Enter — vertical / horizontal split - Ctrl+Shift+W — close tab; Ctrl+Shift+←/→ — previous/next tab - Alt+←/→/↑/↓ — navigate between splits - Shift+←/→/↑/↓ — move/reorder splits Compositor integration (spawn kitty on Mod+Return; one process for these terminals, started with the session so that they open at once): - Niri: Mod+Return bind - Sway: terminal = kitty, Mod4+Return keybind Shell integration: - Zsh integration enabled inside kitty - `ssh` aliased to TERM=xterm-256color inside kitty (fixes remote terms) - `sshs` alias uses kitty+kitten ssh for seamless remote kitty sessions VSCode integration: - Sets kitty as the external terminal (terminal.external.linuxExec)

---

## kubeConfig

### `customHomeManagerModules.kubeConfig.bealv.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to deploy the Bealv OIDC kubeconfigs (prod + non-prod). Copies two kubeconfigs to ~/.kube/configs/bealv/: - oidc@bealv.kubeconfig (non-production cluster) - oidc@bealvprod.kubeconfig (production cluster)

### `customHomeManagerModules.kubeConfig.didactiklabs.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to deploy the DidactikLabs OIDC kubeconfig. Copies assets/kubeconfigs/oidc-didactiklabs.kubeconfig to ~/.kube/configs/didactiklabs/oidc@didactiklabs.kubeconfig so kubeswitch can discover it automatically.

### `customHomeManagerModules.kubeConfig.logicmg.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to deploy the LogicMG OIDC kubeconfig. Copies assets/kubeconfigs/oidc-logicmg.kubeconfig to ~/.kube/configs/logicmg/oidc@logicmg.kubeconfig. Used on: nishinoya (aamoyel's machine).

### `customHomeManagerModules.kubeConfig.rpcu.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to deploy the RPCU (Zitadel OIDC) mgmt kubeconfig. Copies assets/kubeconfigs/oidc-mgmt-rpcu.kubeconfig to ~/.kube/configs/rpcu/oidc@mgmt.kubeconfig so kubeswitch can discover it automatically.

---

## kubeTools

### `customHomeManagerModules.kubeTools.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable the full Kubernetes toolchain. Installs a comprehensive set of Kubernetes CLI tools and utilities: Core: - kubectl — Kubernetes CLI - kubernetes-helm — Helm package manager - k9s — TUI cluster dashboard (config in k9sConfig.nix) - kubeswitch — multi-kubeconfig context switcher (kswitch alias) - kubelogin-oidc — OIDC authentication plugin for kubectl - kustomize — Kubernetes overlay management Inspection & debugging: - kubectl-neat — strip noisy fields from kubectl YAML output - kubectl-view-secret — base64-decode secrets in-place - kubectl-explore — interactive resource browser - skopeo — inspect/copy container images without pulling - dive — explore container image layers - netfetch — network debugging tool - kubevirt — virtctl for KubeVirt VMs (SSH, console) - fluxcd — Flux GitOps CLI (flux) Custom packages: - kl — opinionated multi-pod log viewer - songbird — custom cluster management utility - pvmigrate — Proxmox VM migration tool - crd-wizard — CRD visualisation dashboard (Shift-E in k9s) - kratix-cli — CLI to build Kratix Promises (kratix) - sofka — Kubernetes TUI reimagined in Rust (ki alias) - sou — container image analysis wrapper Others: - kubebuilder — Kubernetes controller scaffolding - kind — local Kubernetes clusters via Docker - paralus-cli — Paralus zero-trust access CLI Also sets: - k=kubectl shell alias - ki=sofka shell alias - pctl=cli shell alias - kubectl and songbird Zsh completions See also: kubeConfig.* options for OIDC kubeconfig file deployment, and k9sConfig.nix for k9s settings and plugins.

---

## kubeswitchConfig

### `customHomeManagerModules.kubeswitchConfig.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable kubeswitch context-switcher configuration. kubeswitch (exposed as the `kswitch` command) is a terminal UI and CLI for switching between multiple kubeconfigs / contexts stored across many files. This replaces the traditional KUBECONFIG env-var juggling. Configuration: - commandName: kswitch (aliased as `ks` in the shell) - Zsh integration enabled (shell function injection) - Store: filesystem, scanning ~/.kube/configs/** for files matching _._ (picks up all kubeconfigs deployed by the kubeConfig.*.enable options) - Kind: SwitchConfig v1alpha1 Requires kubeTools.enable = true to have the kubeswitch binary available. Used on: totoro, nishinoya.

---

## macosInputSources

### `customHomeManagerModules.macosInputSources.ctrlSpace`

- **Type:** `boolean`
- **Default:** `true`

Control+Space selects the next input source (through every one, as fcitx5's trigger key), Control+Shift+Space the previous one: macOS's own shortcuts (Keyboard Shortcuts > Input Sources), rebound. Off: macOS's defaults (Control+Space the previous, Control+Option+Space the next).

### `customHomeManagerModules.macosInputSources.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable input sources on macOS (Japanese, Ctrl+Space to switch), fcitx5Config's counterpart.

### `customHomeManagerModules.macosInputSources.extra`

- **Type:** `list of string`
- **Default:** `[]`

More input sources to turn on, by id. `macos-input-sources list` on the Mac prints every installed one with its id.

### `customHomeManagerModules.macosInputSources.japanese`

- **Type:** `boolean`
- **Default:** `true`

macOS's Japanese input method, Romaji typing, in Hiragana mode (what fcitx5's Mozc is on Linux): type in romaji, Space converts, Return commits. Its preferences (live conversion, punctuation…) are in System Settings > Keyboard > Input Sources > Japanese.

---

## macosShellKeys

### `customHomeManagerModules.macosShellKeys.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable the Linux desktop's shell keys on macOS (wallpaper picker, power menu, Notification Centre, screenshots).

### `customHomeManagerModules.macosShellKeys.screenshotDir`

- **Type:** `string`
- **Default:** `"~/Pictures/Screenshots"`

Where Print (F13) saves a region screenshot (also put in the clipboard).

### `customHomeManagerModules.macosShellKeys.wallpaperDirs`

- **Type:** `list of string`
- **Default:** `["~/Pictures/Wallpapers"]`

Folders the wallpaper picker (Option+W) lists, searched recursively.

---

## moonlightCompanion

### `customHomeManagerModules.moonlightCompanion.discordActivity`

- **Type:** `boolean`
- **Default:** `true`

Show the Steam game the host runs as this desktop's Discord activity (Discord only detects local processes). The game is found in Discord's public list of known games (by Steam id, then by name; kept a week in `~/.cache/moonlight-companion`) and announced on Discord's local rich-presence socket (Vesktop: its arRPC setting must be on). A game Steam doesn't run, or one Discord doesn't know, shows nothing.

### `customHomeManagerModules.moonlightCompanion.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to follow the games watched here through Moonlight: the `moonlight-companion` user service reads what the streaming machine says (`customNixOSModules.moonlightCompanion` there) and acts on it here. The link is Sunshine's own: while Moonlight runs and a paired host is streaming, the service fetches that host's Desktop cover picture on Sunshine's port, with Moonlight's own pairing (read from Moonlight's settings file, the host checked against the certificate kept at the pairing), and reads the text lines after the picture's end. No ssh, no other port, nothing to configure: hosts are the ones paired in Moonlight. Used on: totoro (games on anya).

### `customHomeManagerModules.moonlightCompanion.gameRadio`

- **Type:** `boolean`
- **Default:** `false`

Be the companion program of the Cyberpunk 2077 mod Music Radio (Nexus 38098) for the game on the host: while its "Music" station is on, the YouTube Music panel's player (nixbook-shell's Dux Music) gets the acoustics the game asks for (in the car, beside it, tunnels, clubs...), as a filter chain whose values glide from one place's sound to the next, and the station's play / pause / next / previous run on it. The music is played here and mixed with the stream's sound; the game's now-playing card stays empty (the link goes one way). Needs nixbook-shell.

---

## niriConfig

### `customHomeManagerModules.niriConfig.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable per-user Niri compositor configuration. Manages the full Niri scrollable-tiling user environment via Home Manager: - niriConfig.nix: programs.niri.settings — keybindings, window rules, output/monitor configuration (via kanshi-style prefer-output rules), input device settings, animations, environment variables, spawn-at-startup commands, and workspace configuration Niri arranges windows in an infinite horizontal scrollable strip. Key concepts: columns (vertical stacks), workspaces (virtual desktops), and outputs (physical monitors). Requires the system-level nixosModules/niri.nix to be enabled (customNixOSModules.niri.enable = true). Used on: totoro (primary), nishinoya (primary).

### `customHomeManagerModules.niriConfig.keepPlace.apps`

- **Type:** `attribute set of (submodule)`
- **Default:** `{"com.moonlight_stream.Moonlight":{},"vesktop":{"titles":["Discord( \\\|\|$)"]}}`

Apps (by app id) whose window niri should give its place back when the app closes it and opens a new one. niri opens every new window at the default width, beside whatever has focus, on the focused workspace: Moonlight hides its window while a game streams and opens a stream window, then the reverse when the game ends, and Vesktop restarts itself (updates, the Electron bridge) through a splash. The `niri-keep-place` user service follows niri's event stream: a new window of one of these apps (whose title matches `titles`, when set) opening while another of the app is open, or closed less than 30 s ago, goes to that window's workspace, floating or tiled like it, its size, and its column (when it has the focus: niri only moves the focused column) or floating position. Nothing is kept longer: an app launched later opens like any other window. `{ }` turns the service off.

---

## nixbookShellConfig

### `customHomeManagerModules.nixbookShellConfig.duxMusic.enable`

- **Type:** `boolean`
- **Default:** `true`

Installs Dux Music (`customPkgs.dux-music`), a player for local files and YouTube Music: what the right panel's music page, Mod+M and DAI play with. Without it nothing plays there.

### `customHomeManagerModules.nixbookShellConfig.electronAccessibility`

- **Type:** `boolean`
- **Default:** `true`

Whether the Chromium/Electron apps nixbook installs (Vesktop with desktopApps; the profiles wrap their own Slack and YouTube Music) start with their accessibility tree on (`--force-renderer-accessibility`, lib/electronA11y.nix), so the desktop agents read and act on them through the app itself (desktop-mcp's ui_read/ui_act), in any window and on any workspace, without the pointer. The session's ACCESSIBILITY_ENABLED alone leaves their pages empty. It costs those apps some CPU and memory. Only where nixbook-shell is enabled.

### `customHomeManagerModules.nixbookShellConfig.electronBridge.apps`

- **Type:** `attribute set of string matching the pattern [a-z0-9][a-z0-9-]{0,31}`
- **Default:** `{"actual-budget":"actual","meru":"gmail","pear-desktop":"youtube-music","vesktop":"discord"}`

The apps bridged, by the name of the binary nixbook wraps → the name agents know the app by (its target in `page_list`; `discord` has its own operations). Only the ones a machine installs through lib/electronA11y.nix are started so. Not Slack: since 4.53 it refuses to start with a remote-debugging flag on its own profile (its protection against programs reading your session).

### `customHomeManagerModules.nixbookShellConfig.electronBridge.enable`

- **Type:** `boolean`
- **Default:** `true`

Whether the Electron apps of `apps` that nixbook wraps (Vesktop with desktopApps; the profiles' own, e.g. YouTube Music, Actual Budget and Meru) start through nixbook-shell's bridge (`nixbook-electron-app`, lib/electronA11y.nix): the app's DevTools protocol on a private pipe only the launcher holds, behind a socket only you can reach, so the desktop agents read and use its pages like Zen's tabs (desktop-mcp's `page_*` tools; Discord also through its own client, the `discord` tool: find, read, send, react), without the mouse or keyboard, its window in the background. Password managers are never bridged. Agents sending or reacting are always asked first. Automating your own account may break the app's terms (Discord's and Slack's forbid self-bots). An app started without the bridge (already running when this is first deployed, or started some other way) is caught by the `nixbook-electron-watch` user service: started less than 60 s ago, it is restarted through the bridge silently; otherwise you get a notification with "Restart with bridge" — an app in use or in a call is never closed on its own.

### `customHomeManagerModules.nixbookShellConfig.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable nixbook-shell, nixbook's Quickshell (QML) desktop shell (`programs.nixbook-shell`, packaged in nixbook-shell/), with the settings shared by every nixbook machine (nixbookShellConfig/settings.nix, as defaults a profile's `nixbookShellConfig.settings` override key by key). The shell runs as the `nixbook-shell` user service, bound to `graphical-session.target`. Works under niri and Hyprland; under niri every panel is driven through `nixbook-shell ipc call <target> <function>` keybinds (homeManagerModules/niri/niriConfig.nix, KEYBINDS.md).

### `customHomeManagerModules.nixbookShellConfig.jellyfinMcp.enable`

- **Type:** `boolean`
- **Default:** `true`

Whether to offer the nixbook-shell AI chat (DAI in the chat window and its speech bubble) the user's Jellyfin library through `customPkgs.jellyfin-mcp`: search, details, continue watching, next up, what plays where; play and control it in this computer's jellyfin-mpv-shim (`player.enable`, its only player), mark watched, favourites, playlists. Also the bubble's instant "play <title> season N episode M" (no model). Off in the chat until set up in Settings > Assistant > Apps it can use (the server, then a sign-in with your own Jellyfin account — no admin needed — or an admin's API key; or the `ai.jellyfin` settings).

### `customHomeManagerModules.nixbookShellConfig.jellyfinMcp.player.enable`

- **Type:** `null or boolean`
- **Default:** `null`

Whether this computer is a Jellyfin player: jellyfin-mpv-shim as the `jellyfin-mpv-shim` user service, playing in your own mpv (a maximized window, your mpv config), castable from Jellyfin's apps, and the only place jellyfin-mcp plays. It saves progress, marks watched and plays the next episode itself. It starts once signed in, from Settings > Assistant > Apps it can use ("Connect the player").

### `customHomeManagerModules.nixbookShellConfig.jellyfinMcp.player.maxBitrateMbps`

- **Type:** `null or (positive integer, meaning >0)`
- **Default:** `null`

Renamed: `nixbookShellConfig.settings.ai.jellyfin.maxBitrateMbps` (0: no limit).

### `customHomeManagerModules.nixbookShellConfig.linkedinMcp.enable`

- **Type:** `boolean`
- **Default:** `true`

Whether to offer the nixbook-shell AI chat (DAI in the chat window, and nothing else: not your own Claude Code or other agents) LinkedIn, through [linkedin-mcp-server](https://github.com/stickerdaniel/linkedin-mcp-server) (`customPkgs.linkedin-mcp-server`): profiles, people and company search, messages, jobs, the feed, on your own account in a browser session of its own (`~/.linkedin-mcp`, signed in from Settings > Assistant or `mcp-server-linkedin --login`). Installed, but off in the chat until you turn it on in Settings > Assistant > Apps it can use. LinkedIn's terms forbid automated access and it may restrict accounts using it. Pulls in Chromium: `false` leaves it out entirely.

### `customHomeManagerModules.nixbookShellConfig.paperlessMcp.enable`

- **Type:** `boolean`
- **Default:** `true`

Whether to install `customPkgs.paperless-mcp` for nixbook-shell's AI chat (DAI): the user's self-hosted [Paperless-ngx](https://docs.paperless-ngx.com) (3.5 or newer), their documents found, read, filed, tagged and downloaded, with the API key kept in the keyring. It isn't used until it is turned on in Settings > Apps & accounts > Paperless (the shell setting `paperless.enable`), with its address and an API key.

### `customHomeManagerModules.nixbookShellConfig.seerrMcp.enable`

- **Type:** `null or boolean`
- **Default:** `null`

Whether to offer the nixbook-shell AI chat (DAI in the chat window and its speech bubble) the user's Seerr (Overseerr / Jellyseerr) through `customPkgs.seerr-mcp`: search films and series and see what is available or on its way, request them (a film, a series' seasons), follow, cancel, approve or decline requests, trending and upcoming. Off in the chat until set up in Settings > Assistant > Apps it can use: the server, then your own login (sign in to Seerr in Zen, Firefox or Chrome as usual, OpenID Connect included, and Settings takes only Seerr's session cookie into the keyring: DAI acts as you, no admin key), or an admin's API key with who requests go out as (`ai.seerr`).

### `customHomeManagerModules.nixbookShellConfig.selfImprove.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable the desktop agent fixing nixbook itself on this machine (programs.nixbook-shell.selfImprove.enable): fixes and polish, and apart the features asked for (never merged on their own), as pull requests made with a GitHub token set in Settings > Self-improvement. Only machines whose profile turns it on have it.

### `customHomeManagerModules.nixbookShellConfig.settings`

- **Type:** `submodule`
- **Default:** `*none*`

Alias of {option}`programs.nixbook-shell.settings`.

### `customHomeManagerModules.nixbookShellConfig.sparkyFitnessMcp.enable`

- **Type:** `boolean`
- **Default:** `true`

Whether to install `customPkgs.sparkyfitness-mcp` for nixbook-shell: the user's self-hosted [SparkyFitness](https://github.com/CodeWithCJ/SparkyFitness) (calories, macros, workouts, water, weight…) as the Activity and Nutrition desktop widgets and as tools for the AI chat (every tool of the server's own MCP endpoint, relayed with the API key kept in the keyring). Nothing is used until it is turned on in Settings > Apps & accounts > SparkyFitness (the shell setting `sparkyFitness.enable`), with the server's address and an API key (SparkyFitness: Settings > API keys).

### `customHomeManagerModules.nixbookShellConfig.travelMcp.enable`

- **Type:** `boolean`
- **Default:** `true`

Whether to install `customPkgs.travel-mcp` for nixbook-shell's AI chat (DAI): the user's self-hosted [Dawarich](https://github.com/Freika/dawarich) (location history) and [AirTrail](https://github.com/johanohly/AirTrail) (flight log), read, added to, corrected and deleted from, with the API keys kept in the keyring. Neither is used until it is turned on in Settings > Apps & accounts (the shell settings `dawarich.enable` and `airtrail.enable`), with its address and an API key.

### `customHomeManagerModules.nixbookShellConfig.zenAgent.enable`

- **Type:** `boolean`
- **Default:** `true`

Whether the desktop agents can use Zen through the page itself (nixbook-desktop-mcp's `page_*` tools: tabs, reading pages, clicking, typing, forms), without the mouse or keyboard, in background tabs and other workspaces, while you keep working. With `zenBrowserConfig`: force-installs nixbook-shell's Zen extension (unsigned: `xpinstall.signatures.required` is turned off in the profile) and its native messaging host. Private windows, password fields, the Banking container and password manager / payment sites are off limits (desktop-mcp's `browser` settings).

---

## nixvimConfig

### `customHomeManagerModules.nixvimConfig.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable NixVim — a fully declarative Neovim configuration. NixVim manages Neovim and all its plugins through the Nix module system, ensuring reproducibility. This configuration sets up a complete IDE-like environment: Core settings (options.nix): - Space as leader/localleader key - System clipboard via wl-copy (Wayland) - Relative + absolute line numbers, scrolloff=8, cursorline/column - Undo history persistence, incremental search, smart case - 4-space tabs with auto-indent, no swap file - Disabled providers: ruby, perl, python2 Plugins (plugins/): LSP & completion: lsp (gopls, nil, ts-ls, pylsp, lua-ls…), cmp (nvim-cmp with LSP/buffer/path sources), none-ls (formatters/linters) Navigation: telescope (fuzzy finder), neo-tree (file explorer), trouble (diagnostics list) Editing: comment, mini (surround, pairs, etc.), git-conflict, trim, vim-better-whitespace UI: barbar (tabline), lualine (statusline), noice (cmdline/messages UI), notify, snacks, smear-cursor, neoscroll, colorizer, markdown-preview, floaterm, startify Extras: neocord (Discord Rich Presence), treesitter (syntax highlighting), opencode (AI coding assistant integration), 99 (custom utility plugin) French spell-check files (fr.utf-8 + fr.latin1) are pre-fetched and deployed to ~/.config/nvim/spell/. Keybindings: <leader>a (code action), Shift-H/L (prev/next buffer), Ctrl-L (clear highlight), Ctrl-Shift-arrows (resize splits). vi/vim aliases enabled, set as default editor.

---

## ocmConfig

### `customHomeManagerModules.ocmConfig.agentInstructions`

- **Type:** `null or strings concatenated with "\n"`
- **Default:** `"# Workspace guidelines  These apply to every project in this workspace unless the project's own instructions say otherwise.  ## Environment  - Prefer devenv. If the project has a `devenv.nix`, run commands through it (`devenv shell -- <cmd>`, `devenv test`, `devenv tasks run <task>`) instead of whatever happens to be on PATH. - If a project has no devenv setup and needs toolchains or services, propose adding a `devenv.nix` (`devenv init`) rather than installing them globally. - For a one-off tool, use `nix shell nixpkgs#<pkg> -c <cmd>`or`nix run nixpkgs#<pkg>`instead of`apt`, `pip install --user`, `npm -g`or`curl \| sh`.  ## Working style  - Read the project's README, AGENTS.md/CLAUDE.md and existing code before changing it; match its conventions. - Run the project's tests, linters and formatters after a change, and report failures honestly. - Do not commit or push unless asked."`

Instructions shared by every agent in every workspace. Written to `~/.config/opencode-manager/opencode/AGENTS.md`, which ocm syncs one way into each workspace as the global OpenCode `AGENTS.md` (`/home/debian/.config/opencode/AGENTS.md`). It is copied as a regular file by an activation step, not linked: ocm refuses symlinks in the shared tree and then fails the whole sync. Manual edits to that file are overwritten on the next activation. `null` leaves the file alone so it can be managed by hand.

### `customHomeManagerModules.ocmConfig.baseImage.commands`

- **Type:** `list of string`
- **Default:** `[]`

Extra shell commands run while the workspace base image is built, after `baseImage.packages` is installed. They are joined with `&&` and executed as a single build step as root, so a non-zero exit aborts the build. This module's own `nix`/`devenv` steps (see `nix.*`) run first; these are appended after them.

### `customHomeManagerModules.ocmConfig.baseImage.name`

- **Type:** `string`
- **Default:** `"docker.io/mroger78/ocm-base:latest"`

Base image workspace containers are built from. Defaults to the published prebuilt `ocm-base`, which already ships `npx`, `uvx`, `git`, `ripgrep`, `jq`, `opencode`, `claude` and the manager scripts, so it is pulled rather than built. Extra `packages` and `commands` add a thin local overlay on top of it.

### `customHomeManagerModules.ocmConfig.baseImage.packages`

- **Type:** `list of string`
- **Default:** `[]`

Extra apt packages installed into the workspace base image, on top of anything the module adds itself (see `nix.enable`).

### `customHomeManagerModules.ocmConfig.claudeCode.importAgentInstructions`

- **Type:** `boolean`
- **Default:** `true`

Whether Claude Code in the workspaces also reads the shared `AGENTS.md`. ocm only shares configuration with OpenCode; Claude Code keeps its own per-workspace `home/.claude/`. This bakes a managed `/etc/claude-code/CLAUDE.md` into the base image containing a single import of the synced `AGENTS.md`, so both agents follow the same file, and editing it needs no image rebuild.

### `customHomeManagerModules.ocmConfig.desktopMemory.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to install the `tools/desktop-memory` ocm module, which gives a workspace read-only, live access to nixbook-shell's desktop memory: the notes the desktop agents write (app shortcuts, where settings are, `run_steps` recipes), the app aliases they learned and the usage counts. Installing it only makes it available: add it per workspace from the module editor. It pairs with `hostDisplay`, for workspace agents that work on the host desktop. `nixbook-desktop-mcp` rewrites `desktopMemory.source` by rename, in a directory that also holds the window layouts and the agents' audit log, so neither the file nor its directory is mounted. A `ocm-desktop-memory` user path unit copies the file, whenever it changes, into `$XDG_STATE_HOME/ocm-desktop-memory/` (0700, the copy renamed into place, without the `lastFailedLaunch` scratch entry), and the module's `mounts` bind that directory read-only onto `~/.local/share/host-desktop-memory` (optional: skipped until the first copy exists). Workspaces cannot add or change notes. The container `install` adds `host-memory [WORDS...] [--json]` and a marked `~/.claude/CLAUDE.md` block that tells Claude Code where the memory is, and that it holds hints written by agents, not the user's instructions; `uninstall` removes both.

### `customHomeManagerModules.ocmConfig.desktopMemory.source`

- **Type:** `string`
- **Default:** `"/home/docs/.local/state/nixbook-shell/desktop-memory.json"`

Desktop memory file `nixbook-desktop-mcp` writes.

### `customHomeManagerModules.ocmConfig.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable the opencode-manager (`ocm`) configuration. Writes `~/.config/opencode-manager/config.yaml` declaratively with: - `runtime` (podman by default — Podman is installed system-wide by `customNixOSModules.tools`, with the docker compatibility CLI) - the `baseImage` block that every workspace container is built from (see https://mickael-roger.github.io/opencode-manager/configuration/#base-image) The config file is a symlink into the Nix store, so `ocm config edit` cannot write it; remove `~/.config/opencode-manager/config.yaml` to take manual control of it again (it comes back on the next activation). Installs the opencode-manager package itself, so the module works on its own. Machines that already enable `devTools` get the same store path twice, which Home Manager merges without a collision. The built-in module catalogue is seeded into `~/.config/opencode-manager/modules` by the `devTools` activation, not by this module. Requires a container runtime on the host: `customNixOSModules.tools` provides Podman, which is what `runtime` defaults to.

### `customHomeManagerModules.ocmConfig.hostDisplay.enable`

- **Type:** `boolean`
- **Default:** `true`

Whether to install the `tools/host-display` ocm module, which gives a workspace this host's graphical session so agents can launch GUI apps and capture screenshots of them. Installing it only makes it available: add it per workspace from the module editor. Its `mounts` bind-mount `hostDisplay.waylandSocket` onto `~/.cache/ocm-host-display/wayland-0` in the container (the directory becomes `XDG_RUNTIME_DIR`) and, unless `hostDisplay.x11Display` is `null`, the XWayland socket onto `/tmp/.X11-unix/X<n>`. Both are optional, so a workspace started without a session runs without them. Rootless Podman runs the container under the host UID (`--userns keep-id`), so it can connect to the sockets as is. The container `install` puts grim, wl-clipboard, x11-utils and imagemagick in the workspace, adds `ocm-screenshot [GEOMETRY]` (saves a PNG under `~/screenshots` and prints its path), and exports `XDG_RUNTIME_DIR`, `WAYLAND_DISPLAY`, `DISPLAY`, toolkit backend hints and `LIBGL_ALWAYS_SOFTWARE=1` (no GPU is passed through) in a marked `~/.env` block that `uninstall` removes. A workspace with it can capture the whole desktop (wlr-screencopy), read and set the clipboard, and send input through virtual-keyboard and virtual-pointer (niri, sway and Hyprland all offer them) past the desktop agents' pause and denylists: add it only to workspaces you trust with that. The socket is bound by inode, so after the compositor restarts (a new login) restart the workspaces that have it.

### `customHomeManagerModules.ocmConfig.hostDisplay.waylandSocket`

- **Type:** `string`
- **Default:** `"/run/user/1000/wayland-1"`

Host Wayland socket to share, i.e. `$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY` in the host session. niri, sway and Hyprland name theirs `wayland-1` when it is free; users without an explicit UID get 1000 when they are the first normal user.

### `customHomeManagerModules.ocmConfig.hostDisplay.x11Display`

- **Type:** `null or (unsigned integer, meaning >=0)`
- **Default:** `0`

XWayland display number (`:0` → `0`, as xwayland-satellite usually takes) whose `/tmp/.X11-unix/X<n>` socket is also shared, for X11-only apps. `null` shares no X11 display.

### `customHomeManagerModules.ocmConfig.kubeswitch.configPath`

- **Type:** `string`
- **Default:** `"/home/docs/.kube/switch-config.yaml"`

SwitchConfig the host hooks read the kubeconfig stores from. Defaults to the file `kubeswitchConfig` writes.

### `customHomeManagerModules.ocmConfig.kubeswitch.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to install the `kubeswitch` ocm module (`~/.config/opencode-manager/modules/infra/kubeswitch`). In a workspace's module editor it lists every context from the host's kubeswitch stores (as `kswitch` shows them, e.g. `configs/admin@prod`) and imports each selected one into the workspace `~/.kube/config`: - `list-contexts` and `resolve` run on the host with the host's kubeswitch and `kubeswitch.configPath`, so nothing is mounted and the container only ever receives the selected contexts - the context is exported minified and flattened (credentials inlined), with its context, cluster and user renamed to the kubeswitch name so same-named contexts from different kubeconfig files don't collide - `install` puts kubectl and kubelogin (`kubectl oidc-login`) in the container; OIDC contexts log in again from there, since the host token cache is not shared The files are copied on activation (ocm bind-mounts the module tree into the containers, where store links would dangle) and replaced whenever they differ from the Nix-built ones.

### `customHomeManagerModules.ocmConfig.kubeswitch.package`

- **Type:** `package`
- **Default:** `pkgs.kubeswitch`

kubeswitch package whose `switcher` the host hooks run.

### `customHomeManagerModules.ocmConfig.mcpNixos.enable`

- **Type:** `boolean`
- **Default:** `true`

Whether to install the `tools/mcp-nixos` ocm module. Added to a workspace from the module editor, it registers [MCP-NixOS](https://mcp-nixos.io) (real NixOS, Home Manager and nix-darwin package and option data) as a user-scope MCP server of the workspace's Claude Code (`claude mcp add --scope user nixos -- uvx mcp-nixos`; uvx ships in the base image); `uninstall` removes it.

### `customHomeManagerModules.ocmConfig.nix.devenv`

- **Type:** `boolean`
- **Default:** `true`

Whether to have that Nix install devenv into the workspace base image. Runs `nix profile install <nixpkgs>#devenv` into a shared profile under `/nix/var/nix/profiles` and symlinks its binaries into `/usr/local/bin`, which the base image already puts on every process's `PATH`, so `devenv` is available to the workspace user without any shell setup. Requires `nix.enable`.

### `customHomeManagerModules.ocmConfig.nix.enable`

- **Type:** `boolean`
- **Default:** `true`

Whether to install Nix into the workspace base image. Adds Debian's `nix` package to `baseImage.packages` (the package name `nix` resolves to `nix-setup-systemd`, which pulls in `nix-bin`) and adds the `baseImage.commands` needed to make it usable inside a container: - create `/nix`, which Debian normally only creates through a `tmpfiles.d` rule that needs systemd and therefore never runs here - write `/etc/nix/nix.conf` with `nix-command`/`flakes`, an empty `build-users-group` (Debian defaults to `nixbld`; keeping it empty makes every build a plain single-user one) and `sandbox = false` (nested user namespaces are not guaranteed under rootless Podman) - `chmod -R a+rwX /nix` last, so the workspace process — which runs under the host UID, not root — can add store paths to what was filled in as root during the image build. The container already grants passwordless sudo to every user, so this does not weaken its isolation. - put `/nix/var/nix/{profiles,gcroots}/per-user` back to `0755`: Nix chmods them to that mode on every store open unless they already have it, which fails ("Operation not permitted") for the workspace user, who doesn't own them.

### `customHomeManagerModules.ocmConfig.nix.nixpkgs`

- **Type:** `string`
- **Default:** `"nixpkgs"`

Flake reference `nix profile install` resolves `devenv` from. Defaults to the `nixpkgs` flake registry entry; pin a revision (for example `github:NixOS/nixpkgs/<rev>`) to make the base image rebuild reproducibly.

### `customHomeManagerModules.ocmConfig.notificationHistory.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to install the `tools/notification-history` ocm module, which gives a workspace read-only, live access to nixbook-shell's notification history. Installing it only makes it available: add it per workspace from the module editor. The shell rewrites `notificationHistory.source` by rename, in a directory that also holds its notes, todos and AI chats, so neither the file nor its directory is mounted. A `ocm-notification-history` user path unit copies the file, whenever it changes, into `$XDG_STATE_HOME/ocm-notification-history/` (0700, the copy renamed into place), and the module's `mounts` bind that directory read-only onto `~/.local/share/host-notifications` (optional: skipped until the first copy exists). The container `install` adds `host-notifications [-n COUNT] [-a APP] [-s HOURS] [--json]` and a marked `~/.claude/CLAUDE.md` block that tells Claude Code where the history is; `uninstall` removes both.

### `customHomeManagerModules.ocmConfig.notificationHistory.source`

- **Type:** `string`
- **Default:** `"/home/docs/.local/state/quickshell/user/notification-history.json"`

Notification history file nixbook-shell writes (`Directories.notificationHistoryPath`).

### `customHomeManagerModules.ocmConfig.opencodeSettings`

- **Type:** `null or JSON value`
- **Default:** `{"$schema":"https://opencode.ai/config.json","plugin":["opencode-claude-auth@latest"]}`

Global OpenCode configuration shared by every workspace. Written to `~/.config/opencode-manager/opencode/opencode.json`, which ocm syncs one way into each workspace as `/home/debian/.config/opencode/opencode.json`. Copied as a regular file like `agentInstructions`, for the same reason. Defaults to the host's OpenCode plugins (the `opencodeConfig` auth plugins, including `opencode-claude-auth`), so workspaces authenticate the same way; OpenCode installs them on its first start in the workspace. Only the plugins are carried over: the host's providers are not reachable from a container. `null` leaves the file alone so it can be managed by hand.

### `customHomeManagerModules.ocmConfig.runtime`

- **Type:** `one of "docker", "podman"`
- **Default:** `"podman"`

Container runtime opencode-manager drives (`docker` or `podman`). Set to `podman` to match what nixbook installs system-wide through `customNixOSModules.tools`.

---

## omniwmConfig

### `customHomeManagerModules.omniwmConfig.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable OmniWM, the tiling window manager of the macOS machines.

### `customHomeManagerModules.omniwmConfig.hotkeys`

- **Type:** `attribute set of string`
- **Default:** `{}`

Action id → binding ("Control+Option+Shift+Command+Key", key names as OmniWM writes them: "Left Arrow", "Return", "Page Up"…, or "Unassigned"). An action already on that chord is unassigned. `openApp.<bundle id>` opens (or focuses) an app.

### `customHomeManagerModules.omniwmConfig.settings`

- **Type:** `attribute set of anything`
- **Default:** `{}`

settings.toml keys (OmniWM's settings reference: https://omniwm.app/config/settings-reference/), table by table, merged into OmniWM's own file. Use floats where OmniWM reads floats (8.0, not 8).

---

## opencodeConfig

### `customHomeManagerModules.opencodeConfig.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable OpenCode AI coding assistant configuration. OpenCode is an AI-powered terminal coding assistant that supports multiple LLM providers through a plugin system. This configuration enables programs.opencode with two authentication plugins: - opencode-gemini-auth — Google Gemini OAuth authentication - opencode-anthropic-oauth — Anthropic Claude OAuth authentication When enabled, other modules integrate with OpenCode: - rtkConfig: runs `rtk init -g --opencode` to wire up the RTK auto-rewrite hook for token optimisation - goji.nix: goji-ai uses `opencode run` to generate commit messages Requires `opencode auth login` after activation to authenticate with a provider.

---

## oversteerConfig

### `customHomeManagerModules.oversteerConfig.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to deploy Oversteer wheel profiles for Fanatec hardware. Oversteer is the Linux steering-wheel manager (rotation range, overall FFB gain, autocenter, combine-pedals, spring/damper/friction levels) that talks to the kernel hid-fanatec / universal-pidff driver. This module ships a game profile into ~/.config/oversteer/profiles/ tuned for the Fanatec CSL DD / GT DD Pro: - acc.ini — Assetto Corsa Competizione (900° base range, autocenter off for direct drive, neutral mechanical effects) IMPORTANT: Oversteer (and Linux in general) cannot set the detailed Fanatec base tune — FFB strength, NDP/NFR/NIN/FEI, etc. Those live in the wheelbase firmware and must be set on the base/wheel OLED tuning menu. This is the key difference from Moza, where foxblat can push the full base tune declaratively. So there is no full ACC FFB preset here, only the oversteer-level settings. An XDG autostart entry applies the ACC profile on login. Profiles can also be applied manually at any time with: oversteer -p acc --apply Requires customNixOSModules.simracing.enable = true on the machine (which installs oversteer and the Fanatec udev rules). Used on: hanamichi. Reference: https://github.com/berarma/oversteer

---

## rbwConfig

### `customHomeManagerModules.rbwConfig.baseUrl`

- **Type:** `string`
- **Default:** `"https://pass.bealv.io"`

The base URL for the Bitwarden server.

### `customHomeManagerModules.rbwConfig.email`

- **Type:** `string`
- **Default:** `*none*`

The email address for the Bitwarden account.

### `customHomeManagerModules.rbwConfig.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable rbw (Bitwarden CLI) with a selfhosted base url.

---

## rtk

### `customHomeManagerModules.rtk.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable RTK (Rust Token Killer). RTK is a CLI proxy that transparently intercepts common development commands (git, kubectl, terraform, etc.) and compresses / summarises their output before passing it to an LLM, reducing token consumption by 60–90% on typical dev workflows. This module: - Installs the rtk binary (custom package from customPkgs/rtk.nix) - Runs `rtk init --global` on Home Manager activation to register rtk's shell hooks globally (~/.config/rtk/) - When opencodeConfig is enabled, runs `rtk init -g --opencode` instead, which also wires up the opencode auto-rewrite hook so that rtk automatically rewrites commands piped through opencode Used on: totoro.

---

## sshConfig

### `customHomeManagerModules.sshConfig.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable SSH client configuration. Configures programs.ssh with sensible keep-alive defaults applied to all hosts (Match *): - compression: false — disabled to reduce CPU overhead on fast links - serverAliveInterval: 10s — send a keep-alive every 10 seconds - serverAliveCountMax: 2 — disconnect after 2 missed keep-alives (20s) enableDefaultConfig = false so NixOS's generated defaults do not conflict with this configuration. YubiKey SSH authentication is supported via two methods: 1. GPG-based: GnuPG agent with enableSSHSupport (nixosModules/tools.nix) uses GPG authentication subkeys stored on the YubiKey smart card. 2. FIDO2-based: ed25519-sk / ecdsa-sk keys via libfido2 (nixosModules/tools.nix). Generate with: ssh-keygen -t ed25519-sk For resident keys stored on YubiKey: ssh-keygen -t ed25519-sk -O resident SSH keys are managed separately via agenix secrets.

---

## starship

### `customHomeManagerModules.starship.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable the Starship cross-shell prompt. Starship is a fast, minimal, and infinitely customisable prompt written in Rust. This configuration uses a two-line layout with Stylix colour integration (base16 palette pulled from config.lib.stylix.colors): Top line: [nix_shell] user@hostname [k8s context] in path git_branch [status] Bottom line: ❯ (green on success, red on error, ❮ in vi-mode) Enabled modules: - nix_shell — shows "pure"/"impure" when inside a nix shell/develop env - username — always visible (not just on SSH) - hostname — always visible, trimmed at first dot - kubernetes — ☸ symbol + current context (never disabled) - directory — path truncated to 4 segments with …/ symbol, 🔒 for read-only - git_branch — symbol + branch name - git_status — ⇡⇣⇕ ahead/behind/diverged, +!?✘»$ staged/modified/untracked/etc. Disabled modules (for prompt speed): time, package, python, git_metrics. Zsh integration enabled.

---

## stylixConfig

### `customHomeManagerModules.stylixConfig.enable`

- **Type:** `boolean`
- **Default:** `true`

Whether to enable Stylix declarative theming. Stylix generates a consistent base16 colour palette from the wallpaper image and applies it automatically to supported applications (terminals, editors, bars, GTK, etc.). This configuration: - polarity: dark — always generates a dark colour scheme - image: pulled from profileCustomization.mainWallpaper (set per profile) - autoEnable: true — opt-in theming for all supported Stylix targets - Disabled targets: k9s — Stylix's k9s target causes schema errors qt, zen-browser — with nixbookShellConfig: the shell colours them like itself (wallpaper or theme palette) - Cursor: phinger-cursors-light, size 24 Fonts (shared with fontConfig): - Monospace: Roboto Mono - Sans-serif: Roboto - Serif: Roboto Serif Desktop-shell override: when nixbook-shell (nixbookShellConfig) is in use, forces the base16 scheme to tomorrow-night.yaml (from base16-schemes) instead of the wallpaper-derived palette. This is not cosmetic. Stylix's auto-generated scheme is derived from `image`, and for many wallpapers it collapses into a near-monochrome palette — e.g. background #7e62f0 with color1..color6 all shades of the same purple, which makes terminals unreadable. Both shells draw their own Material You accent from the wallpaper anyway, so pinning a stable, legible base16 here keeps the two layers from compounding. Enabled by default — disable only if you want fully manual theming.

---

## swayConfig

### `customHomeManagerModules.swayConfig.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable per-user Sway compositor configuration. Manages the full Sway i3-compatible tiling environment via Home Manager: - swayConfig.nix: wayland.windowManager.sway.config — keybindings, workspace layout, bar configuration, input device settings, output configuration, exec-on-startup commands, gaps, borders, and Sway-specific SwayFX visual effects (blur, corner radius) References: https://arewewaylandyet.com/ https://github.com/swaywm/sway/wiki/Useful-add-ons-for-sway Requires the system-level nixosModules/sway.nix to be enabled (customNixOSModules.sway.enable = true). Used on: anya (primary).

---

## thunderbirdConfig

### `customHomeManagerModules.thunderbirdConfig.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable Mozilla Thunderbird email client. Installs and manages the Thunderbird email/calendar client via Home Manager's programs.thunderbird module. Account configuration and profiles are managed manually through the Thunderbird UI (not declaratively, as mail credentials are sensitive). Telemetry and health reports to Mozilla are switched off in every declared profile. Used on: totoro, nishinoya.

---

## vscode

### `customHomeManagerModules.vscode.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable Visual Studio Code with a declarative extension set. Manages VSCode entirely through Home Manager (mutableExtensionsDir = false), ensuring the extension list is reproducible and version-pinned. Extensions (200+, defined in extensionsList.nix): Languages: Go, Rust, Python (Pylance + pylint + black), TypeScript, Nix, Ansible, Terraform/OpenTofu, YAML, TOML, Markdown, Docker, Kubernetes, Helm, SQL, Java, C/C++, HTML/CSS AI assistants: GitHub Copilot (inline + chat), Claude Code, Continue Git: GitLens, Git Graph, GitHub Pull Requests Formatting: Prettier, EditorConfig, run-on-save (golines for Go, nixfmt for Nix files) UI/UX: Material Theme, Material Icons, indent-rainbow, Error Lens, Project Manager, Todo Tree User settings (profiles.default.userSettings): - Go: golines formatter (max line length 140) on save - Nix: nixfmt on save via emeraldwalk.runonsave - Python: Pylance language server, pylint linter, black formatter - Ansible: full OIDC collection names, lint enabled - GitHub Copilot: inline suggestions (3), completions (10) - kitty integration: sets kitty as external terminal - Telemetry off (VSCode's own and the Red Hat extensions') Extra packages installed alongside VSCode: - exercism — coding challenge CLI - golines — Go line-length formatter - nixfmt — Nix code formatter Used on: nishinoya.

---

## zenBrowserConfig

### `customHomeManagerModules.zenBrowserConfig.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable the Zen Browser, a privacy-focused Firefox fork. Configures Zen Browser (twilight) via its Home Manager module with sensible defaults: telemetry and studies disabled, tracking protection enabled, Pocket disabled, and smooth scrolling turned on. When enabled, sets Zen as the default browser for http/https/html MIME types.

### `customHomeManagerModules.zenBrowserConfig.offerToSaveLogins`

- **Type:** `boolean`
- **Default:** `false`

Whether to let Zen Browser offer to save passwords. When false (default), the OfferToSaveLogins policy and signon.rememberSignons setting are disabled so the browser never prompts to save logins. Set to true to enable the built-in password manager and the "ask to save passwords" prompt.

### `customHomeManagerModules.zenBrowserConfig.openInApps`

- **Type:** `attribute set of string`
- **Default:** `{}`

Links opened in a desktop app instead of the browser: host → the command opening such a link (`COMMAND URL`, detached). Both the links other apps open (xdg-open: http(s) goes through a small router, `nixbook-open-url`, which sends everything else to Zen; also `$BROWSER`) and the ones clicked or typed in Zen (a force-installed extension stops the page load and hands the link to the app through a native messaging host; a tab opened for the link alone is closed; private windows are left alone; when the app can't be started the page loads in Zen as usual). A bridged Electron app opens its own links (lib/electronA11y.nix's `nixbookOpenLinks`: YouTube Music for music.youtube.com); most Electron apps ignore a URL on their command line.

---

## zshConfig

### `customHomeManagerModules.zshConfig.enable`

- **Type:** `boolean`
- **Default:** `false`

Whether to enable Zsh with full shell integrations and common tooling. Enables programs.zsh with: - oh-my-zsh-style defaults (keybindings, completion menu, dir options) without oh-my-zsh itself, to keep shell startup fast - zsh-syntax-highlighting (nixpkgs) — real-time command colouring - zsh-bat plugin — replaces `cat` output with bat syntax highlighting - Autosuggestions (fish-style inline suggestions) - any-nix-shell integration: preserves the Zsh shell inside `nix shell` and `nix develop` environments instead of dropping to bash Shell integrations (from commonShellConfig): - atuin — shell history search/sync (up-arrow disabled, manual Ctrl-R) - yazi — terminal file manager (y alias) - zoxide — smarter `cd` replacement (cd aliased to `z`) - fzf — fuzzy finder with tmux integration - eza — modern `ls` replacement - direnv — per-directory environment loading (nix-direnv enabled) Common packages installed: ginx, trippy, any-nix-shell, duf, sd, viddy, witr, dgop, devenv (see commonShellConfig.nix for the full list). Common aliases: ks=kswitch, watch=viddy, y=yazi, top=dgop, df=duf, cd=z, neofetch=fastfetch, gfix/gfeat/gchore (goji shortcuts).
