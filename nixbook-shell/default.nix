# nixbook-shell — a Quickshell (QML) desktop shell for niri.
# Self-contained: nothing here reaches outside this directory, so it can be
# used (or split into its own repository) without the rest of nixbook.
#
#   import ./nixbook-shell { }                     # own pins (npins/)
#   import ./nixbook-shell { inherit pkgs; }       # your nixpkgs
#
# gives:
#   package                      the `nixbook-shell` launcher (package.nix), with
#                                its accounts backend (`nixbook-accounts`, accounts.nix)
#   homeManagerModules.default   programs.nixbook-shell (hm-module.nix)
#   nixosModules.default         the NixOS toggles for its assistant (nixos-module.nix)
#                                and the login screen (greeter.nix, nixbook-shell.greeter)
#   lib                          the settings helpers (lib.nix)
{
  sources ? import ./npins,
  pkgs ? import sources.nixpkgs { },
  # A quickshell checkout with a `revision` attribute (an npins pin).
  quickshellSrc ? sources.quickshell,
  # What the shell runs on: "dux-qt-runtime" (Dux Labs' fork of Quickshell,
  # dux-runtime.nix) or "quickshell" (quickshellSrc with our patches).
  runtime ? "dux-qt-runtime",
  duxQtRuntimeSrc ? sources.dux-qt-runtime,
  # The Google Keep client (an npins pin): the notes' sync with Keep.
  gkeepapiSrc ? sources.gkeepapi,
  # RPCU Party (an npins pin): watching and listening together.
  partySrc ? sources.party,
  # Dark Reader's library (an npins pin of its npm tarball): web pages in
  # the shell's colours, in Zen.
  darkreaderSrc ? sources.darkreader,
  # KANJIDIC2 and KRADFILE (npins pins): the Anki add-on's Kanji deck.
  kanjidicSrc ? sources.kanjidic2-en,
  kradfileSrc ? sources.kradfile,
  # Put the tailscale / netbird CLIs on the shell's PATH (VpnStatus widget).
  withTailscale ? true,
  withNetbird ? true,
}:
{
  package = import ./package.nix {
    inherit
      pkgs
      quickshellSrc
      runtime
      duxQtRuntimeSrc
      gkeepapiSrc
      partySrc
      darkreaderSrc
      kanjidicSrc
      kradfileSrc
      withTailscale
      withNetbird
      ;
  };
  homeManagerModules.default = ./hm-module.nix;
  nixosModules.default = ./nixos-module.nix;
  lib = import ./lib.nix { inherit (pkgs) lib; };
}
