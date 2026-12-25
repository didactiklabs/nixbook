{ pkgs }:
# Rusty Teams — native Microsoft Teams client (https://github.com/danieldaeschle/rusty-teams).
# Uses the upstream release .deb instead of building from source: the build
# needs a rebuilt cargo hook on clang 21 and a prebuilt libwebrtc of its own.
let
  sources = import ../npins;
  # The .deb release asset (URL + hash) is tracked by npins as a `url` pin in
  # npins/sources.json. To bump the version, update that pin's URL (npins will
  # refetch and record the new hash) — nothing here is hardcoded.
  pin = sources.rusty-teams;
  # Extract the version from the pinned asset URL (.../download/vX.Y.Z/...).
  version = pkgs.lib.removePrefix "v" (
    builtins.head (builtins.match ".*/download/([^/]+)/.*" pin.url)
  );
in
pkgs.stdenv.mkDerivation {
  pname = "rusty-teams";
  inherit version;
  src = pkgs.fetchurl { inherit (pin) url hash; };

  nativeBuildInputs = [
    pkgs.dpkg
    # patchelf 0.15 breaks this binary's relocations (ld.so: "Inconsistency
    # detected", it doesn't start); 0.19 doesn't.
    pkgs.patchelfUnstable
    pkgs.autoPatchelfHook
    pkgs.makeWrapper
  ];

  buildInputs = with pkgs; [
    stdenv.cc.cc.lib
    alsa-lib
    fontconfig
    glib
    libpulseaudio
    libxcb
    libxkbcommon
  ];

  # Loaded with dlopen (the list of upstream's flake.nix): the window, calls
  # and screen sharing, hardware video decoding (ffmpeg), videos in chats
  # (libmpv).
  runtimeDependencies = map pkgs.lib.getLib (
    with pkgs;
    [
      ffmpeg
      libGL
      libdrm
      libgbm
      libva
      libx11
      libxcomposite
      libxdamage
      libxext
      libxfixes
      libxrandr
      mpv-unwrapped
      pipewire
      vulkan-loader
      wayland
    ]
  );

  installPhase = ''
    runHook preInstall
    mkdir -p $out
    cp -r usr/share $out/
    # The wrapped binary keeps its name: "start at login" runs the running
    # executable's name from the PATH.
    install -m 755 -D usr/bin/teams $out/libexec/rusty-teams/teams
    # Last on its PATH: the tools it runs, and a Chromium to sign in with
    # (headless, a profile of its own) where no browser it knows is
    # installed. It doesn't know zen-twilight, and Zen's policies would load
    # nixbook's extensions in that hidden profile.
    makeWrapper $out/libexec/rusty-teams/teams $out/bin/teams \
      --suffix PATH : ${
        pkgs.lib.makeBinPath [
          pkgs.pulseaudio
          pkgs.v4l-utils
          pkgs.xdg-utils
          pkgs.chromium
        ]
      }
    runHook postInstall
  '';

  meta = with pkgs.lib; {
    description = "Native Microsoft Teams client (unofficial)";
    homepage = "https://github.com/danieldaeschle/rusty-teams";
    license = licenses.mit;
    mainProgram = "teams";
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ sourceTypes.binaryNativeCode ];
  };
}
