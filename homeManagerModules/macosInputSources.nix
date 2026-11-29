# fcitx5Config's counterpart on macOS: Japanese typing (fcitx5's Mozc) with
# macOS's own Japanese input method, nothing to install, and Ctrl+Space
# cycling through the input sources as fcitx5's trigger key does on Linux
# (KEYBINDS.md, "macOS shell keys").
#
# The sources are turned on through macOS's Text Input Sources API at each
# activation (macosInputSources/macos-input-sources.c), as System Settings >
# Keyboard > Input Sources does: in the menu at once, no logout. It only adds:
# the keyboard layout and any source added by hand stay, and one removed by
# hand comes back at the next switch while it is listed here.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.customHomeManagerModules.macosInputSources;

  tool = pkgs.stdenv.mkDerivation {
    pname = "macos-input-sources";
    version = "1";
    src = ./macosInputSources;
    buildPhase = ''
      runHook preBuild
      $CC -O2 -Wall -o macos-input-sources macos-input-sources.c -framework Carbon
      runHook postBuild
    '';
    installPhase = ''
      runHook preInstall
      install -Dm755 macos-input-sources $out/bin/macos-input-sources
      runHook postInstall
    '';
    meta = {
      description = "Turn on macOS input sources by id (Text Input Sources API)";
      platforms = lib.platforms.darwin;
      mainProgram = "macos-input-sources";
    };
  };

  ids = lib.optional cfg.japanese "com.apple.inputmethod.Kotoeri.RomajiTyping.Japanese" ++ cfg.extra;

  # Symbolic hotkeys 61 (next input source) and 60 (previous): -dict-add
  # changes those entries only. parameters: the character (space), the key
  # code (kVK_Space), the modifiers (Control; Control+Shift). macOS's
  # defaults are Control+Option+Space and Control+Space.
  hotkey = n: mods: ''
    /usr/bin/defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add ${toString n} \
      '<dict><key>enabled</key><true/><key>value</key><dict><key>parameters</key><array><integer>32</integer><integer>49</integer><integer>${toString mods}</integer></array><key>type</key><string>standard</string></dict></dict>'
  '';
  switchKeys = pkgs.writeShellScript "input-source-keys" ''
    ${hotkey 61 262144}
    ${hotkey 60 393216}
    /System/Library/PrivateFrameworks/SystemAdministration.framework/Resources/activateSettings -u || true
  '';
in
{
  options.customHomeManagerModules.macosInputSources = {
    enable = lib.mkEnableOption "input sources on macOS (Japanese, Ctrl+Space to switch), fcitx5Config's counterpart";
    japanese = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        macOS's Japanese input method, Romaji typing, in Hiragana mode (what
        fcitx5's Mozc is on Linux): type in romaji, Space converts, Return
        commits. Its preferences (live conversion, punctuation…) are in
        System Settings > Keyboard > Input Sources > Japanese.
      '';
    };
    extra = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "com.apple.keylayout.ABC" ];
      description = ''
        More input sources to turn on, by id. `macos-input-sources list` on
        the Mac prints every installed one with its id.
      '';
    };
    ctrlSpace = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Control+Space selects the next input source (through every one, as
        fcitx5's trigger key), Control+Shift+Space the previous one: macOS's
        own shortcuts (Keyboard Shortcuts > Input Sources), rebound. Off:
        macOS's defaults (Control+Space the previous, Control+Option+Space
        the next).
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      (lib.hm.assertions.assertPlatform "customHomeManagerModules.macosInputSources" pkgs
        lib.platforms.darwin
      )
    ];

    home.packages = [ tool ];

    # Never fails the switch: an unknown id (another macOS version) is said.
    home.activation.macosInputSources = lib.hm.dag.entryAfter [ "writeBoundary" ] (
      lib.optionalString (ids != [ ]) ''
        run ${lib.getExe tool} enable ${lib.escapeShellArgs ids} \
          || warnEcho "macosInputSources: some input sources could not be turned on"
      ''
      + lib.optionalString cfg.ctrlSpace ''
        run ${switchKeys}
      ''
    );
  };
}
