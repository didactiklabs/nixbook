{ pkgs }:
# YouTube Music and YouTube's videos (`nixbook-ytmusic`, scripts/ytmusic.py,
# services/YouTubeMusic.qml): the library through ytmusicapi with the
# browser's YouTube session, played by Dux Music (scripts/dux_music.py; the
# Home Manager option duxMusic.package), the videos in mpv.
let
  inherit (pkgs) lib;
  pythonEnv = pkgs.python3.withPackages (ps: [ ps.ytmusicapi ]);
in
pkgs.writeShellScriptBin "nixbook-ytmusic" ''
  export PATH="${
    lib.makeBinPath [
      pkgs.libsecret # secret-tool: the YouTube session in the keyring
      pkgs.openssl # Chromium-family browsers' cookies (AES-128-CBC)
      pkgs.systemd # systemctl: Dux Music's player started on demand
    ]
  }:$PATH"
  export NIXBOOK_YTMUSIC_MPV="''${NIXBOOK_YTMUSIC_MPV:-${lib.getExe pkgs.mpv}}"
  export NIXBOOK_YTMUSIC_YT_DLP="''${NIXBOOK_YTMUSIC_YT_DLP:-${lib.getExe pkgs.yt-dlp}}"
  export NIXBOOK_DUX_MUSIC_PY=${./scripts/dux_music.py}
  # -P: not /nix/store (the script's directory) on sys.path: see package.nix.
  exec ${pythonEnv}/bin/python3 -P ${./scripts/ytmusic.py} "$@"
''
# The Python environment, for the tests.
// {
  inherit pythonEnv;
}
