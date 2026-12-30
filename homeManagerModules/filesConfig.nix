{
  config,
  pkgs,
  lib,
  ...
}:
# The file manager: Dux Files (customPkgs/dux-files.nix), in the shell's
# colours and font where nixbook-shell runs (scripts/colors/
# apply-app-colors.sh, `dux`). Its open and save dialogs for the other apps
# and "Retry as administrator" need the system: nixosModules/files.nix.
let
  cfg = config.customHomeManagerModules;
  files = pkgs.customPkgs.dux-files;
  # kdeconnect://<device id>, what KDE Connect opens to browse a phone: the
  # phone mounted, its storage opened as a folder (Dux Files doesn't know the
  # scheme).
  browsePhone = pkgs.writeShellApplication {
    name = "kdeconnect-browse";
    # The script deals with what fails, and says it: with the default
    # errexit and pipefail it ended before, with no message.
    bashOptions = [ "nounset" ];
    runtimeInputs = [
      pkgs.systemd
      pkgs.jq
      pkgs.xdg-utils
      pkgs.libnotify
    ];
    text = builtins.readFile ../nixbook-shell/src/scripts/kdeconnect/kdeconnect-browse.sh;
  };
in
{
  config = lib.mkIf cfg.desktopApps.enable {
    home.packages = [
      files
      pkgs.ntfs3g
      pkgs.gparted
    ];

    # Started with the session, hidden: its windows and dialogs open at once
    # (4 s from cold on totoro, for ~80 MB). Closing the last window hides it.
    systemd.user.services.dfiles = {
      Unit = {
        Description = "Dux Files, ready in the background";
        PartOf = [ "graphical-session.target" ];
        After = [ "graphical-session.target" ];
        # Not the login screen's session.
        ConditionUser = "!@system";
      };
      Service = {
        # Where the shell puts its colours: dfiles watches the folder, which
        # has to be there first.
        ExecStartPre = "${pkgs.coreutils}/bin/mkdir -p %C/dms";
        ExecStart = "${lib.getExe files} run --session --hidden --keep-running";
        Restart = "on-failure";
        RestartSec = 2;
        Slice = "app.slice";
      };
      Install.WantedBy = [ "graphical-session.target" ];
    };

    xdg.desktopEntries.kdeconnect-browse = {
      name = "Phone's files";
      exec = "${lib.getExe browsePhone} %u";
      mimeType = [ "x-scheme-handler/kdeconnect" ];
      noDisplay = true;
    };
    xdg.mimeApps.defaultApplications = lib.genAttrs [
      "x-scheme-handler/trash"
      "x-scheme-handler/sftp"
      "x-scheme-handler/smb"
      "application/zip"
      "application/x-tar"
      "application/x-compressed-tar"
      "application/x-xz-compressed-tar"
      "application/x-zstd-compressed-tar"
      "application/x-7z-compressed"
      "application/vnd.rar"
    ] (_: lib.mkDefault "dev.duxlabs.files.desktop");

    # More picture formats (webp, avif, heif…) for the Qt apps.
    home.sessionVariables.QT_PLUGIN_PATH =
      lib.concatMapStringsSep ":" (p: "${p}/${pkgs.qt6.qtbase.qtPluginPrefix}")
        [
          pkgs.kdePackages.kimageformats
          pkgs.kdePackages.qtimageformats
        ];
  };
}
