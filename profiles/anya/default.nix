{
  pkgs,
  lib,
  sources,
  ...
}:
let
  overrides = {
    customHomeManagerModules = { };
    imports = [ ./fastfetchConfig.nix ];
  };
  userConfig = import ../../lib/userConfig.nix {
    inherit
      lib
      pkgs
      sources
      overrides
      ;
  };
in
{
  hardware = {
    bluetooth = {
      powerOnBoot = lib.mkForce true;
    };
  };
  systemd.user = {
    services = {
      steamBigPicture = {
        enable = true;
        description = "SteamBigPicture";
        partOf = [ "graphical-session.target" ];
        requires = [ "graphical-session.target" ];
        after = [ "graphical-session.target" ];
        wantedBy = [ "graphical-session.target" ];
        serviceConfig = {
          ExecStart = "/run/current-system/sw/bin/steam steam://open/bigpicture";
          # on-failure, not always: with Steam already running the command
          # hands the URL over and exits 0 at once, so `always` restarted it
          # back to back until the start limit left the unit failed.
          Restart = "on-failure";
          RestartSec = "5s";
        };
      };
    };
  };
  # Headless: never sleep. The targets are masked, systemd-sleep refuses
  # every mode (logind then answers "no" to CanSuspend & co., so Steam and
  # other apps don't offer it), and the sleep keys do nothing.
  systemd.targets = {
    sleep.enable = false;
    suspend.enable = false;
    hibernate.enable = false;
    hybrid-sleep.enable = false;
    suspend-then-hibernate.enable = false;
  };
  systemd.sleep.settings.Sleep = {
    AllowSuspend = "no";
    AllowHibernation = "no";
    AllowHybridSleep = "no";
    AllowSuspendThenHibernate = "no";
  };
  services = {
    greetd = {
      # force start with my user, no greeter/login
      enable = true;
      settings = rec {
        initial_session = {
          # Headless: no display is plugged in, the desktop is reached with
          # Moonlight through Sunshine. wlroots' headless backend gives sway a
          # virtual output (HEADLESS-1, sized in khoa/swayConfig.nix) still
          # rendered on the GPU's render node; libinput keeps local input.
          # Set here, not in Home Manager's extraSessionCommands: greetd runs
          # this, not HM's wrapper, and an explicit sway `package` makes HM
          # drop extraSessionCommands anyway.
          command = "${pkgs.writeShellScript "sway-headless" ''
            export WLR_BACKENDS=headless,libinput
            export WLR_HEADLESS_OUTPUTS=1
            exec ${pkgs.swayfx}/bin/sway
          ''}";
          user = "khoa";
        };
        default_session = initial_session;
      };
    };
    logind.settings.Login = {
      IdleAction = "ignore";
      IdleActionSec = 0;
      HandleSuspendKey = "ignore";
      HandleHibernateKey = "ignore";
      HandleLidSwitch = "ignore";
    };
    openssh.enable = true;
  };
  # anya bypasses customNixOSModules.greetd (manual autologin above), so wire
  # up the keyring PAM session module here. With a passwordless autologin PAM
  # cannot unlock the keyring — it only auto-starts the daemon with its control
  # socket. For fully silent operation the "login" keyring password must be
  # blank (set once via seahorse); otherwise the gcr prompter (enabled globally
  # in core.nix) asks on first Secret Service use.
  security.pam.services.greetd.enableGnomeKeyring = true;
  customNixOSModules = {
    gamingConfig.enable = true;
    gamingConfig.gpu = "amd";
    simracing.enable = true;
    sunshine.enable = true;
    # What the machines watching through Moonlight get to know: the Steam
    # game running (their Discord activity) and what the Music Radio mod of
    # Cyberpunk 2077 asks (their game radio). Carried by the Desktop app's
    # cover, see ./khoa/sunshine.nix.
    moonlightCompanion = {
      enable = true;
      musicRadioDir = "/data/Steam/steamapps/common/Cyberpunk 2077/bin/x64/plugins/cyber_engine_tweaks/mods/MusicRadio/data";
    };
    sway.enable = true;
    # The GPU's and motherboard's lights (too bright): off. Change a mode or
    # colour here, or live in the `openrgb` window (until the next boot).
    # Names and modes: `openrgb --list-detailed`.
    rgbLighting = {
      enable = true;
      devices = {
        "ASUS TUF Radeon RX 6800 XT Gaming OC".mode = "off";
        "MSI B450 TOMAHAWK MAX II (MS-7C02)".mode = "off";
      };
    };
    tailscale.enable = false;
    netbird-tools.enable = false;
    caCertificates = {
      bealv.enable = true;
      didactiklabs.enable = true;
    };
  };
  imports = [
    ./immich.nix
    ./wakeonlan.nix
    ./dualboot.nix
    (userConfig.mkUser {
      username = "khoa";
      userImports = [ ./khoa ];
    })
  ];
}
