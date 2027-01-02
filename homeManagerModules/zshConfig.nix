{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.customHomeManagerModules.zshConfig;
  common = import ./commonShellConfig.nix { inherit pkgs; };
  # The tools' zsh scripts, made at build time instead of at each start.
  init = import ./zshInit.nix { inherit pkgs lib config; };
  inherit (config.programs) starship;
in
{
  options.customHomeManagerModules.zshConfig = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to enable Zsh with full shell integrations and common tooling.

        Enables programs.zsh with:
          - oh-my-zsh-style defaults (keybindings, completion menu, dir options)
            without oh-my-zsh itself, to keep shell startup fast
          - zsh-syntax-highlighting (nixpkgs) — real-time command colouring
          - zsh-bat plugin — replaces `cat` output with bat syntax highlighting
          - Autosuggestions (fish-style inline suggestions)
          - any-nix-shell integration: preserves the Zsh shell inside `nix shell`
            and `nix develop` environments instead of dropping to bash

        Shell integrations (from commonShellConfig):
          - atuin    — shell history search/sync (up-arrow disabled, manual Ctrl-R)
          - yazi     — terminal file manager (y alias)
          - zoxide   — smarter `cd` replacement (cd aliased to `z`)
          - fzf      — fuzzy finder with tmux integration
          - eza      — modern `ls` replacement
          - direnv   — per-directory environment loading (nix-direnv enabled)

        Common packages installed: ginx, trippy, any-nix-shell, duf, sd, viddy, witr,
        dgop, devenv (see commonShellConfig.nix for the full list).

        Common aliases: ks=kswitch, watch=viddy, y=yazi, top=dgop, df=duf, cd=z,
        neofetch=fastfetch, gfix/gfeat/gchore (goji shortcuts).
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = common.commonPackages;
    programs = common.commonPrograms // {
      atuin = {
        enableZshIntegration = false; # sourced below
        flags = [ "--disable-up-arrow" ];
      };
      yazi = common.commonPrograms.yazi // {
        enableZshIntegration = true;
      };
      zoxide = common.commonPrograms.zoxide // {
        enableZshIntegration = false; # sourced below
      };
      fzf = common.commonPrograms.fzf // {
        enableZshIntegration = true;
        historyWidget.zsh.command = "";
      };
      eza = common.commonPrograms.eza // {
        enableZshIntegration = true;
      };
      direnv = common.commonPrograms.direnv // {
        enableZshIntegration = false; # sourced below
      };
      zsh = {
        # Emacs keys (Ctrl+A/E/K/U/W…), as oh-my-zsh set them: without an explicit
        # keymap zsh picks vi mode whenever $EDITOR/$VISUAL contains "vi" (nvim),
        # and Ctrl+A then just inserts ^A.
        defaultKeymap = "emacs";
        autosuggestion.enable = true;
        # nixpkgs' zsh-syntax-highlighting (0.8.0), sourced by home-manager at
        # the very end of .zshrc, after every widget is defined, as upstream
        # requires.
        syntaxHighlighting = {
          enable = true;
          package = init.compiled pkgs.zsh-syntax-highlighting;
        };
        # The completion dump is keyed on the store paths of the Nix profiles
        # (resolved without forking), so it is rebuilt exactly when a profile
        # generation changes and `compinit -C` can skip the fpath scan and the
        # compaudit check on every other start.
        completionInit = ''
          autoload -U compinit
          () {
            local dir="''${XDG_CACHE_HOME:-$HOME/.cache}/zsh" key= p
            for p in ''${(z)NIX_PROFILES}; do key+="''${''${p:A:t}[1,8]}"; done
            local dump="$dir/zcompdump-$ZSH_VERSION-$key"
            if [[ ! -e $dump ]]; then
              [[ -d $dir ]] || mkdir -p "$dir"
              rm -f "$dir"/zcompdump-*(N)
            fi
            compinit -C -d "$dump"
            # Compiled once, aside: the next starts read it faster.
            if [[ ! -e $dump.zwc ]]; then
              { zcompile "$dump.$$.zwc" "$dump" && mv -f "$dump.$$.zwc" "$dump.zwc" } &>/dev/null &!
            fi
          }
        '';
        plugins = [
          {
            # will source zsh-autosuggestions.plugin.zsh
            name = "zsh-bat";
            src = pkgs.fetchFromGitHub {
              owner = "fdellwing";
              repo = "zsh-bat";
              rev = "467337613c1c220c0d01d69b19d2892935f43e9f";
              sha256 = "sha256-TTuYZpev0xJPLgbhK5gWUeGut0h7Gi3b+e00SzFvSGo=";
            };
          }
        ];
        enable = true;
        shellAliases = common.commonShellAliases;
        initContent = lib.mkMerge [
          # After compinit, as Home Manager places it.
          (lib.mkOrder 851 "source ${init.zoxide}/init.zsh")
          ''
            ${common.anyNixShellInit "zsh"}
            # any-nix-shell's precmd forks nix-shell-info + sed on every prompt, but it only
            # prints something inside a nix shell; skip it everywhere else.
            functions[__any_nix_shell_precmd]=$functions[precmd]
            precmd() {
              if [[ -n $IN_NIX_SHELL$IN_NIX_RUN ]]; then
                __any_nix_shell_precmd
              else
                RPROMPT=
              fi
            }

            # The parts of oh-my-zsh's lib we actually used, without its ~65ms startup cost.
            setopt auto_cd auto_pushd pushd_ignore_dups pushdminus
            setopt complete_in_word always_to_end auto_menu interactive_comments
            unsetopt menu_complete flow_control

            zstyle ':completion:*' matcher-list 'm:{[:lower:][:upper:]}={[:upper:][:lower:]}' 'r:|=*' 'l:|=* r:|=*'
            zstyle ':completion:*:*:*:*:*' menu select
            zstyle ':completion:*' special-dirs true
            zstyle ':completion:*' list-colors "''${(s.:.)LS_COLORS}"
            zstyle ':completion:*' use-cache yes
            zstyle ':completion:*' cache-path "''${XDG_CACHE_HOME:-$HOME/.cache}/zsh"

            # Up/Down: search history for lines starting with what's already typed
            autoload -U up-line-or-beginning-search down-line-or-beginning-search edit-command-line
            zle -N up-line-or-beginning-search
            zle -N down-line-or-beginning-search
            zle -N edit-command-line
            # The usual keys, as every terminal describes them (terminfo, like
            # bash and most distributions' zsh setup): Home, End, Insert,
            # Delete, Backspace, Page Up/Down, Ctrl+arrows by word, Shift+Tab;
            # Up/Down search the history for what's already typed. While a
            # line is edited the terminal is in application mode (smkx), the
            # mode terminfo's codes are for. The fixed codes after are the
            # common ones, for a terminal whose terminfo lacks a key.
            typeset -g -A key
            key[Home]="''${terminfo[khome]}"
            key[End]="''${terminfo[kend]}"
            key[Insert]="''${terminfo[kich1]}"
            key[Backspace]="''${terminfo[kbs]}"
            key[Delete]="''${terminfo[kdch1]}"
            key[Up]="''${terminfo[kcuu1]}"
            key[Down]="''${terminfo[kcud1]}"
            key[Left]="''${terminfo[kcub1]}"
            key[Right]="''${terminfo[kcuf1]}"
            key[PageUp]="''${terminfo[kpp]}"
            key[PageDown]="''${terminfo[knp]}"
            key[Shift-Tab]="''${terminfo[kcbt]}"
            key[Control-Left]="''${terminfo[kLFT5]}"
            key[Control-Right]="''${terminfo[kRIT5]}"
            key[Control-Delete]="''${terminfo[kDC5]}"
            [[ -n "''${key[Home]}" ]] && bindkey -- "''${key[Home]}" beginning-of-line
            [[ -n "''${key[End]}" ]] && bindkey -- "''${key[End]}" end-of-line
            [[ -n "''${key[Insert]}" ]] && bindkey -- "''${key[Insert]}" overwrite-mode
            [[ -n "''${key[Backspace]}" ]] && bindkey -- "''${key[Backspace]}" backward-delete-char
            [[ -n "''${key[Delete]}" ]] && bindkey -- "''${key[Delete]}" delete-char
            [[ -n "''${key[Up]}" ]] && bindkey -- "''${key[Up]}" up-line-or-beginning-search
            [[ -n "''${key[Down]}" ]] && bindkey -- "''${key[Down]}" down-line-or-beginning-search
            [[ -n "''${key[Left]}" ]] && bindkey -- "''${key[Left]}" backward-char
            [[ -n "''${key[Right]}" ]] && bindkey -- "''${key[Right]}" forward-char
            [[ -n "''${key[PageUp]}" ]] && bindkey -- "''${key[PageUp]}" beginning-of-buffer-or-history
            [[ -n "''${key[PageDown]}" ]] && bindkey -- "''${key[PageDown]}" end-of-buffer-or-history
            [[ -n "''${key[Shift-Tab]}" ]] && bindkey -- "''${key[Shift-Tab]}" reverse-menu-complete
            [[ -n "''${key[Control-Left]}" ]] && bindkey -- "''${key[Control-Left]}" backward-word
            [[ -n "''${key[Control-Right]}" ]] && bindkey -- "''${key[Control-Right]}" forward-word
            [[ -n "''${key[Control-Delete]}" ]] && bindkey -- "''${key[Control-Delete]}" kill-word
            if (( ''${+terminfo[smkx]} && ''${+terminfo[rmkx]} )); then
              autoload -Uz add-zle-hook-widget
              function zle_application_mode_start { echoti smkx }
              function zle_application_mode_stop { echoti rmkx }
              add-zle-hook-widget -Uz zle-line-init zle_application_mode_start
              add-zle-hook-widget -Uz zle-line-finish zle_application_mode_stop
            fi
            bindkey '^[[A' up-line-or-beginning-search
            bindkey '^[OA' up-line-or-beginning-search
            bindkey '^[[B' down-line-or-beginning-search
            bindkey '^[OB' down-line-or-beginning-search
            bindkey '^[[1;5C' forward-word
            bindkey '^[[1;5D' backward-word
            bindkey '^[[3;5~' kill-word
            bindkey '^[[3~' delete-char
            bindkey '^[[H' beginning-of-line
            bindkey '^[OH' beginning-of-line
            bindkey '^[[F' end-of-line
            bindkey '^[OF' end-of-line
            bindkey '^[[Z' reverse-menu-complete
            bindkey ' ' magic-space
            bindkey '^x^e' edit-command-line

            alias -g ...='../..'
            alias -g ....='../../..'
            alias -g .....='../../../..'
            alias -- -='cd -'
            alias md='mkdir -p'
          ''
          (lib.mkIf starship.enable ''
            if [[ "$TERM" != "dumb" && "$TERM" != "linux" ]]; then
              source ${init.starship}/init.zsh
            fi
          '')
          ''
            source ${init.direnv}/init.zsh
            if [[ $options[zle] = on ]]; then
              source ${init.atuin}/init.zsh
            fi
          ''
        ];
      };
    };
  };
}
