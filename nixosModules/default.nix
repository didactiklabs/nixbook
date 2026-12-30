{ ... }:
{
  imports = [
    ./core.nix
    ./bluetoothAutoConnect.nix
    ./caCertificates.nix
    ./fcitx5-lotus.nix
    ./files.nix
    ./firewall.nix
    ./gamingConfig.nix
    ./getRevision.nix
    ./greetd.nix
    ./laptopProfile.nix
    ./lanzaboote.nix
    ./moonlightCompanion.nix
    ./netbird-tools.nix
    ./niri.nix
    ./ownedUnits.nix
    ./printTools.nix
    ./rgbLighting.nix
    ./simracing.nix
    ./sunshine.nix
    ./sway.nix
    ./tailscale.nix
    ./tmpCleanup.nix
    ./tools.nix
    ./vmSupport.nix
    # The system toggles for nixbook-shell's config assistant (read by its
    # Home Manager module through osConfig).
    ../nixbook-shell/nixos-module.nix
  ];
}
