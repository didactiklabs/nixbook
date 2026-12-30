{ pkgs }:
# Komelia — desktop client for a Komga server: comics, manga, books
# (https://github.com/Snd-R/Komelia). The upstream AppImage: building it takes
# Gradle, several native libraries and Node.
#
# `komelia.override { serverUrl = "https://…"; }`: the server a new
# installation proposes on its sign-in page, instead of localhost. Komelia has
# no setting for it from outside (its settings are rows of an SQLite database it
# creates and migrates itself), so its built-in default is changed; one entered
# in the app is kept there and wins.
let
  sources = import ../npins;
  # The AppImage release asset (URL + hash) is tracked by npins as a `url` pin
  # in npins/sources.json. To bump the version, update that pin's URL (npins
  # will refetch and record the new hash) — nothing here is hardcoded.
  pin = sources.komelia;
  pname = "komelia";
  # Extract the version from the pinned asset URL (.../download/X.Y.Z/...).
  version = pkgs.lib.removePrefix "v" (
    builtins.head (builtins.match ".*/download/([^/]+)/.*" pin.url)
  );
  src = pkgs.fetchurl { inherit (pin) url hash; };
in
pkgs.lib.makeOverridable (
  {
    serverUrl ? null,
  }:
  let
    contents = pkgs.appimageTools.extract {
      inherit pname version src;
      postExtract = pkgs.lib.optionalString (serverUrl != null) ''
        ${pkgs.python3}/bin/python3 ${./komelia/default-server.py} $out/usr/lib/app ${pkgs.lib.escapeShellArg serverUrl}
      '';
    };
  in
  pkgs.appimageTools.wrapAppImage {
    inherit pname version;
    src = contents;

    # Neither bundled nor in the default AppImage FHS env: WebKitGTK (the EPUB
    # reader) and what its bundled glib links to, without which no image
    # decoder loads and it stops at an error page.
    extraPkgs = p: [
      p.webkitgtk_4_1
      p.libsoup_3
      p.pcre2
    ];

    extraInstallCommands = ''
      install -m 444 -D ${contents}/Komelia.desktop $out/share/applications/komelia.desktop
      install -m 444 -D ${contents}/Komelia.png $out/share/pixmaps/komelia.png
      substituteInPlace $out/share/applications/komelia.desktop \
        --replace-fail 'Exec=Komelia' 'Exec=komelia' \
        --replace-fail 'Icon=Komelia' 'Icon=komelia'
      # Its window's class (Java's): the dock and the launcher know it by it.
      echo 'StartupWMClass=snd-komelia-MainKt' >> $out/share/applications/komelia.desktop
    '';

    meta = with pkgs.lib; {
      description = "Desktop client for the Komga media server (comics, manga, books)";
      homepage = "https://github.com/Snd-R/Komelia";
      license = licenses.asl20;
      mainProgram = pname;
      platforms = [ "x86_64-linux" ];
      sourceProvenance = [ sourceTypes.binaryBytecode ];
    };
  }
) { }
