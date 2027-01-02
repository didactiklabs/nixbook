{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.customHomeManagerModules.kittyConfig;
  # One kitty for the terminals of Mod+Return, started with the session and
  # waiting without a window: a terminal opens in 0.03 s instead of 0.2 (and
  # more when memory is short and kitty was swapped out), for one process's
  # memory. Started by the compositor, not as a service: a switch would
  # restart that, and close every terminal. A group of its own: the shell
  # starts others with `-1` (btop) from its own environment.
  terminal = [
    "${pkgs.kitty}/bin/kitty"
    "--single-instance"
    "--instance-group=terminal"
  ];
  ready = terminal ++ [ "--start-as=hidden" ];
in
{
  options.customHomeManagerModules.kittyConfig = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to enable Kitty terminal emulator configuration.

        Kitty is a GPU-accelerated terminal emulator with tiling support.

        Configures:
          Appearance & behaviour:
            - Roboto Mono 10pt font, copy-on-select, no OS window close prompt
            - Cursor blink interval 0.5s, cursor trail effect with smooth decay
            - Bottom powerline tab bar (shown even for a single tab)
            - Splits layout only (kitty's built-in window splitting, no tmux needed)

          Keybindings:
            - Ctrl+Shift+S / Ctrl+Shift+Enter — vertical / horizontal split
            - Ctrl+Shift+W — close tab; Ctrl+Shift+←/→ — previous/next tab
            - Alt+←/→/↑/↓ — navigate between splits
            - Shift+←/→/↑/↓ — move/reorder splits

          Compositor integration (spawn kitty on Mod+Return; one process
          for these terminals, started with the session so that they open
          at once):
            - Niri: Mod+Return bind
            - Sway: terminal = kitty, Mod4+Return keybind

          Shell integration:
            - Zsh integration enabled inside kitty
            - `ssh` aliased to TERM=xterm-256color inside kitty (fixes remote terms)
            - `sshs` alias uses kitty+kitten ssh for seamless remote kitty sessions

          VSCode integration:
            - Sets kitty as the external terminal (terminal.external.linuxExec)
      '';
    };
  };
  config = lib.mkIf cfg.enable {
    programs = {
      kitty = {
        enable = true;
        shellIntegration = {
          enableZshIntegration = true;
        };
        settings = {
          shell = "${pkgs.zsh}/bin/zsh";
          copy_on_select = true;
          font_size = lib.mkForce "10.0";
          font_family = "Roboto Mono";
          confirm_os_window_close = 0;
          # Its watcher looks at the whole Nix store (this file is a link
          # into it): woken by every file a build writes, 13 minutes of CPU in
          # a day. Home Manager and the shell's theme say when to reload
          # (SIGUSR1).
          auto_reload_config = "-1";
          cursor_blink_interval = "0.5";
          mouse_hide_wait = "3.0";

          # Tab bar configuration
          tab_bar_edge = "bottom";
          tab_bar_style = "powerline";
          tab_powerline_style = "round";
          tab_title_template = "{title}{' :{}:'.format(num_windows) if num_windows > 1 else ''}";
          tab_bar_min_tabs = 1; # Show tab bar even with single tab

          # Cursor trail effect
          cursor_trail = 1;
          cursor_trail_decay = "0.1 0.8";
          enabled_layouts = "splits";
        };

        keybindings = {
          # Tab management
          "ctrl+shift+s" = "launch --location=vsplit --cwd=current";
          "ctrl+shift+enter" = "launch --location=hsplit --cwd=current";
          "ctrl+shift+w" = "close_tab";
          "ctrl+shift+right" = "next_tab";
          "ctrl+shift+left" = "previous_tab";

          # Window/split navigation
          "alt+left" = "neighboring_window left";
          "alt+right" = "neighboring_window right";
          "alt+up" = "neighboring_window up";
          "alt+down" = "neighboring_window down";

          # Move/reorder split windows
          "shift+left" = "move_window left";
          "shift+right" = "move_window right";
          "shift+up" = "move_window up";
          "shift+down" = "move_window down";
        };
      };
      zsh = {
        shellAliases = {
          sshs = ''
            sshs --template "kitty +kitten ssh {{#if user}}{{user}}@{{/if}}{{destination}}{{#if port}} -p{{port}}{{/if}}"
          '';
        };
        initContent = ''
          [[ "$TERM" == "xterm-kitty" ]] && alias ssh="TERM=xterm-256color ssh"
        '';
      };
      vscode = {
        profiles.default.userSettings = {
          "terminal.external.linuxExec" = "kitty";
        };
      };
      niri = {
        settings = {
          spawn-at-startup = [ { command = ready; } ];
          binds = {
            "Mod+Return".hotkey-overlay.title = "Terminal (kitty)";
            "Mod+Return".action.spawn = terminal;
          };
        };
      };
    };
    wayland.windowManager.sway = {
      config = {
        terminal = "${pkgs.kitty}/bin/kitty";
        startup = [ { command = lib.escapeShellArgs ready; } ];
        keybindings = {
          "Mod4+Return" = "exec ${lib.escapeShellArgs terminal}";
        };
      };
    };
  };
}
