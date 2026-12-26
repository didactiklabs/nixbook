{
  pkgs,
  partySrc,
  ytmusic,
}:
# Watching and listening together (`party`, services/Party.qml): RPCU Party's
# command line (github.com/RPCU/party), which plays a party in the user's own
# mpv, in time with everyone else's.
let
  inherit (pkgs) lib;
  party = pkgs.buildGoModule {
    pname = "rpcu-party";
    version = "0-unstable-${lib.substring 0 8 partySrc.revision}";
    src = partySrc;
    vendorHash = null; # standard library only
    env.CGO_ENABLED = 0;
    subPackages = [ "." ];
    ldflags = [
      "-s"
      "-w"
      "-X github.com/RPCU/party/cmd.Version=${lib.substring 0 8 partySrc.revision}"
    ];
    meta = {
      description = "Watch or listen together, in sync";
      homepage = "https://github.com/RPCU/party";
      mainProgram = "party";
    };
  };
  # The user's mpv (else this one), its window as wide as the YouTube tab's.
  player = pkgs.writeShellScriptBin "mpv" ''
    PATH=''${PATH#"''${0%/*}:"}
    if [ -n "''${NIRI_SOCKET:-}" ]; then
      ${lib.getExe ytmusic} video-window $$ >/dev/null 2>&1 &
    fi
    exec "$(command -v mpv || echo ${lib.getExe pkgs.mpv})" "$@"
  '';
in
pkgs.writeShellScriptBin "party" ''
  export PATH="${player}/bin:$PATH:${
    lib.makeBinPath [
      pkgs.yt-dlp
      pkgs.xdg-utils
    ]
  }"
  exec ${lib.getExe party} "$@"
''
