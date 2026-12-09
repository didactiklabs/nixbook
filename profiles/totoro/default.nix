{
  pkgs,
  lib,
  sources,
  config,
  ...
}:
let
  overrides = {
    customHomeManagerModules = { };
    imports = [
      ./fastfetchConfig.nix
    ];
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
  # services.udev.extraRules = ''
  #   ACTION=="remove",\
  #    ENV{PRODUCT}=="1050/406/571",\
  #    RUN+="${pkgs.systemd}/bin/loginctl lock-sessions"
  #   ACTION=="remove",\
  #    ENV{PRODUCT}=="1050/402/543",\
  #    RUN+="${pkgs.systemd}/bin/loginctl lock-sessions"
  # '';
  hardware = {
    bluetooth = {
      powerOnBoot = lib.mkForce true;
    };
    nvidia = {
      prime.offload.enable = lib.mkForce false;
      prime.offload.enableOffloadCmd = lib.mkForce false;
      powerManagement.enable = lib.mkForce false;
      powerManagement.finegrained = lib.mkForce false;
      dynamicBoost.enable = lib.mkForce false;
    };
  };
  services.xserver.videoDrivers = lib.mkForce [ "modesetting" ];
  # Moonlight streaming over Wi-Fi had a jitter burst every 5 min 9 s: a
  # background scan. NetworkManager gives wpa_supplicant bgscan
  # "simple:30:-65:300" (every 300 s) once a connection has seen more than
  # one BSSID, else "simple:30:-70:86400" (nm-supplicant-config.c); the home
  # GL.iNet router changes its BSSID (28 recorded), so it counted as a
  # multi-AP network. Forgetting the seen BSSIDs at each start leaves one per
  # boot (they are recorded on connection only), while real multi-AP
  # networks still collect several within a boot and keep roaming scans.
  systemd.services.NetworkManager.serviceConfig.ExecStartPre = [
    "-${pkgs.coreutils}/bin/rm -f /var/lib/NetworkManager/seen-bssids"
  ];
  # Wi-Fi power save (radio naps that added late wake-ups to a steady
  # 70 Mbit/s stream) is laptopProfile's: off on the charger, on on battery.
  # The other half of that 5-minute jitter: automatic-timezoned (core.nix)
  # keeps a GeoClue client open, and GeoClue's Wi-Fi source scans every
  # WIFI_SCAN_TIMEOUT_LOW_ACCURACY (300 s, re-armed after each scan) below
  # street accuracy (gclue-wifi.c), taking the radio off channel. tzupdate
  # finds the time zone from the public IP at boot and hourly, no scan.
  services.automatic-timezoned.enable = lib.mkForce false;
  services.tzupdate.enable = true;
  # The USB-C status driver (UCSI) sent ~4 power_supply change events a
  # second for one port while something was plugged in, on battery too:
  # udev, upower, systemd and nsncd woke for each (~37 ms/s of CPU, 2 after
  # unloading it). Charging, DisplayPort and USB are the firmware's and work
  # without it; only /sys/class/typec and the ucsi-source-psy supplies go.
  boot.blacklistedKernelModules = [ "ucsi_acpi" ];
  # The keyboard lit while the disk's password is asked: its backlight is off
  # at power-on and its driver was only loaded once the disk was open. The
  # driver comes into the initrd and a udev rule there sets level 2 of 3 when
  # the light appears; after the unlock systemd-backlight puts back the level
  # the last session ended with, as before.
  boot.initrd.kernelModules = [ "asus_nb_wmi" ];
  boot.initrd.services.udev.rules = ''
    ACTION=="add", SUBSYSTEM=="leds", KERNEL=="asus::kbd_backlight", ATTR{brightness}="2"
  '';
  # The NumberPad: the number keys drawn on the touchpad (ASUE140D,
  # 04F3:31B9). Linux has no driver for it; this one reads the touchpad and
  # types through uinput. Its own install reports give up5401ea for the
  # UM5302TA and for this touchpad. Turned on and off only by Mod+Alt+N
  # (asus-numberpad-toggle, profiles/totoro/khoa/niriConfig.nix), never by
  # the touchpad's corners; holding the top-left corner still changes the
  # light while it is on.
  hardware.asus-numberpad-driver = {
    enable = true;
    package = pkgs.callPackage "${sources.asus-numberpad-driver}/nix/default.nix" { };
    layout = "up5401ea";
    wayland = true;
    # niri's socket is wayland-1: the user manager has it from the session.
    ignoreWaylandDisplayEnv = true;
  };
  # The driver keeps its settings in ~/.config/asus-numberpad-driver/numberpad_dev
  # and writes it back itself (state, brightness), so these are put back
  # before each start rather than given as defaults, which it reads only once.
  systemd.user.services.asus-numberpad-driver.serviceConfig.ExecStartPre =
    let
      settings = {
        # Off at login: a pad left on would type digits from the first touch.
        enabled = 0;
        # The top-right corner: no hold (seconds) and no slide (touchpad
        # units, the pad is ~3000 wide) is ever long enough.
        activation_time = 1000000;
        top_right_icon_slide_func_activation_radius = 1000000;
        # The slide from the top-left corner (calculator key, pad on): off.
        top_left_icon_slide_func_disabled = 1;
        # NumLock and the pad apart: niri starts with NumLock on, which would
        # turn the pad on, and turning the pad off would turn NumLock off for
        # an external keyboard too.
        sys_numlock_enables_numpad = 0;
        numpad_disables_sys_numlock = 0;
      };
      apply = pkgs.writeShellScript "asus-numberpad-settings" ''
        f=$1
        ${pkgs.gnugrep}/bin/grep -q '^\[main\]' "$f" || echo '[main]' >>"$f"
        ${lib.concatStrings (
          lib.mapAttrsToList (key: value: ''
            if ${pkgs.gnugrep}/bin/grep -q '^${key} *=' "$f"; then
              ${pkgs.gnused}/bin/sed -i 's/^${key} *=.*/${key} = ${toString value}/' "$f"
            else
              ${pkgs.gnused}/bin/sed -i '/^\[main\]/a ${key} = ${toString value}' "$f"
            fi
          '') settings
        )}
      '';
    in
    lib.mkAfter [ "${apply} %E/asus-numberpad-driver/numberpad_dev" ];
  # The pad's light is switched over I2C.
  users.users.khoa.extraGroups = [ "i2c" ];
  customNixOSModules = {
    # Panel Self Refresh back on for the OLED (idle battery), minus Selective
    # Update. If the amdgpu freezes return, set "off" (see core.amdgpuPsr).
    core.amdgpuPsr = "no-su";
    laptopProfile = {
      enable = true;
      # 2.7 GHz instead of 4.77: cooler (86 °C at 11 W with boost), and the
      # Radeon 680M gets more of the shared power budget in games.
      cpuBoost = false;
      # The battery is down to half its capacity after two years charged to
      # 100 %. The battery panel of the bar changes it (100 before a trip).
      chargeLimit = 80;
    };
    # greetd with nixbook-shell's own login screen: the greeter's default
    # when a user runs nixbook-shell (tuigreet stays the fallback).
    greetd.enable = true;
    niri = {
      enable = true;
      # nixbook-shell ships its own polkit agent; running polkit-gnome as well just
      # means the shell's never registers. See customNixOSModules.niri.polkitAgent.
      polkitAgent = false;
    };
    caCertificates = {
      rpcu.enable = true;
      bealv.enable = true;
      didactiklabs.enable = true;
    };
    lanzaboote.enable = true;
    # Steam, Proton, GameMode. Not gpu = "amd": that tuning is for desktops
    # (an 8 GB TTM page pool on this 14 GiB laptop, IOMMU off, and its own
    # dcdebugmask would replace core.amdgpuPsr above).
    gamingConfig = {
      enable = true;
      gpu = "none";
    };
    # System-level support (uinput server, udev, per-user service) for the
    # Lotus Vietnamese input method. The fcitx5 addon itself is enabled in
    # the user's Home Manager fcitx5Config (lotus = true).
    fcitx5-lotus = {
      enable = true;
      users = [ "khoa" ];
    };
  };
  imports = [
    ./hosts.nix
    "${sources.nixos-hardware}/asus/zenbook/um6702"
    "${sources.nixos-hardware}/common/gpu/nvidia/disable.nix"
    "${sources.asus-numberpad-driver}/nix/module.nix"
    (userConfig.mkUser {
      username = "khoa";
      userImports = [ ./khoa ];
      shell = pkgs.zsh;
    })
  ];
}
