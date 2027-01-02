{ pkgs }:
# YouTube Music and YouTube's videos (`nixbook-ytmusic`, scripts/ytmusic.py,
# services/YouTubeMusic.qml): the library through ytmusicapi with the
# browser's YouTube session, played by Dux Music (scripts/dux_music.py; the
# Home Manager option duxMusic.package), the videos in mpv.
let
  inherit (pkgs) lib;
  pythonEnv = pkgs.python3.withPackages (ps: [
    ps.ytmusicapi
    ps.yt-dlp # in the helper kept warm (`warm`)
  ]);
  # What mpv asks YouTube with (scripts/ytdl.sh): a video opened in 3 s
  # instead of 10, in 1 when it was asked for ahead.
  ytdl = pkgs.writeShellApplication {
    name = "nixbook-ytdl";
    bashOptions = [ ];
    runtimeInputs = [
      pkgs.coreutils
      pkgs.diffutils
      pkgs.findutils
      pkgs.jq
      pkgs.util-linux
    ];
    text = ''
      export NIXBOOK_YTMUSIC_YT_DLP="''${NIXBOOK_YTMUSIC_YT_DLP:-${lib.getExe pkgs.yt-dlp}}"
    ''
    + builtins.readFile ./scripts/ytdl.sh;
  };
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
  export NIXBOOK_YTMUSIC_YTDL="''${NIXBOOK_YTMUSIC_YTDL:-${lib.getExe ytdl}}"
  export NIXBOOK_DUX_MUSIC_PY=${./scripts/dux_music.py}
  # -P: not /nix/store (the script's directory) on sys.path: see package.nix.
  exec ${pythonEnv}/bin/python3 -P ${./scripts/ytmusic.py} "$@"
''
# The Python environment, for the tests; ytdl, for nixbook's own mpv.
// {
  inherit pythonEnv ytdl;
}
