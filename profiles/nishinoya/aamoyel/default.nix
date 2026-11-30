{
  pkgs,
  lib,
  config,
  ...
}:
let
in
{
  imports = [
    ./gitConfig.nix
    ./kanshiConfig.nix
    ./niriConfig.nix
  ];
  home.packages = [
    pkgs.sdl3
    pkgs.moonlight-qt
    pkgs.immich-go
    pkgs.google-chrome
    pkgs.gitkraken
    (config.customHomeManagerModules.nixbookShellConfig.electronA11y pkgs.slack "slack")
    pkgs.oapi-codegen
    pkgs.spotify
    pkgs.customPkgs.moonfin
    pkgs.customPkgs.cerbos
    pkgs.fluxcd-operator-mcp
  ];

  xdg.mimeApps.defaultApplications = {
    "text/html" = "google-chrome.desktop";
    "x-scheme-handler/http" = "google-chrome.desktop";
    "x-scheme-handler/https" = "google-chrome.desktop";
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
    swayConfig.enable = false;
    niriConfig.enable = true;
    fastfetchConfig.enable = true;
    desktopApps.enable = true;
    vscode.enable = true;
    kubeTools.enable = true;
    kubeConfig = {
      didactiklabs.enable = true;
      logicmg.enable = true;
      rpcu.enable = true;
    };
    nixvimConfig.enable = true;
    gojiConfig.enable = true;
    atuinConfig.didactiklabs.enable = true;
    kittyConfig.enable = true;
    zshConfig.enable = true;
    kubeswitchConfig.enable = true;
    fcitx5Config.enable = true;
    nixbookShellConfig = {
      enable = true;
      # No dock (was dmsConfig.showDock = false). Pinned here, so locked in
      # the shell's menu: remove it to manage the dock from the menu.
      settings.dock.enable = false;
    };
  };
}
