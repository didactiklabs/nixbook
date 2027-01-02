{ pkgs }:
# Discord Phoenix — native Discord client in Rust (https://github.com/RoxasYTB/project-phoenix).
# The upstream release binary: its own fork of GPUI and BoringSSL make a build
# from source long. A third-party client is against Discord's terms: the
# account may be limited, so it is installed beside Vesktop, never instead.
let
  # A `url` pin: to update, change its URL and hash in npins/sources.json.
  pin = (import ../npins).discord-phoenix;
  version = builtins.head (builtins.match ".*/download/v([^/]+)/.*" pin.url);
  # At its start it makes itself the discord:// handler with xdg-mime, in a
  # file Home Manager owns: left to Nix.
  noXdgMime = pkgs.writeShellScriptBin "xdg-mime" "exit 0";
in
pkgs.stdenv.mkDerivation {
  pname = "discord-phoenix";
  inherit version;
  src = pkgs.fetchurl { inherit (pin) url hash; };

  nativeBuildInputs = [
    pkgs.patchelfUnstable # as for rusty-teams, the same kind of binary
    pkgs.autoPatchelfHook
    pkgs.makeWrapper
  ];
  buildInputs = with pkgs; [
    stdenv.cc.cc.lib
    alsa-lib
    libopus
    libxcb
    libxkbcommon
  ];
  # Loaded with dlopen: the window, calls and screen sharing.
  runtimeDependencies = map pkgs.lib.getLib (
    with pkgs;
    [
      dbus
      ffmpeg
      fontconfig
      libGL
      libdrm
      libpulseaudio
      libva
      pipewire
      vulkan-loader
      wayland
    ]
  );

  installPhase = ''
    runHook preInstall
    mkdir -p $out
    cp -r share $out/
    install -Dm755 bin/discord-phoenix $out/libexec/discord-phoenix/discord-phoenix
    makeWrapper $out/libexec/discord-phoenix/discord-phoenix $out/bin/discord-phoenix \
      --set PHX_NO_UPDATE_CHECK 1 \
      --prefix PATH : ${pkgs.lib.makeBinPath [ noXdgMime ]} \
      --suffix PATH : ${
        pkgs.lib.makeBinPath [
          pkgs.ffmpeg
          pkgs.xdg-utils
        ]
      }
    runHook postInstall
  '';

  meta = with pkgs.lib; {
    description = "Native Discord client (unofficial)";
    homepage = "https://github.com/RoxasYTB/project-phoenix";
    license = with licenses; [
      asl20
      mit
    ];
    platforms = [ "x86_64-linux" ];
    sourceProvenance = [ sourceTypes.binaryNativeCode ];
    mainProgram = "discord-phoenix";
  };
}
