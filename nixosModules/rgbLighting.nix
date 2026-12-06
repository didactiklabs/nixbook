{
  config,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.customNixOSModules.rgbLighting;
  openrgb = config.services.hardware.openrgb;

  deviceModule = lib.types.submodule {
    options = {
      mode = lib.mkOption {
        type = lib.types.str;
        default = "off";
        example = "breathing";
        description = ''
          OpenRGB mode, as `openrgb --list-detailed` lists it for the device
          (`off`, `static`, `direct`, `breathing`, `rainbow`, `spectrum cycle`…;
          any case). `off` works on every device: one without an Off mode
          (MSI's B450 boards have only Direct) is set to black instead.
        '';
      };
      colors = lib.mkOption {
        type = lib.types.listOf (lib.types.strMatching "[0-9A-Fa-f]{6}|random");
        default = [ ];
        example = [
          "FF0000"
          "00AAFF"
        ];
        description = ''
          Colours as RRGGBB (or `random`). With more LEDs than colours, the
          last colour fills the rest. Empty: the mode's own colours.
        '';
      };
      brightness = lib.mkOption {
        type = lib.types.nullOr (lib.types.ints.between 0 100);
        default = null;
        description = "Brightness in percent, when the mode supports it.";
      };
      speed = lib.mkOption {
        type = lib.types.nullOr (lib.types.ints.between 0 100);
        default = null;
        description = "Effect speed in percent, when the mode supports it.";
      };
      zone = lib.mkOption {
        type = lib.types.nullOr lib.types.ints.unsigned;
        default = null;
        description = "Only this zone of the device (index from `openrgb --list-detailed`); null: every zone.";
      };
    };
  };

  deviceArgs =
    d:
    lib.optionals (d.zone != null) [
      "--zone"
      (toString d.zone)
    ]
    ++ [
      "--mode"
      d.mode
    ]
    ++ lib.optionals (d.colors != [ ]) [
      "--color"
      (lib.concatStringsSep "," d.colors)
    ]
    ++ lib.optionals (d.brightness != null) [
      "--brightness"
      (toString d.brightness)
    ]
    ++ lib.optionals (d.speed != null) [
      "--speed"
      (toString d.speed)
    ];

  applyScript = pkgs.writeShellApplication {
    name = "rgb-lighting-apply";
    runtimeInputs = [
      openrgb.package
      pkgs.gnugrep
      pkgs.coreutils
    ];
    text = ''
      # OpenRGB's CLI exits 0 whatever happens (and 1 after a success), so its
      # output is what tells: "Error: …" lines.
      conf=''${RUNTIME_DIRECTORY:-$(mktemp -d)}
      cli() {
        HOME=$conf openrgb --config "$conf" --client 127.0.0.1:${toString openrgb.server.port} "$@" 2>&1 \
          | grep -v '\[Dialog'
      }

      # The server finds the devices a few seconds after it starts.
      wanted=(${lib.escapeShellArgs (lib.attrNames cfg.devices)})
      for _ in $(seq 60); do
        list=$(cli --list-devices || true)
        missing=0
        for name in "''${wanted[@]}"; do
          grep -qF ": $name" <<<"$list" || missing=1
        done
        [ "$missing" = 0 ] && break
        sleep 1
      done

      failed=0
      apply() {
        local name=$1 out
        shift
        out=$(cli --device "$name" "$@" || true)
        if grep -q "Mode 'off' not available" <<<"$out"; then
          # No Off mode: black in Direct (else Static) does the same.
          out=$(cli --device "$name" --mode direct --color 000000 || true)
          grep -q "not available" <<<"$out" \
            && out=$(cli --device "$name" --mode static --color 000000 || true)
        fi
        if grep -q '^Error' <<<"$out"; then
          echo "$name: $out" >&2
          failed=1
        else
          echo "$name: $*"
        fi
      }
      ${lib.concatStringsSep "\n" (
        lib.mapAttrsToList (name: d: "apply ${lib.escapeShellArgs ([ name ] ++ deviceArgs d)}") cfg.devices
      )}
      exit "$failed"
    '';
  };
in
{
  options.customNixOSModules.rgbLighting = {
    enable = lib.mkEnableOption ''
      RGB lighting control through OpenRGB: its server (so the `openrgb`
      window can change the lights live) and the settings of `devices`,
      applied at boot and at each switch. What the window changes lasts until
      the next boot or switch.

      The lights' state lives in the hardware: under another OS on the same
      machine (Windows) they keep what this set until that OS's own tool
      changes them'';

    devices = lib.mkOption {
      type = lib.types.attrsOf deviceModule;
      default = { };
      example = lib.literalExpression ''
        {
          "ASUS TUF Radeon RX 6800 XT Gaming OC".mode = "off";
          "MSI B450 TOMAHAWK MAX II (MS-7C02)" = {
            mode = "direct";
            colors = [ "200010" ];
          };
        }
      '';
      description = ''
        Lighting per device, keyed by the name `openrgb --list-devices` prints
        (or 3+ characters of it). Devices not listed are left as they are.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    services.hardware.openrgb.enable = true;

    systemd.services.rgb-lighting = lib.mkIf (cfg.devices != { }) {
      description = "Apply the RGB lighting settings";
      requires = [ "openrgb.service" ];
      after = [ "openrgb.service" ];
      # Applied again when the server restarts (it detects the devices anew).
      partOf = [ "openrgb.service" ];
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        DynamicUser = true;
        RuntimeDirectory = "rgb-lighting";
        ExecStart = lib.getExe applyScript;
        TimeoutStartSec = 120;
      };
    };
  };
}
