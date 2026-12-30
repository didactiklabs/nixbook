{
  config,
  options,
  pkgs,
  lib,
  osConfig ? null,
  ...
}:
# nixbook's side of nixbook-shell (nixbook-shell/, a self-contained package +
# Home Manager module `programs.nixbook-shell`): the nixbookShellConfig toggle,
# the settings shared by every nixbook machine, the repository's quickshell
# pin, and the machine context (hosts, modules, colmena) for the shell's
# assistants.
let
  cfg = config.customHomeManagerModules.nixbookShellConfig;
  sources = import ../npins;

  os = osConfig;
  hostName = if os != null then os.networking.hostName else "unknown";
  user = config.home.username;
  enabledIn =
    set:
    lib.sort lib.lessThan (
      lib.attrNames (lib.filterAttrs (_: v: builtins.isAttrs v && (v.enable or false) == true) set)
    );
  declared = set: lib.sort lib.lessThan (lib.attrNames set);
  names = pkgList: lib.unique (lib.sort lib.lessThan (map lib.getName pkgList));
  osModules = if os != null then enabledIn (os.customNixOSModules or { }) else [ ];
  hmModules = enabledIn (config.customHomeManagerModules or { });
  niriEnabled = config.customHomeManagerModules.niriConfig.enable or false;
  # Music apps the AI chat gets an MCP server for, where they're installed.
  # Matched by name, not by derivation: a wrapped or overridden copy (e.g.
  # lib/electronA11y.nix's "pear-desktop-a11y" or "pear-desktop-bridged") is
  # still the app — comparing derivations silently dropped the YouTube Music
  # server where it was wrapped.
  installed = name: lib.any (p: lib.hasPrefix name (lib.getName p)) config.home.packages;
  # jellyfinMcp.player.enable: null = follows jellyfinMcp.enable.
  jellyfinOn = cfg.jellyfinMcp.enable;
  jellyfinPlayerOn =
    if cfg.jellyfinMcp.player.enable != null then cfg.jellyfinMcp.player.enable else jellyfinOn;
  # seerrMcp.enable: null = with Jellyfin's (a Seerr requests into it).
  seerrOn = if cfg.seerrMcp.enable != null then cfg.seerrMcp.enable else jellyfinOn;
  musicMcpServers =
    lib.optionalAttrs (installed "pear-desktop") {
      youtube-music.command = lib.getExe pkgs.customPkgs.youtube-music-mcp;
    }
    // lib.optionalAttrs (installed "spotify") {
      spotify.command = lib.getExe pkgs.customPkgs.spotify-mcp;
    };
  extraMcpServers =
    musicMcpServers
    // lib.optionalAttrs cfg.linkedinMcp.enable {
      linkedin.command = lib.getExe pkgs.customPkgs.linkedin-mcp-server;
    }
    # The phone through KDE Connect, for the side panel's Claude only: not on
    # the PATH, so no other agent gets it. Reading its texts and
    # notifications is a separate switch (ai.phone.readMessages, off).
    // lib.optionalAttrs config.services.kdeconnect.enable {
      phone.command = lib.getExe pkgs.customPkgs.kdeconnect-mcp;
    }
    // {
      # Off in the chat until turned on in Settings, where its server and
      # API key are set (or in Nix: the ai.immich settings).
      immich.command = lib.getExe pkgs.customPkgs.immich-photo-manager;
    }
    # Jellyfin (jellyfinMcp.enable), off in the chat until set up in
    # Settings (server, a sign-in or an admin's API key, the player's login)
    # or in Nix (ai.jellyfin).
    // lib.optionalAttrs jellyfinOn {
      jellyfin.command = lib.getExe pkgs.customPkgs.jellyfin-mcp;
    }
    # Seerr (seerrMcp.enable), off in the chat until set up in Settings
    # (server, then your browser's login or an admin's API key) or in Nix
    # (ai.seerr).
    // lib.optionalAttrs seerrOn {
      seerr.command = lib.getExe pkgs.customPkgs.seerr-mcp;
    }
    # SparkyFitness (sparkyFitnessMcp.enable): the chat's tools and the
    # desktop widgets' helper, both used only while the shell setting
    # sparkyFitness.enable is on (Settings > Apps & accounts > SparkyFitness:
    # its address and an API key).
    // lib.optionalAttrs cfg.sparkyFitnessMcp.enable {
      sparkyfitness.command = lib.getExe pkgs.customPkgs.sparkyfitness-mcp;
    }
    # Dawarich and AirTrail (travelMcp.enable), offered to the chat only while
    # the shell settings dawarich.enable / airtrail.enable are on (Settings >
    # Apps & accounts: the address and an API key).
    // lib.optionalAttrs cfg.travelMcp.enable {
      dawarich.command = lib.getExe' pkgs.customPkgs.travel-mcp "dawarich-mcp";
      airtrail.command = lib.getExe' pkgs.customPkgs.travel-mcp "airtrail-mcp";
    }
    # Paperless-ngx (paperlessMcp.enable), offered to the chat only while the
    # shell setting paperless.enable is on (Settings > Apps & accounts).
    // lib.optionalAttrs cfg.paperlessMcp.enable {
      paperless.command = lib.getExe pkgs.customPkgs.paperless-mcp;
    };

  # The Jellyfin player of this computer: jellyfin-mpv-shim, a cast target
  # (the server, the phone app or jellyfin-mcp send it what to play) that
  # plays in the user's own mpv (mpv_ext + mpv_ext_no_ovr: the same mpv.conf,
  # scripts and keys), in a window as wide as the work area (shimMpv: its
  # column maximized, as Mod+Z does, beside a pinned side panel; f for
  # fullscreen), without its own window or tray. It keeps
  # progress, marks watched and goes on to the next episode itself. These
  # keys are merged into its conf.json on each activation (it rewrites the
  # file, so it stays a real one), the others are its own.
  # Patched (nixbookShellConfig/jellyfin-mpv-shim-quality.patch): the quality
  # choices its own HUD offers (the file as it is, or a copy the server
  # converts on the fly, 1080p 20 Mbps down to 320p) are given to the external
  # mpv in user-data/jellyfin-quality, and a choice comes back as the script
  # message "nixbook-jellyfin-quality <id>": the gear button and menu of
  # mpv/quality.lua (mpvConfig.nix) work for Jellyfin as for YouTube. The same
  # for tracks: it adds an external subtitle to mpv only once it is picked
  # (and a transcode has one audio track in mpv), so the item's audio and
  # subtitle streams go to mpv in user-data/jellyfin-tracks and a pick comes
  # back as "nixbook-jellyfin-track audio|sub <index>": mpv/tracks.lua's menu
  # lists what the web page lists, external subtitles included.
  # And jellyfin-mpv-shim-join-closed.patch: with its mpv window closed, it
  # failed half way into a SyncPlay group (RPCU Party's) and then played the
  # film on its own, seconds away from the others.
  # And jellyfin-mpv-shim-message.patch: it takes Jellyfin's messages, which it
  # ignored. A party's reactions come that way: the shell (NIXBOOK_SHELL) draws
  # them over mpv, also in a party joined elsewhere. Other messages are text in
  # mpv.
  # Its client library is patched too (jellyfin-apiclient-keep-login.patch):
  # a server that answered 503 while it restarted made it drop the login from
  # memory, and this computer was no longer a player ("Play" on Jellyfin's
  # page stayed in the browser) until the service was restarted.
  shim = pkgs.jellyfin-mpv-shim.overridePythonAttrs (old: {
    patches = (old.patches or [ ]) ++ [
      ./nixbookShellConfig/jellyfin-mpv-shim-quality.patch
      ./nixbookShellConfig/jellyfin-mpv-shim-join-closed.patch
      ./nixbookShellConfig/jellyfin-mpv-shim-message.patch
    ];
    dependencies = map (
      dep:
      if dep.pname or "" == "jellyfin-apiclient-python" then
        dep.overridePythonAttrs (o: {
          patches = (o.patches or [ ]) ++ [ ./nixbookShellConfig/jellyfin-apiclient-keep-login.patch ];
        })
      else
        dep
    ) old.dependencies;
  });
  shimDir = "${config.xdg.configHome}/jellyfin-mpv-shim";
  mpvExe =
    if config.programs.mpv.enable then
      lib.getExe config.programs.mpv.finalPackage
    else
      lib.getExe pkgs.mpv;
  # The shim starts its mpv with its own arguments and has no "maximized"
  # setting. Under niri, mpv's own --window-maximized is maximize-to-edges
  # (no gaps, over the bar's frame): what is wanted is the column maximized,
  # which niri only does for the focused column, so nixbook-ytmusic's
  # video-window follows this process (mpv keeps the pid) and does it for
  # each window it opens. Elsewhere, mpv's own request.
  shimMpv = pkgs.writeShellScript "jellyfin-mpv-shim-mpv" ''
    if [ -n "''${NIRI_SOCKET:-}" ]; then
      ${lib.getExe config.programs.nixbook-shell.package.passthru.ytmusic} video-window $$ >/dev/null 2>&1 &
      exec ${mpvExe} "$@"
    fi
    exec ${mpvExe} --window-maximized=yes "$@"
  '';
  shimSettings = {
    player_name = "${if os != null then hostName else "nixbook"} mpv";
    mpv_ext = true;
    mpv_ext_path = "${shimMpv}";
    mpv_ext_no_ovr = true;
    mpv_ext_start = true;
    fullscreen = false;
    # Not `remote_kbps` (the streaming limit): the shell's setting
    # ai.jellyfin.maxBitrateMbps, written by `jellyfin-mcp shim-bitrate`
    # (nixbook-shell's services/Jellyfin.qml), so the menu can change it.
    # The user's own mpv and its controls only (modernx, thumbfast from
    # desktopApps' mpvConfig): "custom" loads none of the shim's on-screen
    # controls and turns mpv's built-in OSC off, where its default (with no
    # GUI: its copy of mpv's OSC) drew over modernx. Its own thumbfast
    # (Jellyfin's seek previews) would answer modernx beside the user's, and
    # its mouse.lua only serves the shim's own menu.
    osc_style = "custom";
    # Hardware decoding: the shim's default is "no" (software, the CPU),
    # passed as --hwdec=no over the user's mpv.conf (it only reads its own).
    hwdec = "auto";
    thumbnail_enable = false;
    menu_mouse = false;
    enable_gui = false;
    check_updates = false;
    notify_updates = "disabled";
    discord_presence = false;
  };
  # Started only once it is signed in (Settings > Assistant > Jellyfin,
  # `jellyfin-mcp shim-login`): without a login it would ask for a server on
  # its terminal and exit, again and again.
  shimSignedIn = pkgs.writeShellScript "jellyfin-mpv-shim-signed-in" ''
    exec ${lib.getExe pkgs.jq} -e '[.users[]?.credentials[]? | select(.AccessToken)] | length > 0' \
      "${shimDir}/users.json" >/dev/null 2>&1
  '';

  # What this machine's Nix configuration sets up, for the Intelligence tab's
  # system prompt: the assistant can then answer "how do I change X" with the
  # right module, profile file and deploy command. Built from the evaluated
  # configuration, so it follows every switch.
  context = ''
    ## This machine (generated from its Nix configuration)
    You are also this user's assistant for their NixOS setup. It is fully
    declarative: the "nixbook" repository (git@github.com:didactiklabs/nixbook,
    revision in /etc/nixos/version) builds every machine. When asked to change
    something, prefer the Nix change in the right file, applied with
    `colmena apply-local --sudo switch` from the repository: imperative
    changes (nix-env, editing /etc…) to things the configuration manages are
    undone by the next switch.

    - Host `${hostName}`${
      lib.optionalString (os != null)
        ", NixOS ${os.system.nixos.release}, kernel ${os.boot.kernelPackages.kernel.version}, ${pkgs.stdenv.hostPlatform.system}${
          lib.optionalString (os.time.timeZone != null) ", time zone ${os.time.timeZone}"
        }"
    }; user `${user}`
    - Machine profile: `profiles/${hostName}/default.nix` (system) and
      `profiles/${hostName}/${user}/default.nix` (this user's Home Manager
      settings: which modules are enabled and their options)
    - System modules live in `nixosModules/`, user modules in
      `homeManagerModules/`, custom packages in `customPkgs/`; keyboard
      shortcuts are documented in `KEYBINDS.md`
    - Enabled nixbook NixOS modules (`customNixOSModules.<name>.enable`): ${lib.concatStringsSep ", " osModules}
    - Enabled nixbook Home Manager modules (`customHomeManagerModules.<name>.enable`): ${lib.concatStringsSep ", " hmModules}
    ${lib.optionalString niriEnabled "- Compositor: niri (homeManagerModules/niri/niriConfig.nix; its keybinds are listed below)"}

    ## Desktop shell: nixbook-shell
    The bar, dock, sidebars, launcher, notifications, lock screen and desktop
    widgets are nixbook-shell, a Quickshell (QML) shell packaged in
    `nixbook-shell/` (source in `src/`, Home Manager module
    `programs.nixbook-shell` in `hm-module.nix`) and configured by
    `customHomeManagerModules.nixbookShellConfig`
    (`homeManagerModules/nixbookShellConfig.nix`). Its settings live in
    `~/.config/nixbook-shell/config.json` and are edited from its Settings
    window (Mod+Escape, or "Shell settings" in the launcher). Settings set in
    Nix (shared ones in `homeManagerModules/nixbookShellConfig/settings.nix`,
    per machine in `nixbookShellConfig.settings` of the user profile) are
    locked in that window; everything else is editable there.
    `nixbook-shell config diff` prints the settings changed from the menu as
    Nix lines, `nixbook-shell ipc call <target> <function>` drives panels.

    Settings set in Nix on this machine:
    ${config.programs.nixbook-shell.assistant.pinnedLines}

    ## Packages installed for this user (Home Manager)
    ${lib.concatStringsSep ", " (names config.home.packages)}
    ${lib.optionalString (os != null) ''

      ## System packages (NixOS)
      ${lib.concatStringsSep ", " (names os.environment.systemPackages)}
    ''}
  '';
