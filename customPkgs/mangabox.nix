{ pkgs }:
# MangaBox, a reader for a Komga server (Electron), from nagidev-prod's fork
# (branch `sdcard-downloads`): upstream's (zpaolo11x/mangabox) plus a reader
# for text EPUBs and sign-in with a Komga API key. The fork releases an
# Android APK only, so its source runs on nixpkgs' Electron.
#
# The npins pin is frozen: a personal fork that holds the Komga login is
# updated by hand, its changes read first (`npins add … --at <tag>`, freeze).
let
  inherit (pkgs) lib;
  pin = (import ../npins).mangabox;
  pname = "mangabox";
  version = lib.removePrefix "v" pin.version;

  # keytar, the app's only native module: the keyring (Secret Service) holds
  # the login. Its JavaScript from npm and its own prebuilt N-API binary,
  # which every Electron loads.
  keytarVersion = "7.9.0";
  keytar = pkgs.stdenv.mkDerivation {
    pname = "keytar";
    version = keytarVersion;
    src = pkgs.fetchurl {
      url = "https://registry.npmjs.org/keytar/-/keytar-${keytarVersion}.tgz";
      hash = "sha256-Ow+vXlkGPwz8kNLKMSJWiWbNlAT8X3YceysrKt3qGXM=";
    };
    binary = pkgs.fetchurl {
      url = "https://github.com/atom/node-keytar/releases/download/v${keytarVersion}/keytar-v${keytarVersion}-napi-v3-linux-x64.tar.gz";
      hash = "sha256-LXV1P6v53OtJU3riMeGJfeU3J7wPrbwqAeY3ShRDxnw=";
    };
    nativeBuildInputs = [ pkgs.autoPatchelfHook ];
    buildInputs = [
      pkgs.libsecret
      (lib.getLib pkgs.stdenv.cc.cc)
    ];
    installPhase = ''
      runHook preInstall
      mkdir -p $out
      cp -r package.json LICENSE.md lib $out/
      tar xzf $binary -C $out
      runHook postInstall
    '';
  };
