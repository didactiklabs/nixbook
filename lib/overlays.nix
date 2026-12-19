{ sources }:
final: prev:
let
  lixStable = prev.lixPackageSets.stable;
in
{
  inherit (lixStable)
    nixpkgs-review
    nix-eval-jobs
    nix-fast-build
    ;

  # Upstream moved the v0.5 tag (2026-12-13) after nixpkgs pinned it, so
  # nixpkgs' hash no longer matches. Drop once nixpkgs updates the hash.
  wifi-qr = prev.wifi-qr.overrideAttrs (old: {
    src = old.src.overrideAttrs {
      outputHash = "sha256-CdWTcijTJ8J/mnbExx2+YZFAeqfefiIpavYsNQRUUFQ=";
    };
  });

  # Vesktop 1.7.2 ran its startup check on Chromium's error page too: started
  # before the network was up (discord.com unresolvable, Vesktop retrying),
  # Vencord read localStorage on that opaque-origin page and the "Vesktop
  # failed to start … Repair" dialog came up although the next retry loaded
  # Discord. Upstream's fix (Vesktop#1432). Drop once nixpkgs has a release
  # with it (> 1.7.2).
  vesktop = prev.vesktop.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [
      (prev.fetchpatch {
        name = "vesktop-startup-check-https-only.patch";
        url = "https://github.com/Vencord/Vesktop/commit/5a88ee7b80ca64991079f53bc0ded5ef23093180.patch";
        hash = "sha256-kiUjTkvXq8tMlRpn70YJVDp2I7utL1K0LWpyacjDbLk=";
      })
    ];
  });

  # swayfx 0.6.1 builds with -Werror and doesn't handle libinput's new
  # LIBINPUT_CONFIG_SCROLL_CIRCULAR in a switch. Drop once swayfx catches up.
  swayfx-unwrapped = prev.swayfx-unwrapped.overrideAttrs (old: {
    mesonFlags = (old.mesonFlags or [ ]) ++ [ "-Dwerror=false" ];
  });

  # Foxblat — Moza Racing config tool, fork of boxflat with extra protocols/devices.
  # Built modeled on nixpkgs' boxflat derivation but with foxblat-specific names,
  # paths, and udev rule. `trayer` is an optional runtime dep; foxblat falls back
  # gracefully when not present, so we skip it (not in nixpkgs).
  foxblat = prev.python3Packages.buildPythonPackage {
    pname = "foxblat";
    version = "unstable-${sources.foxblat.revision}";
    pyproject = true;
    src = sources.foxblat;

    build-system = [ prev.python3Packages.setuptools ];

    propagatedBuildInputs = [
      prev.gtk4
      prev.libadwaita

      prev.python3Packages.pyyaml
      prev.python3Packages.psutil
      prev.python3Packages.pyserial
      prev.python3Packages.pycairo
      prev.python3Packages.pygobject3
      prev.python3Packages.evdev
      prev.python3Packages.dbus-python
    ];

    nativeBuildInputs = [
      prev.copyDesktopItems
      prev.wrapGAppsHook4
      prev.gobject-introspection
      prev.udevCheckHook
    ];

    pythonRelaxDeps = [
      "psutil"
      "evdev"
      "pycairo"
      "pygobject"
      "PyYAML"
      "dbus-python"
    ];

    preBuild = ''
      cat > setup.py << EOF
      import shutil
      from setuptools import setup

      with open('requirements.txt') as f:
          install_requires = [
              line for line in f.read().splitlines()
              if not line.startswith('trayer')
          ]

      shutil.copyfile('entrypoint.py', 'foxblat/entrypoint.py')

      setup(
        name='foxblat',
        packages=['foxblat', 'foxblat.panels', 'foxblat.widgets'],
        version='0.0.0',
        install_requires=install_requires,
        entry_points={
          'console_scripts': ['foxblat=foxblat.entrypoint:main']
        },
      )
      EOF
    '';

    preInstall = ''
      mkdir -p $out/{usr/share/foxblat,lib/udev/rules.d,share/icons}
      cp -r data "$out/usr/share/foxblat/"
      cp -r icons "$out/share/icons/hicolor"
      cp -r udev "$out/usr/share/foxblat"
      cp udev/99-foxblat.rules "$out/lib/udev/rules.d/"
    '';

    dontWrapGApps = true;
    preFixup = ''
      makeWrapperArgs+=("''${gappsWrapperArgs[@]}")
      makeWrapperArgs+=(--add-flags "--data-path $out/usr/share/foxblat/data")
    '';

    desktopItems = [
      (prev.makeDesktopItem {
        name = "Foxblat";
        desktopName = "Foxblat";
        genericName = "settings";
        comment = "Moza Racing settings app (foxblat fork)";
        exec = "foxblat";
        icon = "io.github.giantorth.foxblat";
        startupWMClass = "io.github.giantorth.foxblat";
        startupNotify = true;
        categories = [
          "Game"
          "Utility"
        ];
        keywords = [
          "game"
          "racing"
          "cars"
          "wheels"
          "moza"
        ];
      })
    ];

    meta = {
      homepage = "https://github.com/giantorth/foxblat";
      description = "Control your Moza gear settings (foxblat fork of boxflat)";
      license = prev.lib.licenses.gpl3Only;
      platforms = prev.lib.platforms.linux;
      mainProgram = "foxblat";
    };
  };
}
