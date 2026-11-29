#!/usr/bin/env bash
# Learning Japanese: the word widget's schedule under node
# (japanese-tests.js), then the interface's translation (ja_JP.json: every
# string the QML asks for is translated, placeholders and markup kept, within
# the English's width but for the words listed in ALLOWED_WIDE) and the
# levels made from it (scripts/ja-ui-text.py: a few readings that must stay
# right).
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
shell="$(cd "$here/.." && pwd)"

if command -v node >/dev/null; then
  node "$here/japanese-tests.js"
else
  nix-shell -p nodejs --run "node '$here/japanese-tests.js'"
fi

# The generator's own tools and fonts (japanese-ui.nix), from the shell's
# pinned nixpkgs.
pkgs="import (import $shell/npins).nixpkgs { }"
env=$(nix-build --no-out-link -E "(import $shell/japanese-ui.nix { pkgs = $pkgs; }).passthru.python")
inter=$(nix-build --no-out-link -E "($pkgs).inter")
noto=$(nix-build --no-out-link -E "($pkgs).noto-fonts-cjk-sans")
latin="$inter/share/fonts/truetype/InterVariable.ttf"
cjk="$noto/share/fonts/opentype/noto-cjk/NotoSansCJK-VF.otf.ttc"
py="$env/bin/python3"
tool="$shell/scripts/ja-ui-text.py"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Every string Translation.tr() is given, as the code writes it.
"$py" -I - "$shell/src" "$tmp/keys.json" <<'EOF'
import json, os, re, sys
src, out = sys.argv[1], sys.argv[2]
pat = re.compile(r'Translation\.tr\(\s*("(?:[^"\\]|\\.)*")')
keys = set()
for root, _, files in os.walk(src):
    for f in files:
        if f.endswith((".qml", ".js")):
            for m in pat.finditer(open(os.path.join(root, f), encoding="utf-8").read()):
                try:
                    keys.add(json.loads(m.group(1)))
                except ValueError:
                    pass
json.dump(sorted(keys), open(out, "w"))
EOF

# The single words Japanese has no shorter natural form for, checked where
# they sit (rows that grow with their text, or text that elides).
ALLOWED_WIDE='^(Displays|Security|Desktop|Silent|or|Style|Tonal Spot|No|Float|Clipboard|Stopwatch|Overlay|Screenshot|No cut-in|No player|%1 variant|Blur widgets|Client secret|Tablet|Pair|Unpair|dirty|Unstar|City|In|Agent|Preset|Desktop widgets|Fade|Disk|Sign out|Smart clipboard|Font|Pixel|Text|Widgets|Variant|Profile|File|Project|Offline|Online|Projects|Arabic|Dutch|Greek|Hindi|Italian)$'

report=$("$py" -I "$tool" check "$shell/src/translations/ja_JP.json" --latin "$latin" --cjk "$cjk" --keys "$tmp/keys.json" || true)
failed=0
while IFS= read -r line; do
  case "$line" in
  "too wide "*)
    en=$(sed -E "s/^too wide \([^)]*\): '(.*)' → .*/\1/" <<<"$line")
    if ! grep -Eq "$ALLOWED_WIDE" <<<"$en"; then
      echo "FAIL - $line"
      failed=1
    fi
    ;;
  "placeholders differ"* | *untranslated*)
    echo "FAIL - $line"
    failed=1
    ;;
  esac
done <<<"$report"
[ "$failed" = 0 ] && echo "ok   - ja_JP.json: every string translated, placeholders kept, within its width"

# Readings and romaji that must stay right.
out=$("$py" -I "$tool" show "設定を開く" "まだ何もダウンロードしていません" "コンピューターを再起動しますか？" "今夜は新しい曲を聴く" "おやすみモード" "DAIと日本語を練習")
expect() {
  if grep -qF -- "$1" <<<"$out"; then
    echo "ok   - $1"
  else
    echo "FAIL - $1 not in:"
    echo "$out"
    failed=1
  fi
}
expect "romaji   Settei o hiraku"
expect "furigana 設定(せってい)を開(ひら)く"
expect "kana     まだなにもダウンロードしていません"
expect "romaji   Konpyuutaa o saikidou shimasu ka?"
expect "romaji   Kon'ya wa atarashii kyoku o kiku"
expect "romaji   Oyasumi moodo"
expect "romaji   DAI to nihongo o renshuu"

# The levels: generated, and no version wider than its budget.
"$py" -I "$tool" generate "$shell/src/translations/ja_JP.json" "$tmp/levels" --latin "$latin" --cjk "$cjk" >/dev/null
"$py" -I - "$tool" "$tmp/levels" "$latin" "$cjk" "$shell/src/translations/ja_JP.json" <<'EOF' || failed=1
import importlib.util, json, sys
tool, levels, latin, cjk, ja_path = sys.argv[1:]
spec = importlib.util.spec_from_file_location("t", tool); t = importlib.util.module_from_spec(spec); spec.loader.exec_module(t)
w = t.Widths(latin, cjk)
ja = json.load(open(ja_path))
bad = 0
for level in ("romaji", "kana", "furigana"):
    d = json.load(open(f"{levels}/ja_JP@{level}.json"))
    if len(d) < len(ja) - 5:
        print(f"FAIL - ja_JP@{level}.json has {len(d)} strings of {len(ja)}"); bad = 1
    for en, v in d.items():
        plain = ja[en][:-len(t.KEEP)].strip() if ja[en].endswith(t.KEEP) else ja[en]
        room = max(t.budget(w, en), w.line(plain))
        if w.line(v) > room + 1e-6:
            print(f"FAIL - {level} wider than its budget: {en!r} → {v!r}"); bad = 1
if not bad:
    print("ok   - romaji, kana and furigana within their widths")
sys.exit(bad)
EOF

exit "$failed"
