# The Linux desktop's shell keys on macOS (KEYBINDS.md, "macOS shell keys"):
# what nixbook-shell does on niri's Mod+W, Mod+L, Mod+N, Print… done with
# macOS's own tools, on the same chords with Option as Mod (OmniWM's). The
# launcher (Option+D) and the clipboard history (Option+Q) are OmniWM's
# command palette (omniwmConfig.nix); OmniWM can't run a command on a key,
# so these go through skhd (Home Manager's services.skhd, a launchd agent).
#
# skhd needs Accessibility (System Settings > Privacy & Security), granted
# once to its binary: a new skhd version is a new store path, to allow again.
# The power menu's Log out / Restart / Shut down ask macOS for "System
# Events" once (Automation).
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.customHomeManagerModules.macosShellKeys;
  choose = lib.getExe pkgs.choose-gui;
  desktoppr = lib.getExe pkgs.desktoppr;
  # "~/x" → "$HOME/x", quoted for the shell.
  home =
    d:
    if lib.hasPrefix "~/" d then
      ''"$HOME"/${lib.escapeShellArg (lib.removePrefix "~/" d)}''
    else
      lib.escapeShellArg d;
  dirs = lib.concatMapStringsSep " " home cfg.wallpaperDirs;

  # Option+W: the wallpapers by name (folder/file), the one picked on every
  # screen. Nothing picked (Escape): nothing changes.
  wallpaperPicker = pkgs.writeShellScript "nixbook-wallpaper-picker" ''
    set -u
    # "folder<TAB>file inside it", one per wallpaper.
    list=$(for d in ${dirs}; do
      [ -d "$d" ] || continue
      /usr/bin/find "$d" -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' \
        -o -iname '*.heic' -o -iname '*.webp' -o -iname '*.tiff' \) 2>/dev/null | /usr/bin/sort |
        while IFS= read -r f; do printf '%s\t%s\n' "$d" "''${f#"$d"/}"; done
    done)
    [ -n "$list" ] || { /usr/bin/osascript -e 'display notification "No wallpapers in ${lib.concatStringsSep ", " cfg.wallpaperDirs}" with title "Wallpaper"'; exit 0; }
    pick=$(printf '%s\n' "$list" | /usr/bin/cut -f2 | ${choose}) || exit 0
    [ -n "$pick" ] || exit 0
    dir=$(printf '%s\n' "$list" | /usr/bin/awk -F'\t' -v p="$pick" '$2 == p { print $1; exit }')
    exec ${desktoppr} "$dir/$pick"
  '';

  # Option+L: niri's session screen. Lock = the screen off, which locks at
  # once (macOS's default "Require password immediately").
  powerMenu = pkgs.writeShellScript "nixbook-power-menu" ''
    pick=$(printf '%s\n' "Lock" "Sleep" "Log out" "Restart" "Shut down" | ${choose}) || exit 0
    case "$pick" in
      "Lock") exec /usr/bin/pmset displaysleepnow ;;
      "Sleep") exec /usr/bin/pmset sleepnow ;;
      "Log out") exec /usr/bin/osascript -e 'tell application "System Events" to log out' ;;
      "Restart") exec /usr/bin/osascript -e 'tell application "System Events" to restart' ;;
      "Shut down") exec /usr/bin/osascript -e 'tell application "System Events" to shut down' ;;
    esac
  '';

  # Print (a PC keyboard's Print Screen reaches macOS as F13): a region,
  # saved like nixbook-shell's (screenSnip.savePath) and put in the clipboard.
  screenshot = pkgs.writeShellScript "nixbook-screenshot" ''
    dir=${home cfg.screenshotDir}
    /bin/mkdir -p "$dir"
    file="$dir/Screenshot-$(/bin/date +%Y-%m-%d-%H-%M-%S).png"
    /usr/sbin/screencapture -i "$file" || exit 0
    [ -f "$file" ] || exit 0
    /usr/bin/osascript -e "set the clipboard to (read (POSIX file \"$file\") as «class PNGf»)"
  '';

  # Notification Centre's own shortcut (symbolic hotkey 163) set to Option+N:
  # macOS opens it, nothing else can. -dict-add changes that one entry only.
  # parameters: the character ('n'), the key code (kVK_ANSI_N, the same key
  # on AZERTY), the modifiers (Option).
  notificationKey = ''
    /usr/bin/defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add 163 \
      '<dict><key>enabled</key><true/><key>value</key><dict><key>parameters</key><array><integer>110</integer><integer>45</integer><integer>524288</integer></array><key>type</key><string>standard</string></dict></dict>'
    /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u || true
  '';
in
{
  options.customHomeManagerModules.macosShellKeys = {
    enable = lib.mkEnableOption "the Linux desktop's shell keys on macOS (wallpaper picker, power menu, Notification Centre, screenshots)";
    wallpaperDirs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ "~/Pictures/Wallpapers" ];
      description = "Folders the wallpaper picker (Option+W) lists, searched recursively.";
    };
    screenshotDir = lib.mkOption {
      type = lib.types.str;
      default = "~/Pictures/Screenshots";
      description = "Where Print (F13) saves a region screenshot (also put in the clipboard).";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      (lib.hm.assertions.assertPlatform "customHomeManagerModules.macosShellKeys" pkgs
        lib.platforms.darwin
      )
    ];

    services.skhd = {
      enable = true;
      config = ''
        alt - w : ${wallpaperPicker}
        alt - l : ${powerMenu}
        alt - escape : /usr/bin/open -b com.apple.systempreferences
        f13 : ${screenshot}
        shift - f13 : /usr/bin/open -b com.apple.screenshot.launcher
      '';
    };

    # skhd reads its config at start: a new one (a switch) is reloaded.
    home.activation.skhdReload = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      run ${lib.getExe pkgs.skhd} --reload 2>/dev/null || true
    '';
    home.activation.notificationCentreKey = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run ${pkgs.writeShellScript "notification-centre-key" notificationKey}
    '';
  };
}