in
pkgs.stdenvNoCC.mkDerivation {
  inherit pname version;
  src = pin;

  nativeBuildInputs = [
    pkgs.makeWrapper
    pkgs.copyDesktopItems
    pkgs.imagemagick
  ];

  # The text EPUB reader: margins to choose, and a text size every book follows
  # (it left the sizes a book sets in px or pt alone).
  # And the library: covers without a stutter, what was there last time at
  # once, a book opened without waiting for its neighbours. And the start: the
  # last one's library and covers shown before the server is asked, the keyring
  # read once.
  patches = [
    ./mangabox/epub-margins.patch
    ./mangabox/library.patch
    ./mangabox/start.patch
  ];

  # The page can reach the keyring and read files (its preload script): it
  # stays the app's own page, and links go to the browser.
  #
  # A text EPUB kept offline needs the book itself: only the Android side
  # saves it (its reader looks for it on both). A download begun while the
  # window hasn't the focus (one resumed at start) failed on its first page.
  postPatch = ''
    substituteInPlace package-main.js --replace-fail \
      'BrowserWindow.getFocusedWindow()' 'BrowserWindow.getAllWindows()[0]' \
      --replace-fail \
      'for (const page of pagesMeta) {' \
      'if (bookMeta.media?.mediaProfile === "EPUB" && !bookMeta.media.epubDivinaCompatible) {
    			const res = await fetch(`''${baseUrl}/api/v1/books/''${bookId}/file`, { ...requestMedia, headers: { ...requestMedia.headers, Accept: "*/*" } });
    			if (!res.ok) throw new Error(`Failed to fetch the book: ''${res.status}`);
    			await fs.writeFile(path.join(bookFolder, "book.epub"), Buffer.from(await res.arrayBuffer()));
    			downloadedPages = bookMeta.media.pagesCount;
    		} else for (const page of pagesMeta) {'
    # The keyring's module takes ~80 ms to load: when the password is asked,
    # not before the window (the main process never used it).
    substituteInPlace package-main.js --replace-fail \
      "const keytar = require('keytar'); // keytar used here for secure token deletion" ""
    substituteInPlace package-preload.js --replace-fail \
      "const keytar = require('keytar');" \
      "let keytarModule = null;
    const keytar = new Proxy({}, { get: (_, name) => (keytarModule ??= require('keytar'))[name] });"
    # The readers with a mouse and a keyboard, and comfortable to read in; the
    # shell's colours (nixbook-shell's app-templates/mangabox.json).
    cat ${./mangabox/preload.js} >> package-preload.js
    cp ${./mangabox/reading.js} script-reading.js
    cp ${./mangabox/reading.css} style-mangabox-reading.css
    mkdir reading-fonts
    for cut in Regular Italic Bold BoldItalic; do
      cp ${pkgs.literata}/share/fonts/truetype/Literata-$cut.ttf \
        ${pkgs.atkinson-hyperlegible-next}/share/fonts/opentype/AtkinsonHyperlegibleNext-$cut.otf reading-fonts/
    done
    # Searching in a text book, and the time left
    ${lib.getExe pkgs.nodejs} ${./mangabox}/text-tools.test.mjs
    cp ${./mangabox/text-tools.js} script-text-tools.js
    cp ${./mangabox/book-text.js} script-book-text.js
    # Notes in place, the next book, borders cut off
    ${lib.getExe pkgs.nodejs} ${./mangabox}/crop-tools.test.mjs
    cp ${./mangabox/crop-tools.js} script-crop-tools.js
    cp ${./mangabox/extras.js} script-extras.js
    cp ${./mangabox/desktop.js} script-desktop.js
    cp ${./mangabox/desktop.css} style-mangabox-desktop.css
    substituteInPlace index.html \
      --replace-fail '<link rel="stylesheet" href="style-mangabox-epub.css">' \
        '<link rel="stylesheet" href="style-mangabox-epub.css"><link rel="stylesheet" href="style-mangabox-desktop.css"><link rel="stylesheet" href="style-mangabox-reading.css">' \
      --replace-fail '</body>' '<script src="script-reading.js"></script><script src="script-text-tools.js"></script><script src="script-book-text.js"></script><script src="script-crop-tools.js"></script><script src="script-extras.js"></script><script src="script-desktop.js"></script></body>'
    cat >> package-main.js <<'EOF'

    app.on('web-contents-created', (_, contents) => {
    	contents.on('will-navigate', (event, url) => {
    		if (!url.startsWith('file:')) event.preventDefault();
    	});
    	contents.setWindowOpenHandler(({ url }) => {
    		if (/^https?:/.test(url)) require('electron').shell.openExternal(url);
    		return { action: 'deny' };
    	});
    });
    EOF
  '';

  desktopItems = [
    (pkgs.makeDesktopItem {
      name = pname;
      desktopName = "MangaBox";
      genericName = "Komga reader";
      comment = "Read the manga, comics and books of a Komga server";
      exec = pname;
      icon = pname;
      startupWMClass = pname;
      categories = [
        "Graphics"
        "Viewer"
      ];
      keywords = [
        "komga"
        "manga"
        "comics"
        "epub"
        "books"
      ];
    })
  ];

  installPhase = ''
    runHook preInstall
    app=$out/share/${pname}
    mkdir -p $app/node_modules
    # What package.json's electron-builder list leaves out stays out.
    rm -rf z_* stores docs assets/*mac* assets/*ios* assets/dmg* capacitor* .github
    cp -r . $app/
    cp -r ${keytar} $app/node_modules/keytar
    icons=$out/share/icons/hicolor/512x512/apps
    mkdir -p $icons
    magick assets/icons/mangabox.png -resize 512x512 $icons/${pname}.png
    makeWrapper ${lib.getExe pkgs.electron} $out/bin/${pname} \
      --add-flags $app \
      --add-flags "\''${NIXOS_OZONE_WL:+\''${WAYLAND_DISPLAY:+--ozone-platform-hint=auto --enable-wayland-ime=true}}" \
      --set-default ELECTRON_FORCE_IS_PACKAGED 1
    runHook postInstall
  '';

  meta = {
    description = "Reader for a Komga manga, comics and EPUB server";
    homepage = "https://github.com/nagidev-prod/mangaboxupt";
    license = lib.licenses.mit;
    mainProgram = pname;
    platforms = [ "x86_64-linux" ];
  };
}
