{ pkgs }:
# cast-to-tv: sends a file or a link to a TV on the local network, through
# apps that already do it (no casting code of its own): YouTube links to
# the TV's own YouTube app (pyytlounge, YouTube's Lounge API, linked once
# with a "Link with TV code"), everything else to go2tv (DLNA smart TVs such
# as LG webOS, and Chromecasts; ffmpeg for transcoding, yt-dlp for web
# pages). Source in ./cast-to-tv/cast.py. mpv's C key calls it
# (homeManagerModules/mpv/cast.lua).
let
  python = pkgs.python3.withPackages (ps: [ ps.pyytlounge ]);
  # go2tv with ffmpeg (transcoding, other audio tracks) and a launcher entry
  # for its window; nixpkgs ships neither.
  go2tv = pkgs.symlinkJoin {
    name = "go2tv-${pkgs.go2tv.version}";
    paths = [ pkgs.go2tv ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/go2tv --prefix PATH : ${pkgs.lib.makeBinPath [ pkgs.ffmpeg ]}
      install -Dm644 ${
        pkgs.makeDesktopItem {
          name = "go2tv";
          desktopName = "Go2TV";
          genericName = "Cast to TV";
          comment = "Play videos, music and pictures on a smart TV or Chromecast";
          exec = "go2tv";
          icon = "video-display";
          categories = [
            "AudioVideo"
            "Video"
          ];
          keywords = [
            "cast"
            "dlna"
            "chromecast"
            "tv"
          ];
        }
      }/share/applications/go2tv.desktop $out/share/applications/go2tv.desktop
    '';
  };
in
pkgs.stdenvNoCC.mkDerivation {
  pname = "cast-to-tv";
  version = "0.1.0";
  src = ./cast-to-tv;

  nativeBuildInputs = [ pkgs.makeWrapper ];
  dontBuild = true;
  installPhase = ''
    runHook preInstall
    install -Dm644 cast.py $out/share/cast-to-tv/cast.py
    ${python}/bin/python3 -m py_compile $out/share/cast-to-tv/cast.py
    makeWrapper ${python}/bin/python3 $out/bin/cast-to-tv \
      --add-flags "-I $out/share/cast-to-tv/cast.py" \
      --prefix PATH : ${
        pkgs.lib.makeBinPath [
          go2tv
          pkgs.yt-dlp
          pkgs.libnotify
        ]
      }
    runHook postInstall
  '';

  passthru = { inherit go2tv; };

  meta = {
    description = "Cast a file or link to a TV (go2tv, the TV's YouTube app)";
    mainProgram = "cast-to-tv";
    platforms = pkgs.lib.platforms.linux;
  };
}
