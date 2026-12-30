{
  pkgs,
  duxQtRuntimeSrc,
}:
# What the shell runs on: dux-qt-runtime, Dux Labs' fork of Quickshell (same
# QML modules, commands and paths), installed as `quickshell` / `qs`, the names
# the shell's scripts and the paths under ~/.config/quickshell go by. Measured
# with this shell on 2026-12-30 against the patched Quickshell it ran on
# before: the bar up in 3 s instead of 4.5, ~30 % less memory, the same CPU,
# 50-120 MB more GPU memory. Its renderer (redraws only what changed, paced by
# the screen) and its QML cache are asked for by the `RenderControl` and
# `DiskCache` pragmas in shell.qml; QS_DISABLE_RENDER_CONTROL=1 /
# QS_DISABLE_DISK_CACHE=1 in the shell's environment turn them off.
#
# patches/dux-layer-remap-on-closed.patch: niri closes the layer surfaces of a
# screen that goes, and the kept-ready windows (launcher, sidebars, power
# menu...) stayed unmapped until the shell restarted; they are mapped again.
#
# patches/dux-icon-loader-mutex.patch: QIconLoader isn't thread-safe, and the
# reader thread of asynchronous images loads theme icons beside the GUI
# thread: "pure virtual method called", SIGABRT a few seconds after a start.
# Every theme icon lookup holds one mutex.
#
# patches/dux-crash-info-own-offset.patch: after a crash the crash reporter and
# the restarted shell read one file through one shared offset, and the shell
# sometimes had no config path: it ended there, the session locked on the
# compositor's red until systemd started it again.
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
