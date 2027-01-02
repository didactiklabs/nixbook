{ pkgs }:
# Discord Phoenix — native Discord client in Rust (https://github.com/RoxasYTB/project-phoenix),
# built from source with:
#   rich-presence.patch: upstream's pull request 162 (games and apps show as
#     your activity through discord-ipc, as in Discord's own client);
#   nixbook.patch: the theme file read live in release builds too (upstream's
#     `hot-reload` feature, its format extended: `mode`, mixes), and what
#     khoa's Vencord plugins did: see docs/packages (discord-phoenix); screen
#     sharing in every quality, scaled and encoded on the GPU by GStreamer.
# A third-party client is against Discord's terms: the account may be
# limited, so it is installed beside Vesktop, never instead.
#
# To update: npins unfreeze discord-phoenix, add it again --at the new tag,
# rebase the patches, set cargoHash to what the build says.
let
  sources = import ../npins;
  inherit (pkgs) lib;
  # Its fork of GPUI is fetched from its own repository at a revision whose
  # vendor/ is the release's: taken from there, which nixpkgs can vendor.
  src = pkgs.runCommand "discord-phoenix-source" { } ''
    cp -r ${sources.discord-phoenix} $out
    chmod -R u+w $out
    cd $out
    sed -i -E 's|^(gpui[a-z-]*) = \{ git = .*|\1 = { path = "vendor/\1" }|' Cargo.toml
    sed -i '/^source = "git+https:\/\/github.com\/RoxasYTB\/project-phoenix/d' Cargo.lock
  '';
  # At its start it makes itself the discord:// handler with xdg-mime, in a
  # file Home Manager owns: left to Nix.
  noXdgMime = pkgs.writeShellScriptBin "xdg-mime" "exit 0";
  # Loaded with dlopen: the window, calls and screen sharing.
  loaded = with pkgs; [
    libGL
    libdrm
    libpulseaudio
    libva
    pipewire
    vulkan-loader
    wayland
  ];
  # Opened at the first screen shared, by name (gst_stream.rs), and not through
  # GST_PLUGIN_SYSTEM_PATH, which the browser it opens would get too.
  gstPlugins = lib.concatMapStringsSep ":" (p: "${lib.getLib p}/lib/gstreamer-1.0") (
    with pkgs;
    [
      gst_all_1.gst-plugins-base
      gst_all_1.gst-plugins-bad # VA-API
      gst_all_1.gst-plugins-ugly # x264, without a GPU that encodes
      pipewire
    ]
  );
in
pkgs.rustPlatform.buildRustPackage {
  pname = "discord-phoenix";
  version = lib.removePrefix "v" sources.discord-phoenix.version;
  inherit src;
  # These change Cargo.lock too.
  cargoPatches = [
    ./discord-phoenix/rich-presence.patch
    ./discord-phoenix/nixbook.patch
  ];
  cargoHash = "sha256-sAqvG7+qyRpaInp1i/H0K3tm+X3Efg3tqexdzvp+PMI=";

  nativeBuildInputs = with pkgs; [
    cmake
    gitMinimal # BoringSSL's patches
    makeWrapper
    nasm
    perl
    pkg-config
    rustPlatform.bindgenHook
  ];
  buildInputs = with pkgs; [
    alsa-lib
    dbus
    fontconfig
    freetype
    gst_all_1.gst-plugins-base
    gst_all_1.gstreamer
    libopus
    libxcb
    libxkbcommon
    openssl
    wayland
    zstd
  ];
  dontUseCmakeConfigure = true;

  # Upstream's "fat" link of everything in one unit takes more memory than a
  # laptop has to spare.
  env = {
    CARGO_PROFILE_RELEASE_LTO = "thin";
    CARGO_PROFILE_RELEASE_CODEGEN_UNITS = "16";
  };
  cargoBuildFlags = [
    "-p"
    "phoenix-app"
    "--bin"
    "discord-phoenix"
  ];
  buildFeatures = [ "hot-reload" ];
  # The patch's own tests are run by hand when it changes (they build the
  # interface a second time): cargo test -p phoenix-backend -p phoenix-theme
  # -p phoenix-chat-ui -p phoenix-voice --lib -- extras hot stream
  doCheck = false;

  postInstall = ''
    install -Dm644 packaging/linux/discord-phoenix.desktop -t $out/share/applications
    for f in packaging/icons/hicolor/*/apps/*.png; do
      size=''${f#packaging/icons/hicolor/}
      install -Dm644 "$f" "$out/share/icons/hicolor/''${size%%/*}/apps/discord-phoenix.png"
    done
    # The patting hand.
    mkdir -p $out/share/discord-phoenix/petpet
    cp ${sources.petpet}/frames/pet?.gif $out/share/discord-phoenix/petpet/
  '';
  postFixup = ''
    patchelf --add-rpath ${lib.makeLibraryPath loaded} $out/bin/discord-phoenix
    wrapProgram $out/bin/discord-phoenix \
      --set PHX_NO_UPDATE_CHECK 1 \
      --set PHX_GST_PLUGINS ${gstPlugins} \
      --set NIXBOOK_PETPET $out/share/discord-phoenix/petpet \
      --run 'export PHX_HOT_THEME="''${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/user/generated/apps/phoenix.json"' \
      --prefix PATH : ${lib.makeBinPath [ noXdgMime ]} \
      --suffix PATH : ${
        lib.makeBinPath [
          pkgs.ffmpeg
          pkgs.xdg-utils
        ]
      }
  '';

  meta = {
    description = "Native Discord client (unofficial)";
    homepage = "https://github.com/RoxasYTB/project-phoenix";
    license = with lib.licenses; [
      asl20
      mit
    ];
    platforms = lib.platforms.linux;
    mainProgram = "discord-phoenix";
  };
}
