{ pkgs }:
# Learning Japanese (scripts/ja-ui-text.py), built from only the translation,
# the script and the dictionary, so a QML edit doesn't redo them; qml.nix
# copies the output into the tree:
#   translations/ja_JP@{romaji,kana,furigana}.json  the interface's levels
#     (language.japanese.level), each string within the width of the English
#   assets/japanese/words.json  the word widget's deck: JMdict's common words
#     in wordfreq's order, with how often each is in the menus
let
  inherit (pkgs) lib;
  fs = lib.fileset;
  python = pkgs.python3.withPackages (ps: [
    ps.fugashi
    ps.unidic-lite
    ps.fonttools
    ps.wordfreq
  ]);
  # JMdict's common words (EDRDG, CC BY-SA 4.0) as JSON, from
  # scriptin/jmdict-simplified's weekly releases.
  jmdict = pkgs.fetchurl {
    name = "jmdict-eng-common.json.tgz";
    url = "https://github.com/scriptin/jmdict-simplified/releases/download/3.6.2%2B20261123231529/jmdict-eng-common-3.6.2%2B20261123231529.json.tgz";
    sha256 = "1sh56qakrjf4pp14c5lgw75nk3nr77n3zf6k36s24v2q1dycfbvd";
  };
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
      inherit python fonts jmdict;
    };
  }
  ''
    python3 -I $src/scripts/ja-ui-text.py generate $src/src/translations/ja_JP.json $out/translations \
      --latin ${fonts.latin} --cjk ${fonts.cjk}
    mkdir jmdict && tar -xzf ${jmdict} -C jmdict
    python3 -I $src/scripts/ja-ui-text.py deck $src/src/translations/ja_JP.json jmdict/*.json \
      $out/assets/japanese/words.json
    cat > $out/assets/japanese/ATTRIBUTION <<'EOF'
    words.json is made from JMdict (https://www.edrdg.org/jmdict/j_jmdict.html), the property
    of the Electronic Dictionary Research and Development Group, used under its licence
    (CC BY-SA 4.0), through jmdict-simplified (https://github.com/scriptin/jmdict-simplified);
    word order from wordfreq (https://github.com/rspeer/wordfreq, data CC BY-SA 4.0).
    EOF
  ''
