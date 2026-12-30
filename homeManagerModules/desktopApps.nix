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

          Office:
            - libreoffice — office suite (Writer, Calc, Impress, Draw…)

          Learning:
            - anki      — flashcards (with Review Heatmap; AnkiConnect and
                          nixbook-shell's add-on where nixbook-shell runs)

          Communication & entertainment:
            - meru       — Gmail as a desktop app (mailto: links; Gmail links
                           from Zen open in it)
            - vesktop    — custom Discord client (Vencord-patched)
            - rusty-teams — native Microsoft Teams client (Linux; unofficial)
            - spotify    — music streaming client
            - komelia    — comics, manga and books from a Komga server
                           (Linux; the server: komgaUrl)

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
    komgaUrl = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = "https://komga.rpcu.io";
      example = "https://komga.example.org";
      description = ''
        The Komga server Komelia's sign-in page is filled in with. Another one
        typed there is remembered and wins over this. `null`: Komelia's own
        default (localhost).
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
        (cfg.nixbookShellConfig.electronA11y vesktop "vesktop") # discord
        pinta # paint
        wifi-qr
        anki
      ]
      ++ lib.optional withMeru meru
      # Microsoft Teams (the release's Linux binary).
      ++ lib.optional pkgs.stdenv.hostPlatform.isLinux customPkgs.rusty-teams
      # Komga's desktop client, its sign-in page filled in with our server.
      ++ lib.optional pkgs.stdenv.hostPlatform.isLinux (
        customPkgs.komelia.override { serverUrl = cfg.desktopApps.komgaUrl; }
      )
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
