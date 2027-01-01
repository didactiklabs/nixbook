{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.customHomeManagerModules.opencodeConfig;
in
{
  options.customHomeManagerModules.opencodeConfig = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to enable OpenCode AI coding assistant configuration.

        OpenCode is an AI-powered terminal coding assistant that supports
        multiple LLM providers through a plugin system.

        This configuration enables programs.opencode with two authentication
        plugins:
          - opencode-gemini-auth       — Google Gemini OAuth authentication
          - opencode-anthropic-oauth   — Anthropic Claude OAuth authentication

        When enabled, other modules integrate with OpenCode:
          - rtkConfig: runs `rtk init -g --opencode` to wire up the RTK
            auto-rewrite hook for token optimisation
          - goji.nix: goji-ai uses `opencode run` to generate commit messages

        Requires `opencode auth login` after activation to authenticate with
        a provider.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    programs.opencode = {
      enable = true;
      settings = {
        plugin = [
          "opencode-gemini-auth"
          "opencode-claude-auth@latest"
          "opencode-openai-codex-auth@latest"
        ];
      };
      # OpenCode 2 reads cli.json, its own file, and ignores tui.json, where
      # stylix names its theme.
      tui = lib.mkForce { };
    };
    # So the theme is named there, once: what you change in OpenCode stays.
    home.activation.opencodeTheme = lib.mkIf (config.programs.opencode.themes ? stylix) (
      lib.hm.dag.entryAfter [ "writeBoundary" ] ''
        opencodeCli="${config.xdg.configHome}/opencode/cli.json"
        if [ ! -e "$opencodeCli" ]; then
          run mkdir -p "''${opencodeCli%/*}"
          run install -m 600 ${
            pkgs.writeText "opencode-cli.json" (
              builtins.toJSON {
                "$schema" = "https://opencode.ai/v2/cli.json";
                theme.name = "stylix";
              }
            )
          } "$opencodeCli"
        fi
      ''
    );
  };
}
