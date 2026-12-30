{
  pkgs,
  lib,
  config,
  ...
}:
let
  sources = import ../../../npins;
  # Use the `fromSource` output: the `default`/`prebuilt` outputs download a
  # release binary whose fixed-output hash is currently broken upstream.
  # globalprotect-openconnect =
  #   (import sources.flake-compat {
  #     src = sources.globalprotect-openconnect;
  #   }).defaultNix.packages.${pkgs.stdenv.hostPlatform.system}.fromSource;
  inherit (pkgs.customPkgs) moonfin pear-desktop;
in
{
  imports = [
    ./gitConfig.nix
    ../../totoro/khoa/niriConfig.nix
    ./niriConfig.nix
    ./nixvimConfig.nix
    ./gojiConfig.nix
    ../../totoro/khoa/thunderbirdConfig.nix
    ./jiraWorklog.nix
    ../../totoro/khoa/nixbookShellConfig.nix
  ];
  home.packages = [
    # (Anki comes with desktopApps.)
    pkgs.moonlight-qt
    (config.customHomeManagerModules.nixbookShellConfig.electronA11y pkgs.slack "slack")
    pkgs.openfortivpn
    pkgs.jira-cli-go
    pkgs.zoom-us
    pkgs.element-desktop
    # globalprotect-openconnect
    moonfin
    (config.customHomeManagerModules.nixbookShellConfig.electronA11y pear-desktop "pear-desktop")
  ];
  programs = {
    go = {
      enable = true;
      env.GOPATH = lib.mkForce "${config.home.homeDirectory}/.local/go";
    };
    zsh = {
      shellAliases = {
        # Its settings on stdin: sudo writes a command's arguments (the
        # password was one) to the journal.
        vpn-humboldt = ''printf 'host = %s\nport = %s\nusername = %s\npassword = %s\n' "$(rbw get Humboldt -f url)" "$(rbw get Humboldt -f port)" "$(rbw get Humboldt -f username)" "$(rbw get Humboldt)" | sudo openfortivpn -c /dev/stdin'';
      };
    };
  };
  customHomeManagerModules = {
    cliTools.enable = true;
    devTools.enable = true;
    ocmConfig.enable = true;
    fontConfig.enable = true;
    gitConfig.enable = true;
    gtkConfig.enable = true;
    sshConfig.enable = true;
    starship.enable = true;
    niriConfig.enable = true;
    fastfetchConfig.enable = true;
    desktopApps.enable = true;
    kubeTools.enable = true;
    kubeConfig.rpcu.enable = true;
    nixvimConfig.enable = true;
    gojiConfig.enable = true;
    atuinConfig.didactiklabs.enable = true;
    kittyConfig.enable = true;
    zshConfig.enable = true;
    kubeswitchConfig.enable = true;
    # Input methods cycled with Ctrl+Space: French/AZERTY (base, matches the
    # physical key caps) → Vietnamese (Lotus) → Japanese (Mozc).
    fcitx5Config = {
      enable = true;
      addons = with pkgs; [
        fcitx5-mozc-ut
        fcitx5-gtk
      ];
      inputMethods = [
        "keyboard-fr"
        "lotus"
        "mozc"
      ];
      defaultLayout = "fr";
      defaultIM = "keyboard-fr";
      lotus = true;
    };
    thunderbirdConfig.enable = false;
    opencodeConfig.enable = true;
    zenBrowserConfig.enable = true;
    rtk = {
      enable = true;
    };
    nixbookShellConfig = {
      enable = true;
    };
    rbwConfig = {
      enable = true;
      email = "vhvictorhang@gmail.com";
      baseUrl = "https://pass.bealv.io";
    };
  };
}
