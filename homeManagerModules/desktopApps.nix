{
  config,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.customHomeManagerModules;
  # Gmail's desktop app, Pro features on (customPkgs/meru.nix), bridged for
  # nixbook-shell's agents where it runs (it opens mail.google.com links
  # itself); Linux only (an AppImage).
  meru = cfg.nixbookShellConfig.electronA11y pkgs.customPkgs.meru "meru";
  withMeru = pkgs.stdenv.hostPlatform.isLinux;
  # Anki for everyone with desktopApps, with Review Heatmap (the reviews of
  # the past months as a calendar under the deck list); where nixbook-shell
  # runs, also the AnkiConnect add-on and the shell's own, which its Anki
  # widget, lock screen card and deck imports talk to (anki.enable then
  # works from the menu alone, and the shell doesn't install a second Anki)
  # and which colours Anki like the shell.
  anki = pkgs.anki.withAddons (
    [ pkgs.ankiAddons.review-heatmap ]
    ++ lib.optionals cfg.nixbookShellConfig.enable [
      pkgs.ankiAddons.anki-connect
      config.programs.nixbook-shell.package.passthru.ankiAddon
    ]
  );

  # Ente's launcher entry says its name only: "photo" didn't find it. Where
  # nixbook-shell runs, in its colours (ente/shell-colors.js).
  # nixbook's build of it: a timeline, the self-hosted server's button
  # (customPkgs/ente-desktop.nix).
  inherit (pkgs.customPkgs) ente-desktop;
  ente-photos = pkgs.symlinkJoin {
    inherit (ente-desktop) pname version meta;
    paths = [ ente-desktop ];
    postBuild = ''
      entry=share/applications/ente-desktop.desktop
      rm $out/$entry
      sed '/^Name=/a GenericName=Photos\nComment=Your photo library, end-to-end encrypted\nKeywords=photo;photos;picture;pictures;image;images;gallery;album;camera;' \
        ${ente-desktop}/$entry > $out/$entry
      grep -q '^GenericName=Photos' $out/$entry

      # Its key kept in the keyring (encrypted), to open without the password:
      # Electron looks for a keyring only in the desktops it knows, not niri
      # nor sway ("Encryption is not available").
      rm $out/bin/ente-desktop
      sed 's|[^ ]*/resources/app\.asar|${lib.optionalString cfg.nixbookShellConfig.enable "-r ${./ente/shell-colors.js} "}& --password-store=gnome-libsecret|' \
        ${ente-desktop}/bin/ente-desktop > $out/bin/ente-desktop
      grep -q 'app.asar --password-store=gnome-libsecret' $out/bin/ente-desktop
      chmod +x $out/bin/ente-desktop
    '';
  };
in
{
  options.customHomeManagerModules.desktopApps = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to enable a curated set of GUI desktop applications.

        Installs and configures:
          Documents / media viewers:
            - zathura   — lightweight keyboard-driven PDF viewer
            - imv       — minimal Wayland image viewer (set as default for images)
            - ente-desktop — Ente Photos (end-to-end encrypted photo library)

          Office:
            - libreoffice — office suite (Writer, Calc, Impress, Draw…)

          Learning:
            - anki      — flashcards (with Review Heatmap; AnkiConnect and
                          nixbook-shell's add-on where nixbook-shell runs)

          Communication & entertainment:
            - meru       — Gmail as a desktop app (mailto: links; Gmail links
                           from Zen open in it)
            - Discord    — Vesktop (with Vencord), or Discord Phoenix: see
                           `discord`
            - rusty-teams — native Microsoft Teams client (Linux; unofficial)
            - spotify    — music streaming client

          Creation & recording:
            - obs-studio — screen/audio recording and streaming
            - pinta      — simple Paint-like image editor

          Casting to a TV (Linux):
            - cast-to-tv — a file or link to the TV (mpv's C key): YouTube
                           links to the TV's own YouTube app, the rest
                           through go2tv
            - go2tv      — DLNA smart TVs and Chromecasts (window and CLI)
            - gnome-network-displays — the screen over Miracast/Chromecast

          Display management:
            - wdisplays  — Wayland display arrangement GUI (arandr equivalent)

          Browser:
            - firefox    — set as default for http/https/text/html MIME types

          File management (filesConfig.nix, active when this is enabled):
            - dux-files  — tabs, split panes, archives, network shares,
                           previews; also the open and save dialogs of other
                           apps (nixosModules/files.nix)
            - gparted, ntfs3g

          Media playback (mpvConfig.nix, active when this is enabled):
            - mpv with thumbfast, mpris, and modernx scripts
            - yt-dlp (YouTube/media downloader)
            - ytui (YouTube TUI), jtui (JSON viewer TUI)
      '';
    };
    discord = lib.mkOption {
      type = lib.types.enum [
        "vesktop"
        "phoenix"
      ];
      default = "vesktop";
      description = ''
        The Discord client: `vesktop` (Discord's own page with Vencord), or
        `phoenix` (Discord Phoenix, native, a fraction of the memory and CPU,
        in the shell's colours). Discord's terms allow neither, and an account
        was limited for using Phoenix: for who chooses it. nixbook-shell's
        agents read and write on Discord through Vesktop only.
      '';
    };
  };
  config = lib.mkIf cfg.desktopApps.enable {
    programs = {
      zathura.enable = true;
      imv.enable = true;
    };
    home.packages =
      with pkgs;
      [
        # apps
        darktable
        ansel
        libreoffice
        spotify
        obs-studio
        wdisplays # display manager
        (
          if cfg.desktopApps.discord == "phoenix" then
            customPkgs.discord-phoenix
          else
            cfg.nixbookShellConfig.electronA11y vesktop "vesktop"
        )
        # Ente Photos. Not through electronA11y: its window would be readable
        # by the desktop agents, and these are end-to-end encrypted photos
        # (desktop-mcp treats it as a password manager's: habitsIgnoreApps).
        ente-photos
        pinta # paint
        wifi-qr
        anki
      ]
      ++ lib.optional withMeru meru
      # Microsoft Teams (the release's Linux binary).
      ++ lib.optional pkgs.stdenv.hostPlatform.isLinux customPkgs.rusty-teams
      # Casting to a TV: files and links (cast-to-tv, go2tv's window), the
      # screen (Miracast, Chromecast).
      ++ lib.optionals pkgs.stdenv.hostPlatform.isLinux [
        customPkgs.cast-to-tv
        customPkgs.cast-to-tv.go2tv
        gnome-network-displays
      ]
      ++ lib.optionals (!cfg.zenBrowserConfig.enable) [
        firefox
      ];
    # Mail links (mailto:) open a message to write in Meru; Gmail's links
    # clicked in Zen (or opened by other apps) open in it too.
    xdg.mimeApps.defaultApplications."x-scheme-handler/mailto" = lib.mkIf withMeru (
      lib.mkDefault "meru.desktop"
    );
    # The Anki above is the one the shell uses.
    programs.nixbook-shell.anki.installApp = lib.mkIf cfg.nixbookShellConfig.enable false;
    customHomeManagerModules.zenBrowserConfig.openInApps = lib.mkIf withMeru (
      meru.nixbookOpenLinks or { }
    );
  };
}
