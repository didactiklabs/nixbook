{
  pkgs,
  duxQtRuntimeSrc,
}:
# The Quickshell the shell runs on: dux-qt-runtime, Dux Labs' fork of it
# (same QML modules, commands and paths; it started from the very commit of
# our quickshell pin), as `quickshell` / `qs`, so that everything matching
# those names goes on working. What it brings, measured with this shell on
# 2026-12-30 against quickshell.nix: the bar up in 3 s instead of 4.5,
# ~30 % less memory, the same CPU; 50-120 MB more GPU memory. Its renderer (redraws only what changed, paced by the screen) and
# its QML cache are asked for by the `RenderControl` and `DiskCache` pragmas
# in shell.qml; QS_DISABLE_RENDER_CONTROL=1 / QS_DISABLE_DISK_CACHE=1 in the
# shell's environment turn them off, and `runtime = "quickshell"` (default.nix)
# gives our patched Quickshell back.
#
# Of quickshell.nix's patches it needs two, ported:
# - patches/dux-layer-remap-on-closed.patch: windows of an unplugged screen.
# - patches/dux-icon-loader-mutex.patch: theme icons loaded from two threads.
# and one of its own, for a fault both have:
# - patches/dux-crash-info-own-offset.patch: after a crash the restarted shell
#   sometimes had no config path (and ended there, the session locked on the
#   compositor's red until systemd started it again).
# The others are in it: the screencopy crash is fixed (#1095), its renderer
# paces animations with the frames and frees idle windows' depth buffers, and
# it runs on glibc's allocator, trimmed.
let
  inherit (pkgs) lib;
  runtime =
    (pkgs.callPackage "${duxQtRuntimeSrc}/default.nix" {
      gitRev = duxQtRuntimeSrc.revision;
    }).overrideAttrs
      (old: {
        patches = (old.patches or [ ]) ++ [
          ./patches/dux-layer-remap-on-closed.patch
          ./patches/dux-icon-loader-mutex.patch
          ./patches/dux-crash-info-own-offset.patch
        ];
      });
  qml = with pkgs.qt6; [
    qtdeclarative
    qtwayland
  ];
  plugins = with pkgs.qt6; [
    qtbase
    qtdeclarative
    qtwayland
    qtsvg
  ];
in
pkgs.runCommandCC "nixbook-shell-dux-runtime-${runtime.version}"
  {
    nativeBuildInputs = [ pkgs.makeWrapper ];
    passthru = { inherit runtime; };
    meta = {
      description = "dux-qt-runtime as the quickshell command";
      license = lib.licenses.lgpl3Only;
      mainProgram = "quickshell";
    };
  }
  ''
    mkdir -p $out/bin
    cat >main.c <<'C'
    #include <dux-qt-runtime/dux_qt_runtime.h>
    int main(int argc, char** argv) { return dqr_main(argc, argv); }
    C
    cc -O2 main.c -I${runtime.dev}/include -L${runtime}/lib -l:libdux-qt-runtime.so.0 \
      -Wl,-rpath,${runtime}/lib -o $out/bin/quickshell
    wrapProgram $out/bin/quickshell \
      --prefix QT_PLUGIN_PATH : "${lib.makeSearchPath pkgs.qt6.qtbase.qtPluginPrefix plugins}" \
      --prefix NIXPKGS_QT6_QML_IMPORT_PATH : "${lib.makeSearchPath pkgs.qt6.qtbase.qtQmlPrefix qml}"
    ln -s quickshell $out/bin/qs
  ''
