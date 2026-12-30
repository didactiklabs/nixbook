{
  config,
  pkgs,
  lib,
  ...
}:
# The system's side of the file manager (homeManagerModules/filesConfig.nix),
# on every machine with a user who has it (desktopApps): Dux Files serves the
# open and save dialogs of the apps going through the desktop portal, with
# the compositor's former one behind it, and its polkit action ("Retry as
# administrator") and D-Bus names ("show in folder") are known to the system.
let
  files = pkgs.customPkgs.dux-files;
  used = lib.any (u: u.customHomeManagerModules.desktopApps.enable or false) (
    lib.attrValues (config.home-manager.users or { })
  );
  dialogs."org.freedesktop.impl.portal.FileChooser" = [
    "dfiles"
    "gtk"
  ];
in
{
  config = lib.mkIf used {
    environment.systemPackages = [ files ];
    # Also gives D-Bus the package's services.
    xdg.portal = {
      extraPortals = [ files ];
      config = lib.mkMerge [
        (lib.mkIf config.customNixOSModules.niri.enable { niri = dialogs; })
        (lib.mkIf config.customNixOSModules.sway.enable { sway = dialogs; })
      ];
    };
  };
}