in
{
  imports = [
    ../nixbook-shell/hm-module.nix
    # Profiles set the shell's settings as nixbookShellConfig.settings.
    (lib.mkAliasOptionModule
      [ "customHomeManagerModules" "nixbookShellConfig" "settings" ]
      [ "programs" "nixbook-shell" "settings" ]
    )
  ];

  options.customHomeManagerModules.nixbookShellConfig.enable = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = ''
      Whether to enable nixbook-shell, nixbook's Quickshell (QML) desktop shell
      (`programs.nixbook-shell`, packaged in nixbook-shell/), with the settings
      shared by every nixbook machine (nixbookShellConfig/settings.nix, as
      defaults a profile's `nixbookShellConfig.settings` override key by key).

      The shell runs as the `nixbook-shell` user service, bound to
      `graphical-session.target`. Works under niri and Hyprland; under niri
      every panel is driven through `nixbook-shell ipc call <target> <function>`
      keybinds (homeManagerModules/niri/niriConfig.nix, KEYBINDS.md).
    '';
  };

  options.customHomeManagerModules.nixbookShellConfig.runtime = lib.mkOption {
    type = lib.types.enum [
      "dux-qt-runtime"
      "quickshell"
    ];
    default = "dux-qt-runtime";
    description = ''
      What the shell runs on: `dux-qt-runtime`, Dux Labs' fork of Quickshell
      (faster to start, less memory; nixbook-shell/dux-runtime.nix),
      or `quickshell`, Quickshell itself with nixbook's patches
      (nixbook-shell/quickshell.nix), to go back to should the fork misbehave
      on a machine. The login screen runs on the same one.
    '';
  };

  options.customHomeManagerModules.nixbookShellConfig.selfImprove.enable = lib.mkEnableOption ''
    the desktop agent fixing nixbook itself on this machine
    (programs.nixbook-shell.selfImprove.enable): fixes and polish, and apart
    the features asked for (never merged on their own), as pull requests
    made with a GitHub token set in Settings > Self-improvement. Only machines
    whose profile turns it on have it'';

  options.customHomeManagerModules.nixbookShellConfig.zenAgent.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = ''
      Whether the desktop agents can use Zen through the page itself
      (nixbook-desktop-mcp's `page_*` tools: tabs, reading pages, clicking,
      typing, forms), without the mouse or keyboard, in background tabs and
      other workspaces, while you keep working. With `zenBrowserConfig`:
      force-installs nixbook-shell's Zen extension (unsigned:
      `xpinstall.signatures.required` is turned off in the profile) and its
      native messaging host. Private windows, password fields, the Banking
      container and password manager / payment sites are off limits
      (desktop-mcp's `browser` settings).
    '';
  };

  options.customHomeManagerModules.nixbookShellConfig.electronAccessibility = lib.mkOption {
    type = lib.types.bool;
    default = config.programs.nixbook-shell.desktopMcp.browserAccessibility;
    defaultText = lib.literalExpression "config.programs.nixbook-shell.desktopMcp.browserAccessibility";
    description = ''
      Whether the Chromium/Electron apps nixbook installs (Vesktop with
      desktopApps; the profiles wrap their own Slack and YouTube Music) start
      with their accessibility tree on (`--force-renderer-accessibility`,
      lib/electronA11y.nix), so the desktop agents read and act on them
      through the app itself (desktop-mcp's ui_read/ui_act), in any window and
      on any workspace, without the pointer. The session's
      ACCESSIBILITY_ENABLED alone leaves their pages empty. It costs those
      apps some CPU and memory. Only where nixbook-shell is enabled.
    '';
  };

  # What desktopApps and the profiles wrap their Electron apps with:
  # `electronA11y pkg bin` is, where nixbook-shell runs, the app started
  # through nixbook-electron-app when electronBridge lists its binary, else
  # with its accessibility tree on (electronAccessibility); the app unchanged
  # elsewhere (lib/electronA11y.nix).
  options.customHomeManagerModules.nixbookShellConfig.electronA11y = lib.mkOption {
    type = lib.types.functionTo (lib.types.functionTo lib.types.package);
    internal = true;
    readOnly = true;
    default = import ../lib/electronA11y.nix { inherit pkgs config; };
    defaultText = lib.literalExpression "pkg: bin: (lib/electronA11y.nix) where nixbook-shell is on, else pkg";
    description = "`pkg: bin:` the Electron app for the desktop agents where nixbook-shell runs.";
  };

  options.customHomeManagerModules.nixbookShellConfig.electronBridge = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Whether the Electron apps of `apps` that nixbook wraps (Vesktop with
        desktopApps; the profiles' own, e.g. YouTube Music, Actual Budget
        and Meru) start through nixbook-shell's bridge (`nixbook-electron-app`,
        lib/electronA11y.nix): the app's DevTools protocol on a private pipe
        only the launcher holds, behind a socket only you can reach, so the
        desktop agents read and use its pages like Zen's tabs (desktop-mcp's
        `page_*` tools; Discord also through its own client, the `discord`
        tool: find, read, send, react), without the mouse or keyboard, its
        window in the background. Password managers are never bridged.
        Agents sending or reacting are always asked first. Automating your own
        account may break the app's terms (Discord's and Slack's forbid
        self-bots). An app started without the bridge (already running when
        this is first deployed, or started some other way) is caught by the
        `nixbook-electron-watch` user service: started less than 60 s ago, it
        is restarted through the bridge silently; otherwise you get a
        notification with "Restart with bridge" — an app in use or in a call
        is never closed on its own.
      '';
    };
    apps = lib.mkOption {
      type = lib.types.attrsOf (lib.types.strMatching "[a-z0-9][a-z0-9-]{0,31}");
      default = {
        vesktop = "discord";
        pear-desktop = "youtube-music";
        actual-budget = "actual";
        meru = "gmail";
      };
      description = ''
        The apps bridged, by the name of the binary nixbook wraps → the
        name agents know the app by (its target in `page_list`; `discord`
        has its own operations). Only the ones a machine installs through
        lib/electronA11y.nix are started so. Not Slack: since 4.53 it refuses
        to start with a remote-debugging flag on its own profile (its
        protection against programs reading your session).
      '';
    };
  };

  options.customHomeManagerModules.nixbookShellConfig.linkedinMcp.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = ''
      Whether to offer the nixbook-shell AI chat (DAI in the side panel, and
      nothing else: not your own Claude Code or other agents) LinkedIn, through
      [linkedin-mcp-server](https://github.com/stickerdaniel/linkedin-mcp-server)
      (`customPkgs.linkedin-mcp-server`): profiles, people and company
      search, messages, jobs, the feed, on your own account in a browser
      session of its own (`~/.linkedin-mcp`, signed in from Settings > Assistant
      or `mcp-server-linkedin --login`). Installed, but off in the chat
      until you turn it on in Settings > Assistant > Apps it can use.
      LinkedIn's terms forbid automated access and it may restrict accounts
      using it. Pulls in Chromium: `false` leaves it out entirely.
    '';
  };

  options.customHomeManagerModules.nixbookShellConfig.sparkyFitnessMcp.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = ''
      Whether to install `customPkgs.sparkyfitness-mcp` for nixbook-shell:
      the user's self-hosted [SparkyFitness](https://github.com/CodeWithCJ/SparkyFitness)
      (calories, macros, workouts, water, weight…) as the Activity and
      Nutrition desktop widgets and as tools for the AI chat (every tool of
      the server's own MCP endpoint, relayed with the API key kept in the
      keyring). Nothing is used until it is turned on in Settings > Apps &
      accounts > SparkyFitness (the shell setting `sparkyFitness.enable`),
      with the server's address and an API key (SparkyFitness: Settings >
      API keys).
    '';
  };

  options.customHomeManagerModules.nixbookShellConfig.travelMcp.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = ''
      Whether to install `customPkgs.travel-mcp` for nixbook-shell's AI chat
      (DAI): the user's self-hosted [Dawarich](https://github.com/Freika/dawarich)
      (location history) and [AirTrail](https://github.com/johanohly/AirTrail)
      (flight log), read, added to, corrected and deleted from, with the API
      keys kept in the keyring. Neither is used until it is turned on in
      Settings > Apps & accounts (the shell settings `dawarich.enable` and
      `airtrail.enable`), with its address and an API key.
    '';
  };

  options.customHomeManagerModules.nixbookShellConfig.paperlessMcp.enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = ''
      Whether to install `customPkgs.paperless-mcp` for nixbook-shell's AI
      chat (DAI): the user's self-hosted [Paperless-ngx](https://docs.paperless-ngx.com)
      (3.5 or newer), their documents found, read, filed, tagged and
      downloaded, with the API key kept in the keyring. It isn't used until it
      is turned on in Settings > Apps & accounts > Paperless (the shell
      setting `paperless.enable`), with its address and an API key.
    '';
  };

  options.customHomeManagerModules.nixbookShellConfig.seerrMcp.enable = lib.mkOption {
    type = lib.types.nullOr lib.types.bool;
    default = null;
    defaultText = lib.literalMD "`null`: follows `jellyfinMcp.enable`";
    description = ''
      Whether to offer the nixbook-shell AI chat (DAI in the side panel and
      its speech bubble) the user's Seerr (Overseerr / Jellyseerr) through
      `customPkgs.seerr-mcp`: search films and series and see what is
      available or on its way, request them (a film, a series' seasons),
      follow, cancel, approve or decline requests, trending and upcoming.
      Off in the chat until set up in Settings > Assistant > Apps it can
      use: the server, then your own login (sign in to Seerr in Zen, Firefox
      or Chrome as usual, OpenID Connect included, and Settings takes only
      Seerr's session cookie into the keyring: DAI acts as you, no admin
      key), or an admin's API key with who requests go out as (`ai.seerr`).
    '';
  };
  options.customHomeManagerModules.nixbookShellConfig.jellyfinMcp = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Whether to offer the nixbook-shell AI chat (DAI in the side panel
        and its speech bubble) the user's Jellyfin library through
        `customPkgs.jellyfin-mcp`: search, details, continue watching, next
        up, what plays where; play and control it in this computer's
        jellyfin-mpv-shim (`player.enable`, its only player), mark watched, favourites,
        playlists. Also the bubble's instant "play <title> season N episode
        M" (no model). Off in the chat until set up in Settings > Assistant >
        Apps it can use (the server, then a sign-in with your own
        Jellyfin account — no admin needed — or an admin's API key; or the
        `ai.jellyfin` settings).
      '';
    };
    player.enable = lib.mkOption {
      type = lib.types.nullOr lib.types.bool;
      default = null;
      defaultText = lib.literalMD "`null`: follows `jellyfinMcp.enable`";
      description = ''
        Whether this computer is a Jellyfin player: jellyfin-mpv-shim as the
        `jellyfin-mpv-shim` user service, playing in your own mpv
        (a maximized window, your mpv config), castable from Jellyfin's apps, and
        the only place jellyfin-mcp plays. It saves progress, marks watched
        and plays the next episode itself. It starts once signed in, from
        Settings > Assistant > Apps it can use ("Connect the player").
      '';
    };
    # Renamed to the shell setting ai.jellyfin.maxBitrateMbps (editable in
    # the menu too): forwarded, with a warning.
    player.maxBitrateMbps = lib.mkOption {
      type = lib.types.nullOr lib.types.ints.positive;
      default = null;
      visible = false;
      description = "Renamed: `nixbookShellConfig.settings.ai.jellyfin.maxBitrateMbps` (0: no limit).";
    };
  };

  config = lib.mkIf cfg.enable {
    warnings = lib.optional (cfg.jellyfinMcp.player.maxBitrateMbps != null) ''
      nixbookShellConfig.jellyfinMcp.player.maxBitrateMbps is now the shell setting
      nixbookShellConfig.settings.ai.jellyfin.maxBitrateMbps (also editable in the
      Settings menu while not set in Nix): set that instead.
    '';
    assertions = [
      {
        assertion =
          !lib.any (
            n:
            builtins.match ".*(keepass|bitwarden|1password|enpass|proton-?pass|lastpass|dashlane|keeper|nordpass|authenticator).*" n
            != null
          ) (lib.attrNames cfg.electronBridge.apps ++ lib.attrValues cfg.electronBridge.apps);
        message = ''
          nixbookShellConfig.electronBridge.apps lists a password manager: they
          are never bridged to the desktop agents.
        '';
      }
      {
        assertion =
          !lib.hasPrefix builtins.storeDir (
            toString (lib.attrByPath [ "ai" "jellyfin" "apiKeyFile" ] "" config.programs.nixbook-shell.settings)
          );
        message = ''
          nixbookShellConfig.settings.ai.jellyfin.apiKeyFile is in the Nix store,
          readable by every user: point it at a file outside it.
        '';
      }
      {
        assertion =
          !lib.hasPrefix builtins.storeDir (
            toString (lib.attrByPath [ "ai" "immich" "apiKeyFile" ] "" config.programs.nixbook-shell.settings)
          );
        message = ''
          nixbookShellConfig.settings.ai.immich.apiKeyFile is in the Nix store,
          readable by every user: point it at a file outside it.
        '';
      }
      {
        assertion =
          !lib.hasPrefix builtins.storeDir (
            toString (lib.attrByPath [ "ai" "seerr" "apiKeyFile" ] "" config.programs.nixbook-shell.settings)
          );
        message = ''
          nixbookShellConfig.settings.ai.seerr.apiKeyFile is in the Nix store,
          readable by every user: point it at a file outside it.
        '';
      }
    ];

    systemd.user.services.jellyfin-mpv-shim = lib.mkIf jellyfinPlayerOn {
      Unit = {
        Description = "Jellyfin MPV Shim: this computer as a Jellyfin player (mpv)";
        After = [ "graphical-session.target" ];
        PartOf = [ "graphical-session.target" ];
        X-Restart-Triggers = [ (builtins.toJSON shimSettings) ];
      };
      Service = {
        ExecCondition = shimSignedIn;
        ExecStart = "${lib.getExe shim} --no-gui";
        Environment = "NIXBOOK_SHELL=${lib.getExe' config.programs.nixbook-shell.package "nixbook-shell"}";
        Restart = "on-failure";
        RestartSec = 5;
        # It ignores SIGTERM: a restart (a switch) left no player for systemd's
        # 90 s before SIGKILL, and plays from the shell failed meanwhile.
        TimeoutStopSec = 10;
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };
    home.activation.jellyfinMpvShimConfig = lib.mkIf jellyfinPlayerOn (
      lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        conf="${shimDir}/conf.json"
        live='{}'
        if [ -s "$conf" ] && ! live=$(${lib.getExe pkgs.jq} -c . "$conf" 2>/dev/null); then
          warnEcho "$conf isn't valid JSON: left alone (jellyfin-mpv-shim's settings not applied)"
          live=""
        fi
        if [ -n "$live" ] && [[ ! -v DRY_RUN ]]; then
          uuid=$(${lib.getExe pkgs.jq} -r '.client_uuid // empty' <<<"$live")
          [ -n "$uuid" ] || uuid=$(cat /proc/sys/kernel/random/uuid)
          new=$(${lib.getExe pkgs.jq} -c --argjson pinned ${lib.escapeShellArg (builtins.toJSON shimSettings)} \
            --arg uuid "$uuid" '. * $pinned | .client_uuid = $uuid' <<<"$live")
          if [ "$new" != "$live" ]; then
            mkdir -p "${shimDir}"
            ${lib.getExe pkgs.jq} --sort-keys . <<<"$new" >"$conf.hm-tmp" && mv "$conf.hm-tmp" "$conf"
          fi
        fi
      ''
    );

    # What nixbook defines itself, for the fixer: the user units of its own
    # modules (the system ones: /etc/nixbook/owned-units.json,
    # nixosModules/ownedUnits.nix) and its own packages. Errors from
    # anything else are "not nixbook's", never sent to it unasked.
    xdg.configFile."nixbook-shell/owned.json" = lib.mkIf cfg.selfImprove.enable {
      text =
        let
          ours = import ../lib/ownedUnits.nix { inherit lib; } (toString ../.);
        in
        builtins.toJSON {
          userServices = ours options.systemd.user.services.definitionsWithLocations;
          userTimers = ours options.systemd.user.timers.definitionsWithLocations;
          packages = lib.attrNames pkgs.customPkgs ++ [
            "nixbook-shell"
            "quickshell"
          ];
        };
    };

    programs.nixbook-shell = {
      enable = true;
      # nixbook's own Google OAuth client (a published "Desktop app" client):
      # every nixbook user adds a Google account with no Google Cloud project.
      # In clear on purpose: a desktop app's client secret isn't confidential.
      accounts.googleClient = lib.mkDefault ./nixbookShellConfig/google-oauth-client.json;
      # The repository's quickshell pin.
      package =
        (import ../nixbook-shell {
          inherit pkgs;
          inherit (cfg) runtime;
          quickshellSrc = sources.quickshell;
          duxQtRuntimeSrc = sources.dux-qt-runtime;
          # The VPN CLIs of the VpnStatus widget, only where the machine runs
          # that VPN (standalone Home Manager: both).
          withTailscale = os == null || (os.services.tailscale.enable or false);
          withNetbird = os == null || (os.services.netbird.enable or false);
        }).package;
      # Shared settings, as defaults so a profile's `settings` win key by key.
      settings = lib.mkMerge [
        (lib.mapAttrsRecursive (_: lib.mkDefault) (
          import ./nixbookShellConfig/settings.nix { inherit pkgs; }
        ))
        # The former jellyfinMcp.player.maxBitrateMbps, forwarded (a warning says so).
        (lib.mkIf (cfg.jellyfinMcp.player.maxBitrateMbps != null) {
          ai.jellyfin.maxBitrateMbps = cfg.jellyfinMcp.player.maxBitrateMbps;
        })
      ];

      # Qt apps can follow the palette the shell shows (the wallpaper's or the
      # theme variant's) instead of stylix's (stylixConfig.nix turns its qt and
      # zen-browser targets off for this). Which apps do (Qt/KDE, Vesktop,
      # YouTube Music, Zen) is switched in the shell: Settings > Appearance >
      # Color generation > Apps.
      appTheming.qt.enable = true;

      selfImprove.enable = cfg.selfImprove.enable;
      # zenBrowserConfig brings YouTube links to the shell (its Zen
      # extension, the link router): Settings > Apps & accounts > YouTube
      # links shows the switches (media.youtubeLinks, off by default; set in
      # `settings` to pin it).
      youtubeLinks.available = config.customHomeManagerModules.zenBrowserConfig.enable;

      # The bridged Electron apps installed (lib/electronA11y.nix, in
      # desktopApps or a profile), watched by nixbook-electron-watch: one
      # running without its bridge is restarted through it or you are asked.
      electronBridge.apps = map (p: p.nixbookElectronBridge) (
        lib.filter (p: p ? nixbookElectronBridge) config.home.packages
      );

      assistant = {
        inherit context;
        niriConfig = if niriEnabled then (config.programs.niri.finalConfig or "") else "";
        # Where pear-desktop or Spotify is installed, the chat can also play and
        # control it (YouTube Music through the app's API Server plugin, turned
        # on in the app; Spotify through MPRIS, and its Web API after the
        # server's `login`); LinkedIn (linkedinMcp.enable), off in the chat
        # until turned on in Settings, and Immich and Jellyfin
        # (jellyfinMcp.enable), set up there. Added to the
        # option's default servers, not instead of them.
        mcpServers = lib.mkIf (extraMcpServers != { }) (
          options.programs.nixbook-shell.assistant.mcpServers.default // extraMcpServers
        );
        modules = {
          all =
            lib.optionals (os != null) (declared (os.customNixOSModules or { }))
            ++ declared (config.customHomeManagerModules or { });
          enabled = osModules ++ hmModules;
        };
        # nixbook's own way of applying and updating (the other how-tos keep
        # nixbook-shell's generic NixOS answers).
        howTo = {
          apply = {
            en = "To apply a configuration change, run `colmena apply-local --sudo switch` from the nixbook repository.";
            fr = "Pour appliquer une modification de la configuration, lancez `colmena apply-local --sudo switch` depuis le dépôt nixbook.";
            de = "Um eine Konfigurationsänderung anzuwenden, führe `colmena apply-local --sudo switch` im nixbook-Repository aus.";
            vi = "Để áp dụng thay đổi cấu hình, chạy `colmena apply-local --sudo switch` trong kho nixbook.";
          };
          update = lib.mkIf (os != null && (os.customNixOSModules.tools.enable or false)) {
            en = "To update the system, run `osupdate`: it applies the latest nixbook main branch (git@github.com:didactiklabs/nixbook). Or turn on Settings > Services > System updates > Install updates automatically: it then runs on its own in the background once main's build is done. `osupdate --boot` (or the Updates panel's Next restart) installs it for the next boot only.";
            fr = "Pour mettre à jour le système, lancez `osupdate` : il applique la dernière version de la branche main de nixbook (git@github.com:didactiklabs/nixbook). Ou activez Paramètres > Services > System updates > Install updates automatically : elle se lance alors seule en arrière-plan une fois la compilation de main terminée. `osupdate --boot` (ou Next restart dans le panneau Updates) l'installe pour le prochain démarrage seulement.";
            de = "Um das System zu aktualisieren, führe `osupdate` aus: es wendet den neuesten Stand des nixbook-Branches main an (git@github.com:didactiklabs/nixbook). Oder schalte Einstellungen > Dienste > System updates > Install updates automatically ein: es läuft dann von selbst im Hintergrund, sobald der Build von main fertig ist. `osupdate --boot` (oder Next restart im Updates-Panel) installiert es nur für den nächsten Start.";
            vi = "Để cập nhật hệ thống, chạy `osupdate`: nó áp dụng bản mới nhất của nhánh main của nixbook (git@github.com:didactiklabs/nixbook). Hoặc bật Cài đặt > Dịch vụ > System updates > Install updates automatically: khi đó nó tự chạy ở chế độ nền khi bản build của main đã xong. `osupdate --boot` (hoặc Next restart trong bảng Updates) chỉ cài nó cho lần khởi động sau.";
          };
          # Screen sharing under niri (homeManagerModules/niri/niriConfig.nix).
          screenShare = lib.mkIf (config.customHomeManagerModules.niriConfig.enable or false) {
            en = "To share one window instead of a whole screen (a call, a meeting), pick it in the Window tab of the share dialog, when the app offers one. To switch what you share without sharing again, pick \"niri Dynamic Cast Target\" in that Window tab once: it starts empty, then Mod+Alt+W shows the focused window, Mod+Alt+M the focused monitor and Mod+Alt+C nothing. The shared window has a red frame. Some apps only share whole screens and have no Window tab. Viewers see a black box instead of password managers, password prompts, private browsing windows, notification popups and cut-ins, DAI's bubble and the smart clipboard's chips (your own screen and screenshots are unchanged). Mod+Ctrl+Shift+F makes a window act fullscreen while it stays a window, to share a slideshow without the browser's toolbars.";
            fr = "Pour partager une seule fenêtre au lieu d'un écran entier (un appel, une réunion), choisissez-la dans l'onglet Fenêtre de la boîte de partage, quand l'application en propose un. Pour changer ce que vous partagez sans repartager, choisissez une fois « niri Dynamic Cast Target » dans cet onglet Fenêtre : il démarre vide, puis Mod+Alt+W montre la fenêtre active, Mod+Alt+M l'écran actif et Mod+Alt+C plus rien. La fenêtre partagée a un cadre rouge. Certaines applications ne partagent que des écrans entiers et n'ont pas d'onglet Fenêtre. Les spectateurs voient un rectangle noir à la place des gestionnaires de mots de passe, des demandes de mot de passe, des fenêtres de navigation privée, des notifications et cut-ins, de la bulle de DAI et des puces du presse-papiers intelligent (votre écran et vos captures ne changent pas). Mod+Ctrl+Maj+F met une fenêtre en plein écran pour l'application tout en la laissant fenêtre, pour partager un diaporama sans les barres du navigateur.";
            de = "Um ein einzelnes Fenster statt eines ganzen Bildschirms zu teilen (ein Anruf, ein Meeting), wähle es im Reiter Fenster des Freigabedialogs, wenn die App einen anbietet. Um zu wechseln, was du teilst, ohne neu zu teilen, wähle dort einmal „niri Dynamic Cast Target“: es startet leer, dann zeigt Mod+Alt+W das aktive Fenster, Mod+Alt+M den aktiven Bildschirm und Mod+Alt+C nichts. Das geteilte Fenster hat einen roten Rahmen. Manche Apps teilen nur ganze Bildschirme und haben keinen Reiter Fenster. Zuschauer sehen ein schwarzes Feld statt Passwortmanagern, Passwortabfragen, privaten Browserfenstern, Benachrichtigungen und Cut-ins, DAIs Sprechblase und den Chips der intelligenten Zwischenablage (dein Bildschirm und Screenshots bleiben unverändert). Mod+Strg+Umschalt+F lässt ein Fenster für die App im Vollbild sein, während es ein Fenster bleibt, um eine Präsentation ohne Browserleisten zu teilen.";
            vi = "Để chia sẻ một cửa sổ thay vì cả màn hình (cuộc gọi, cuộc họp), chọn nó trong thẻ Cửa sổ của hộp thoại chia sẻ, nếu ứng dụng có thẻ đó. Để đổi nội dung chia sẻ mà không cần chia sẻ lại, chọn một lần \"niri Dynamic Cast Target\" trong thẻ Cửa sổ: lúc đầu nó trống, rồi Mod+Alt+W hiện cửa sổ đang dùng, Mod+Alt+M màn hình đang dùng và Mod+Alt+C không gì cả. Cửa sổ đang được chia sẻ có khung đỏ. Một số ứng dụng chỉ chia sẻ được cả màn hình và không có thẻ Cửa sổ. Người xem thấy một ô đen thay cho trình quản lý mật khẩu, hộp nhập mật khẩu, cửa sổ duyệt web riêng tư, thông báo và cut-in, bong bóng của DAI và các nút của bộ nhớ tạm thông minh (màn hình của bạn và ảnh chụp không đổi). Mod+Ctrl+Shift+F làm ứng dụng tưởng đang toàn màn hình trong khi vẫn là cửa sổ, để chia sẻ trình chiếu mà không có thanh công cụ trình duyệt.";
          };
          # zenBrowserConfig.openInApps: which sites' links open in an app.
          openInApps =
            let
              zen = config.customHomeManagerModules.zenBrowserConfig or { };
              hosts = lib.concatStringsSep ", " (lib.attrNames (zen.openInApps or { }));
            in
            lib.mkIf ((zen.enable or false) && (zen.openInApps or { }) != { }) {
              en = "Links to ${hosts} open in their desktop app, not in Zen: clicked or typed in Zen (a small extension stops the page and hands the link over; a tab opened just for it closes, private windows are left alone) or opened by another app (Discord, a notification, xdg-open). If the app can't start, the page loads in Zen as usual. The list is customHomeManagerModules.zenBrowserConfig.openInApps in profiles/${hostName}/${user}/default.nix.";
              fr = "Les liens vers ${hosts} s'ouvrent dans leur application, pas dans Zen : cliqués ou tapés dans Zen (une petite extension arrête la page et passe le lien ; un onglet ouvert juste pour lui se ferme, les fenêtres privées ne sont pas touchées) ou ouverts par une autre application (Discord, une notification, xdg-open). Si l'application ne démarre pas, la page se charge dans Zen comme d'habitude. La liste est customHomeManagerModules.zenBrowserConfig.openInApps dans profiles/${hostName}/${user}/default.nix.";
              de = "Links zu ${hosts} öffnen sich in ihrer Desktop-App, nicht in Zen: in Zen angeklickt oder eingetippt (eine kleine Erweiterung stoppt die Seite und gibt den Link weiter; ein nur dafür geöffneter Tab schließt sich, private Fenster bleiben unberührt) oder von einer anderen App geöffnet (Discord, eine Benachrichtigung, xdg-open). Startet die App nicht, lädt die Seite wie gewohnt in Zen. Die Liste ist customHomeManagerModules.zenBrowserConfig.openInApps in profiles/${hostName}/${user}/default.nix.";
              vi = "Liên kết tới ${hosts} mở trong ứng dụng của nó, không phải trong Zen: khi bấm hoặc gõ trong Zen (một tiện ích nhỏ dừng trang và chuyển liên kết; thẻ chỉ mở cho liên kết đó sẽ đóng, cửa sổ riêng tư không bị đụng tới) hoặc khi ứng dụng khác mở (Discord, thông báo, xdg-open). Nếu ứng dụng không khởi động được, trang tải trong Zen như bình thường. Danh sách là customHomeManagerModules.zenBrowserConfig.openInApps trong profiles/${hostName}/${user}/default.nix.";
            };
        };
        coreFacts = [
          {
            en = "System settings (NixOS modules and their options) are changed in profiles/${hostName}/default.nix.";
            fr = "Les réglages système (modules NixOS et leurs options) se changent dans profiles/${hostName}/default.nix.";
            de = "Systemeinstellungen (NixOS-Module und ihre Optionen) werden in profiles/${hostName}/default.nix geändert.";
            vi = "Thiết lập hệ thống (module NixOS và tùy chọn) được đổi trong profiles/${hostName}/default.nix.";
          }
          {
            en = "This user's Home Manager modules and their options are changed in profiles/${hostName}/${user}/default.nix.";
            fr = "Les modules Home Manager de cet utilisateur et leurs options se changent dans profiles/${hostName}/${user}/default.nix.";
            de = "Die Home-Manager-Module dieses Benutzers und ihre Optionen werden in profiles/${hostName}/${user}/default.nix geändert.";
            vi = "Module Home Manager của người dùng này và tùy chọn được đổi trong profiles/${hostName}/${user}/default.nix.";
          }
          {
            en = "Shell settings (bar, dock, widgets, notifications, theme) set in Nix are in homeManagerModules/nixbookShellConfig/settings.nix (shared) or nixbookShellConfig.settings in the user profile; the others are changed in the shell's Settings window.";
            fr = "Les réglages du shell (barre, dock, widgets, notifications, thème) définis dans Nix sont dans homeManagerModules/nixbookShellConfig/settings.nix (communs) ou nixbookShellConfig.settings dans le profil utilisateur ; les autres se changent dans la fenêtre des paramètres du shell.";
            de = "In Nix gesetzte Shell-Einstellungen (Leiste, Dock, Widgets, Benachrichtigungen, Design) stehen in homeManagerModules/nixbookShellConfig/settings.nix (gemeinsam) oder nixbookShellConfig.settings im Benutzerprofil; die übrigen werden im Einstellungsfenster der Shell geändert.";
            vi = "Thiết lập shell (thanh, dock, widget, thông báo, giao diện) đặt trong Nix nằm ở homeManagerModules/nixbookShellConfig/settings.nix (dùng chung) hoặc nixbookShellConfig.settings trong hồ sơ người dùng; các thiết lập khác đổi trong cửa sổ cài đặt của shell.";
          }
          {
            en = "The keyboard shortcuts are documented in KEYBINDS.md in the nixbook repository.";
            fr = "Les raccourcis clavier sont documentés dans KEYBINDS.md dans le dépôt nixbook.";
            de = "Die Tastenkürzel sind in KEYBINDS.md im nixbook-Repository dokumentiert.";
            vi = "Các phím tắt được ghi trong KEYBINDS.md của kho nixbook.";
          }
        ];
      };
    };
  };
}
