{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.customHomeManagerModules;
  # The touchpad's NumberPad on or off (hardware.asus-numberpad-driver in
  # profiles/totoro/default.nix): the driver watches its config file and
  # follows its `enabled` line.
  numberpadToggle = pkgs.writeShellScriptBin "asus-numberpad-toggle" ''
    f="''${XDG_CONFIG_HOME:-$HOME/.config}/asus-numberpad-driver/numberpad_dev"
    if [ ! -f "$f" ]; then
      echo "asus-numberpad-toggle: no $f (is asus-numberpad-driver running?)" >&2
      exit 1
    fi
    case "''${1:-toggle}" in
      on) new=1 ;;
      off) new=0 ;;
      toggle)
        if ${pkgs.gnugrep}/bin/grep -q '^enabled *= *1' "$f"; then new=0; else new=1; fi
        ;;
      *)
        echo "usage: asus-numberpad-toggle [on|off|toggle]" >&2
        exit 2
        ;;
    esac
    ${pkgs.gnused}/bin/sed -i "s/^enabled *=.*/enabled = $new/" "$f"
  '';
in
{
  config = lib.mkIf cfg.niriConfig.enable {
    home.packages = [ numberpadToggle ];
    programs.niri.settings.binds."Mod+Alt+N" = {
      hotkey-overlay.title = "Touchpad NumberPad on/off";
      action.spawn = [ "${numberpadToggle}/bin/asus-numberpad-toggle" ];
    };

    programs.niri.settings.outputs = lib.mkForce {
      "*" = {
        scale = 1.0;
        position = {
          x = 0;
          y = 0;
        };
      };
      "eDP-1" = {
        scale = 1.6;
        position = {
          x = 0;
          y = 755;
        };
      };
      "DP-8" = {
        mode = {
          width = 1920;
          height = 1080;
          refresh = 60.0;
        };
        position = {
          x = 1800;
          y = 230;
        };
      };
      "DP-9" = {
        mode = {
          width = 2560;
          height = 1440;
          refresh = 143.91;
        };
        # VRR while a video or a game shows (window-rules: variable-refresh-rate):
        # 24/30/60 fps no longer uneven on 144 Hz; the rest stays at 144 Hz.
        variable-refresh-rate = "on-demand";
        position = {
          x = 3720;
          y = 0;
        };
      };
      "DP-10" = {
        mode = {
          width = 1920;
          height = 1080;
          refresh = 144.0;
        };
        # VRR while a video or a game shows (window-rules: variable-refresh-rate):
        # 24/30/60 fps no longer uneven on 144 Hz; the rest stays at 144 Hz.
        variable-refresh-rate = "on-demand";
        position = {
          x = 1800;
          y = 0;
        };
      };
      "DP-11" = {
        mode = {
          width = 2560;
          height = 1440;
          refresh = 143.91;
        };
        # VRR while a video or a game shows (window-rules: variable-refresh-rate):
        # 24/30/60 fps no longer uneven on 144 Hz; the rest stays at 144 Hz.
        variable-refresh-rate = "on-demand";
        position = {
          x = 3720;
          y = 0;
        };
      };
    };

    # Pin apps to outputs
    programs.niri.settings.window-rules = lib.mkAfter [
      # Override the shared default column width (0.84 in niriConfig.nix) for
      # totoro. A catch-all rule placed after the shared ones wins in niri.
      {
        matches = [ { } ];
        default-column-width = {
          proportion = 0.84;
        };
      }
      # Apps that were on workspace 1 -> assign to main monitor (DP-9)
      # {
      #   matches = [ { app-id = "^thunderbird$"; } ];
      #   open-on-output = "eDP-1";
      # }
      {
        matches = [ { app-id = "^(discord-phoenix|vesktop)$"; } ];
        open-on-output = "eDP-1";
      }
      {
        matches = [ { app-id = "^Slack$"; } ];
        open-on-output = "eDP-1";
      }
      {
        matches = [ { title = "^Spotify Premium$"; } ];
        open-on-output = "eDP-1";
      }
      {
        matches = [ { app-id = "^spotify$"; } ];
        open-on-output = "eDP-1";
      }
      {
        matches = [ { app-id = "^signal$"; } ];
        open-on-output = "eDP-1";
      }
      # Apps that were on workspace 3 -> assign to secondary monitor (DP-10)
      {
        matches = [ { app-id = "^com\\.moonlight_stream\\.Moonlight$"; } ];
        open-on-output = "DP-9";
      }
      {
        matches = [ { app-id = "^mpv$"; } ];
        open-on-output = "DP-9";
      }
      {
        matches = [ { app-id = "^com\\.moonlight_stream\\.Moonlight$"; } ];
        open-on-output = "DP-11";
      }
      {
        matches = [ { app-id = "^mpv$"; } ];
        open-on-output = "DP-11";
      }
    ];
  };
}
