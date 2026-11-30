{ pkgs }:
# Learning Japanese (scripts/ja-ui-text.py), built from only the translation
# and the script, so a QML edit doesn't redo them; qml.nix copies the output
# into the tree:
#   translations/ja_JP@reading.json  each string's romaji, written small under
#     the Japanese where there is room (language.japanese.romaji)
# (The flashcards are Anki's: services/Anki.qml.)
let
  inherit (pkgs) lib;
  fs = lib.fileset;
  python = pkgs.python3.withPackages (ps: [
    ps.fugashi
    ps.unidic-lite
    # Only for the tests' width check (tests/japanese.sh).
    ps.fonttools
  ]);
  # The fonts the tests measure ja_JP.json with (tests/japanese.sh).
  fonts = {
    latin = "${pkgs.inter}/share/fonts/truetype/InterVariable.ttf";
    cjk = "${pkgs.noto-fonts-cjk-sans}/share/fonts/opentype/noto-cjk/NotoSansCJK-VF.otf.ttc";
  };
in
pkgs.runCommand "nixbook-shell-japanese-ui"
  {
    src = fs.toSource {
      root = ./.;
      fileset = fs.unions [
        ./src/translations/ja_JP.json
        ./scripts/ja-ui-text.py
      ];
    };
    nativeBuildInputs = [ python ];
    passthru = {
      inherit python fonts;
    };
  }
  ''
    python3 -I $src/scripts/ja-ui-text.py generate $src/src/translations/ja_JP.json $out/translations
  ''
