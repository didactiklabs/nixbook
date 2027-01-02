{
  pkgs,
  lib,
  config,
  ...
}:
let
  inherit (pkgs.customPkgs) actual-budget discord-phoenix mangabox;
in
{
  imports = [
    ./gitConfig.nix
    ./config.nix
    ./niriConfig.nix
    ./thunderbirdConfig.nix
    ./nixbookShellConfig.nix
  ];
  home.packages = [
    (config.customHomeManagerModules.nixbookShellConfig.electronA11y pkgs.slack "slack")
    pkgs.moonlight-qt
    # Discord at a fraction of Vesktop's memory and CPU, for reading and
    # writing; Vesktop stays for calls and DAI.
    discord-phoenix
    # (Anki, with AnkiConnect and the shell's add-on, comes with desktopApps.)
    # The romaji of Japanese the shell didn't write (songs, window titles,
    # dates) under it, while the interface is in Japanese (set in the menu:
    # language.japanese.enable). Installed here rather than by setting it in
    # Nix, which would lock the switch.
    config.programs.nixbook-shell.package.passthru.jaReading
    # DAI's Japanese practice cards with checked audio (VOICEVOX) and pictures.
    config.programs.nixbook-shell.package.passthru.jaCards
    (config.customHomeManagerModules.nixbookShellConfig.electronA11y actual-budget "actual-budget")
    (config.customHomeManagerModules.nixbookShellConfig.electronA11y mangabox "mangabox")
    # (YouTube Music is Dux Music's and the right panel's: nixbookShellConfig.)
    # (Meru, Gmail's app, comes with desktopApps.)
  ];
  programs = {
    go = {
      enable = true;
      env.GOPATH = lib.mkForce "${config.home.homeDirectory}/.local/go";
    };
    opencode.settings.mcp = {
      trek = {
        type = "remote";
        url = "https://trek.bealv.io/mcp";
      };
    };
  };

  profileCustomization = {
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
    kubeTools.enable = true;
    kubeConfig = {
      didactiklabs.enable = true;
      bealv.enable = true;
      rpcu.enable = true;
    };
    nixvimConfig.enable = true;
    gojiConfig.enable = true;
    atuinConfig.didactiklabs.enable = true;
    kittyConfig.enable = true;
    zshConfig.enable = true;
    kubeswitchConfig.enable = true;
    # Input methods cycled with Ctrl+Space: French/AZERTY (base, matches the
    # physical key caps) → Vietnamese (Lotus) → Japanese (Mozc) → Schnelle
    # Umlaute (German umlauts via hold-letter + Space gesture).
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
        "schnelle-umlaute"
      ];
      defaultLayout = "fr";
      defaultIM = "keyboard-fr";
      schnelleUmlaute = true;
      lotus = true;
    };
    thunderbirdConfig.enable = false;
    opencodeConfig.enable = true;
    # (Gmail's links open in Meru: desktopApps adds it.)
    zenBrowserConfig.enable = true;
    rtk = {
      enable = true;
    };
    # Games watched through Moonlight (anya's): the Discord activity, and the
    # YouTube Music panel as Cyberpunk 2077's Music Radio station.
    moonlightCompanion = {
      enable = true;
      gameRadio = true;
    };
    nixbookShellConfig = {
      enable = true;
      # The desktop agent fixing nixbook by PR: this machine only, for now.
      selfImprove.enable = true;
    };
    rbwConfig = {
      enable = true;
      email = "vhvictorhang@gmail.com";
      baseUrl = "https://pass.bealv.io";
    };
  };
}
