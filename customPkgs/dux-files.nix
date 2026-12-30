{ pkgs }:
# Dux Files (`dfiles`), the file manager of Dux Shell (formerly
# DankMaterialShell): a Go daemon with a Quickshell interface. Built here with
# our nixpkgs rather than through its flake, whose own nixpkgs would bring a
# second Qt. Its two submodules, the widgets (dux-qml-common) and the runtime
# (dux-qt-runtime), are pins of their own at the revisions the release has;
# all three are frozen, updated together:
#   npins add github --frozen --name dux-files --at vX.Y.Z duxlabs-dev dux-files
#   git ls-tree vX.Y.Z dux-qml-common dux-qt-runtime   (in a clone of it)
#   npins add github --frozen --name REPO -b BRANCH --at REV duxlabs-dev REPO
# then the vendorHash below.
let
  inherit (pkgs) lib;
  sources = import ../npins;
  src = sources.dux-files;
  version = lib.removePrefix "v" src.version;

  # Upstream's Quickshell as a library, loaded inside the interface's process.
  # It uses Qt's private API: rebuilt with each Qt.
  runtime = pkgs.callPackage "${sources.dux-qt-runtime}/default.nix" {
    gitRev = sources.dux-qt-runtime.revision;
  };

  # What thumbnails and searches call (found on PATH).
  tools = with pkgs; [
    bubblewrap
    ffmpegthumbnailer
    poppler-utils
    ripgrep
    fd
  ];
  qml = [
    pkgs.kdePackages.qtdeclarative
    pkgs.kdePackages.qtsvg
    # QtQuick.Pdf, for the PDF preview.
    pkgs.kdePackages.qtwebengine
    # More picture formats (webp, avif, heif…).
    pkgs.kdePackages.qtimageformats
    pkgs.kdePackages.kimageformats
  ];
  path = prefix: lib.concatMapStringsSep ":" (p: "${p}/${prefix}") qml;
in
pkgs.buildGoModule {
  pname = "dux-files";
  inherit version src;
  modRoot = "core";
  vendorHash = "sha256-vRCE+Uw0ycJuGEPzQrGB3B/UgHpv0mUC/tXpu9Y4wWk=";
  subPackages = [ "cmd/dfiles" ];
  tags = [
    "withshell"
    "withqtruntime"
  ];

  # `make -C core sync-shell`: the interface embedded in the binary.
  postPatch = ''
    dist=core/internal/shellembed/dist
    rm -rf $dist
    cp -r quickshell $dist
    rm -f $dist/DCommon
    cp -r ${sources.dux-qml-common}/DCommon $dist/DCommon
    chmod -R u+w $dist
    rm -rf $dist/scripts $dist/tests $dist/.claude $dist/.qmlls.ini \
      $dist/translations/extract_translations.py

    # The shell's colours not there yet (it writes them a few seconds after
    # the session starts, dfiles comes first): keep watching for them. It
    # turned to DankMaterialShell's old folder instead, for good, and showed
    # colours left there months ago.
    substituteInPlace $dist/Common/Theme.qml --replace-fail \
      'if (!root.useLegacyDmsCache) {' 'if (false) {'
  '';

  # `make qtruntime`: the runtime embedded too. Not in preBuild, which the
  # vendored modules' derivation would run as well.
  preConfigure = ''
    embed=core/internal/qtruntimeembed/lib
    install -Dm644 ${runtime}/lib/libdux-qt-runtime.so.0 $embed/libdux-qt-runtime.so.0
    sha256sum $embed/libdux-qt-runtime.so.0 | cut -c1-16 > $embed/.dankrev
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
    install -Dm644 $assets/dev.duxlabs.files.desktop -t $out/share/applications
    install -Dm644 $assets/dev.duxlabs.files.svg -t $out/share/icons/hicolor/scalable/apps
    install -Dm644 $assets/dev.duxlabs.files.policy -t $out/share/polkit-1/actions
    install -Dm644 $assets/dbus/*.service -t $out/share/dbus-1/services
    install -Dm644 $assets/portal/dfiles.portal -t $out/share/xdg-desktop-portal/portals

    # polkit names the program that runs, the unwrapped one.
    substituteInPlace $out/share/polkit-1/actions/dev.duxlabs.files.policy \
      --replace-fail /usr/bin/dfiles $out/bin/.dfiles-wrapped
    for service in $out/share/dbus-1/services/*.service; do
      substituteInPlace "$service" --replace-fail /usr/bin/dfiles $out/bin/dfiles
    done

    installShellCompletion --cmd dfiles \
      --bash <($out/bin/dfiles completion bash) \
      --fish <($out/bin/dfiles completion fish) \
      --zsh <($out/bin/dfiles completion zsh)

    wrapProgram $out/bin/dfiles \
      --prefix PATH : ${lib.makeBinPath tools} \
      --prefix NIXPKGS_QT6_QML_IMPORT_PATH : "${path pkgs.qt6.qtbase.qtQmlPrefix}" \
      --prefix QT_PLUGIN_PATH : "${path pkgs.qt6.qtbase.qtPluginPrefix}"
  '';

  passthru = { inherit runtime; };

  meta = {
    description = "File manager of the Dux desktop (tabs, panes, archives, network shares, open and save dialogs)";
    homepage = "https://github.com/duxlabs-dev/dux-files";
    changelog = "https://github.com/duxlabs-dev/dux-files/releases/tag/${src.version}";
    license = lib.licenses.mit;
    mainProgram = "dfiles";
    platforms = lib.platforms.linux;
  };
}
