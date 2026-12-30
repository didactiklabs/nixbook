{
  config,
  lib,
  pkgs,
  ...
}:
let
  # NOTE: Must use direct import here instead of the `sources` module arg,
  # because this is used in `imports` which cannot depend on `config`/_module.args.
  sources = import ../npins;
  niri-flake =
    (import sources.flake-compat {
      src = sources.niri-flake;
    }).defaultNix;
  cfg = config.customNixOSModules;
in
{
  imports = [
    niri-flake.nixosModules.niri
  ];
  config = lib.mkMerge [
    {
      # Set the niri package UNCONDITIONALLY (outside the enable guard).
      #
      # The niri-flake NixOS module injects its HM module into ALL users via
      # `home-manager.sharedModules` and force-sets each user's
      # `programs.niri.package` to this NixOS-level `programs.niri.package`
      # (`mkForce cfg.package`), regardless of whether niri is enabled. Its
      # default value is the flake-built `niri-stable`, whose `callPackage`
      # references `libdisplay-info_0_2` — an attribute nixpkgs has since
      # replaced with a throwing stub ("has been removed"). Evaluating it
      # aborts, breaking machines that don't even use niri (e.g. anya/Sway).
      #
      # The nixpkgs niri already builds against the current libdisplay-info,
      # so pin the package to it here so every user's forced HM package is
      # safe to evaluate.
      programs.niri.package =
        if cfg.niri.xrayOpaque then
          pkgs.niri.overrideAttrs (old: {
            patches = (old.patches or [ ]) ++ [ ./niri-xray-opaque.patch ];
          })
        else
          pkgs.niri;
    }
    (lib.mkIf cfg.niri.enable {
      programs.niri.enable = true;
      # The accessibility bus (niri.accessibility): without it NixOS sets
      # NO_AT_BRIDGE=1 and GTK_A11Y=none, and no app shows its tree.
      services.gnome.at-spi2-core.enable = lib.mkIf cfg.niri.accessibility true;
      systemd.user.services.niri-flake-polkit.enable = false;

      # Add GTK portal and route FileChooser to it (avoids Nautilus dependency from GNOME portal)
      # Other settings match niri's shipped niri-portals.conf defaults
      xdg.portal = {
        extraPortals = [ pkgs.xdg-desktop-portal-gtk ];
        config.niri = {
          default = [
            "gnome"
            "gtk"
          ];
          "org.freedesktop.impl.portal.Access" = [ "gtk" ];
          # Dux Files instead where it is installed (files.nix).
          "org.freedesktop.impl.portal.FileChooser" = lib.mkDefault [ "gtk" ];
          "org.freedesktop.impl.portal.Notification" = [ "gtk" ];
          "org.freedesktop.impl.portal.Secret" = [ "gnome-keyring" ];
        };
      };

      # Ensure the GNOME portal backend auto-starts and restarts on crash
      systemd.user.services.xdg-desktop-portal-gnome = {
        wantedBy = [ "graphical-session.target" ];
        serviceConfig = {
          Restart = "on-failure";
          RestartSec = 3;
        };
      };

      # The niri HM config (homeManagerModules/niri/niriConfig.nix) uses hyprlock
      # as the fallback screen locker when DMS is disabled. hyprlock is installed
      # via Home Manager, which cannot create the system PAM service — without
      # /etc/pam.d/hyprlock, unlocking would always fail. Also re-unlocks the
      # keyring on password screen-unlock (covers fingerprint/U2F greeter logins
      # where PAM got no password and the keyring stayed locked).
      security.pam.services.hyprlock = {
        u2f.enable = true;
        enableGnomeKeyring = true;
      };

      # Polkit authentication agent — required for privilege-escalation dialogs
      # (e.g. NetworkManager adding system-wide connections, fwupd updates).
      # The niri-flake bundled agent is disabled above; this replaces it.
      #
      # Only one agent can hold the polkit registration for a session. Quickshell
      # shells ship their own (nixbook-shell has services/PolkitService.qml), and
      # whichever starts first wins — in practice this one, leaving the shell's
      # agent to fail with "An authentication agent already exists for the given
      # subject" on every start. Set `polkitAgent = false` on machines whose
      # desktop shell provides one, to get the themed in-shell prompt instead.
      systemd.user.services.polkit-gnome-authentication-agent-1 = lib.mkIf cfg.niri.polkitAgent {
        description = "polkit-gnome-authentication-agent-1";
        wantedBy = [ "graphical-session.target" ];
        wants = [ "graphical-session.target" ];
        after = [ "graphical-session.target" ];
        serviceConfig = {
          Type = "simple";
          ExecStart = "${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1";
          Restart = "on-failure";
          RestartSec = 1;
          TimeoutStopSec = 10;
        };
      };

      # NVIDIA's driver keeps freed buffers in niri's heap instead of returning
      # them, so niri climbs toward ~1 GiB of VRAM (vs ~100 MiB) and the GPU
      # gets memory-starved under games. Per-process profile from niri's wiki
      # (docs/wiki/Nvidia.md, egl-wayland#126). Only on NVIDIA machines.
      environment.etc."nvidia/nvidia-application-profiles-rc.d/50-limit-free-buffer-pool-in-wayland-compositors.json" =
        lib.mkIf (lib.elem "nvidia" config.services.xserver.videoDrivers) {
          text = builtins.toJSON {
            rules = [
              {
                pattern = {
                  feature = "procname";
                  matches = "niri";
                };
                profile = "Limit Free Buffer Pool On Wayland Compositors";
              }
            ];
            profiles = [
              {
                name = "Limit Free Buffer Pool On Wayland Compositors";
                settings = [
                  {
                    key = "GLVidHeapReuseRatio";
                    value = 0;
                  }
                ];
              }
            ];
          };
        };

      environment.systemPackages = with pkgs; [
        fuzzel
        grimblast
        # wl-clipboard, with a wl-copy that keeps text as text: a bare
        # `wl-copy` (Claude Code, cliphist) offered a command starting with
        # `v=` as application/sdp only, and nothing could paste it.
        (lib.hiPrio (import ../nixbook-shell/wl-copy.nix { inherit pkgs; }))
        libnotify
        xwayland-satellite
        networkmanagerapplet # nm-applet (NM secret agent for WPA Enterprise) + nm-connection-editor
      ];

      nix.settings = {
        substituters = [
          "https://cache.nixos.org/"
          "https://niri.cachix.org/"
        ];
        trusted-public-keys = [
          "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
          "niri.cachix.org-1:Wv0OmO7PsuocRKzfDoJ3mulSl7Z6oezYhGhR+3W2964="
        ];
      };
    })
  ];
  options.customNixOSModules.niri = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to enable the Niri scrollable-tiling Wayland compositor.

        Niri is a modern Wayland compositor where windows are arranged in an
        infinite horizontal scrollable strip rather than traditional workspaces.

        This module:
        - Imports the niri-flake NixOS module (sourced from npins, not nixpkgs)
        - Enables programs.niri with the nixpkgs niri package
        - Disables the niri-flake bundled polkit agent and replaces it with polkit-gnome
          as a systemd user service (required for privilege-escalation dialogs)
        - Installs essential Wayland utilities: fuzzel (launcher), grimblast (screenshots),
          wl-clipboard, libnotify, xwayland-satellite (X11 app compatibility layer)
        - Installs networkmanagerapplet (nm-applet + nm-connection-editor) for
          WPA Enterprise credential prompts and advanced network configuration
        - Adds xdg-desktop-portal-gtk for FileChooser (avoids Nautilus dependency)
        - Ensures the GNOME portal backend auto-starts with the session and restarts on crash
        - Adds the niri.cachix.org binary cache for fast pre-built niri packages
        - On NVIDIA machines, installs the driver application profile that stops
          niri's VRAM usage from ballooning (GLVidHeapReuseRatio = 0)

        Used on: totoro (primary), tanjiro (primary), nishinoya (primary).
        See also: homeManagerModules/niri/ for per-user compositor configuration.
      '';
    };

    xrayOpaque = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Whether to build niri with niri-xray-opaque.patch: a window with xray
        blur says it is opaque (inside its rounded corners) when the workspace
        background colour is, as niri's own FIXMEs in xray.rs ask. Nothing on
        screen changes: those pixels already hid what is underneath (a
        window's opacity rule applies to its content, never to the blur
        behind it). But niri then:
        - stops re-rendering every window above a change it can't show: a
          video wallpaper on the Bottom layer (visible in the gaps, so always
          playing), desktop widgets under windows;
        - stops waking what is fully hidden behind such windows (no frame
          callbacks until it shows again);
        - draws the blur without blending (no read of what is underneath).

        niri is then built from source on the machine (no binary cache), on
        each nixpkgs niri update. On by default.
      '';
    };

    accessibility = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Whether to run at-spi2-core, the accessibility bus: apps publish their
        widgets (buttons, fields, texts) on it for screen readers, and
        nixbook-shell's desktop agents read and press them through it (the
        `ui` tools: a few hundred tokens a window instead of a screenshot).
        Off, NixOS sets `NO_AT_BRIDGE=1` and `GTK_A11Y=none` and no app
        publishes anything.
      '';
    };

    polkitAgent = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Whether to run polkit-gnome as the session's polkit authentication agent.

        Only one agent can hold the polkit registration per session. Quickshell
        desktop shells ship their own — nixbook-shell has `services/PolkitService.qml`
        — and whichever registers first wins. In practice polkit-gnome starts
        first, so the shell's agent fails on every start with "An authentication
        agent already exists for the given subject" and its (themed, in-shell)
        prompt is never used.

        Set to false on machines whose shell provides an agent, to drop the
        extra process and get the integrated prompt. Leave true when the shell
        has no agent of its own (DMS does not ship one), otherwise privilege
        escalation dialogs silently never appear.
      '';
    };
  };
}
