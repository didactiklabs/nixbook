{ pkgs }:
# Dux Music (`dmusic`): local files and YouTube Music (and Subsonic, Jellyfin,
# unused here) in one player, from the makers of Dux Files. Upstream's release
# but for three lines (postPatch), so an update is a version: nixbook's own
# part is outside it (nixbook-shell's scripts/dux_music.py, which drives it for the right panel
# and DAI through `dmusic ipc`). Its two submodules are pins of their own, at
# the revisions the release has; all three are frozen, updated together:
#   npins add github --frozen --name dux-music --at vX.Y.Z duxlabs-dev dux-music
#   git ls-tree vX.Y.Z dux-qml-common dux-qt-runtime   (in a clone of it)
#   npins add github --frozen --name dux-music-qml-common -b master --at REV duxlabs-dev dux-qml-common
#   npins add github --frozen --name dux-music-qt-runtime -b master --at REV duxlabs-dev dux-qt-runtime
# then the vendorHash below (upstream's flake.nix has it).
let
  inherit (pkgs) lib;
  sources = import ../npins;
  src = sources.dux-music;
  version = lib.removePrefix "v" src.version;

  # The Go its go.mod asks for, until nixpkgs has it.
  goVersion = "1.27.5";
  go =
    if lib.versionAtLeast pkgs.go.version goVersion then
      pkgs.go
    else
      pkgs.go.overrideAttrs {
        version = goVersion;
        src = pkgs.fetchurl {
          url = "https://go.dev/dl/go${goVersion}.src.tar.gz";
          sha256 = "72b8bac669666b1a72706f0703babf8936f316183afd4cdc479adb2a59b34779";
        };
      };

  runtime = pkgs.callPackage "${sources.dux-music-qt-runtime}/default.nix" {
    gitRev = sources.dux-music-qt-runtime.revision;
  };

  tools = with pkgs; [
    mpv-unwrapped
    ffmpeg-headless
    yt-dlp
    deno # yt-dlp's JavaScript, for YouTube
    pipewire
    wireplumber
    xdg-utils
  ];
  qml = with pkgs.kdePackages; [
    qtdeclarative
    qtsvg
    qtimageformats
    qtwayland
  ];
  path = prefix: lib.concatMapStringsSep ":" (p: "${p}/${prefix}") qml;
in
(pkgs.buildGoModule.override { inherit go; }) {
  pname = "dux-music";
  inherit version src;
  modRoot = "core";
  vendorHash = "sha256-AdVx7NuabRZb17uH2CdEGXjlBk4rsjMTh0hCDAMxxPc=";
  subPackages = [ "cmd/dmusic" ];
  tags = [
    "withshell"
    "withqtruntime"
  ];

  postPatch = ''
    rm -rf dux-qml-common dux-qt-runtime
    ln -s ${sources.dux-music-qml-common} dux-qml-common
    ln -s ${sources.dux-music-qt-runtime} dux-qt-runtime

    # The shell's colours and font (scripts/colors/apply-app-colors.sh, `dux`),
    # which it takes only where it finds Dux Shell's own settings. Colours
    # picked in the app still win.
    substituteInPlace quickshell/Common/StyleSource.qml \
      --replace-fail '(detected && colorScheme === "")' 'colorScheme === ""' \
      --replace-fail 'fontSource: fromShell.font ? "auto" : "custom"' 'fontSource: "auto"'

    # The playing song's link in its MPRIS
    # metadata, as YouTube Music's own players give it. The shell's lyrics,
    # playlists and links go by it. A YouTube song's id is 11 characters, its
    # cover a web address.
    substituteInPlace core/internal/mpris/mpris.go --replace-fail \
      'add("xesam:title", t.Title, t.Title != "")' \
      'add("xesam:title", t.Title, t.Title != "")
      add("xesam:url", "https://music.youtube.com/watch?v="+t.ID, len(t.ID) == 11 && len(t.CoverID) > 8 && t.CoverID[:8] == "https://")'
  '';

  # Not in preBuild, which the vendored modules' derivation would run as well.
  preConfigure = ''
    embed=core/internal/qtruntimeembed/lib
    install -Dm644 ${runtime}/lib/libdux-qt-runtime.so.0 $embed/libdux-qt-runtime.so.0
    sha256sum $embed/libdux-qt-runtime.so.0 | cut -c1-16 > $embed/.dankrev
    make -C core sync-shell
  '';

  ldflags = [
    "-s"
    "-w"
    "-X main.Version=${version}"
    "-X main.Commit=${builtins.substring 0 7 src.revision}"
  ];

  nativeBuildInputs = with pkgs; [
    installShellFiles
    makeWrapper
  ];

  postInstall = ''
    assets=$NIX_BUILD_TOP/$sourceRoot/assets
    install -Dm644 $assets/dev.duxlabs.music.desktop -t $out/share/applications
    install -Dm644 $assets/dev.duxlabs.music.svg -t $out/share/icons/hicolor/scalable/apps
    installShellCompletion --cmd dmusic \
      --bash <($out/bin/dmusic completion bash) \
      --fish <($out/bin/dmusic completion fish) \
      --zsh <($out/bin/dmusic completion zsh)
    wrapProgram $out/bin/dmusic \
      --suffix PATH : ${lib.makeBinPath tools} \
      --prefix NIXPKGS_QT6_QML_IMPORT_PATH : "${path pkgs.qt6.qtbase.qtQmlPrefix}" \
      --prefix QT_PLUGIN_PATH : "${path pkgs.qt6.qtbase.qtPluginPrefix}"
  '';

  passthru = { inherit runtime; };

  meta = {
    description = "Music player for local files and YouTube Music, of the Dux desktop";
    homepage = "https://github.com/duxlabs-dev/dux-music";
    changelog = "https://github.com/duxlabs-dev/dux-music/releases/tag/${src.version}";
    license = lib.licenses.mit;
    mainProgram = "dmusic";
    platforms = lib.platforms.linux;
  };
}
