#!/usr/bin/env bash
# Learning Japanese: what goes to and comes from Anki under node
# (anki-tests.js), DAI's practice prompt (japanese-practice-tests.js), then the interface's translation (ja_JP.json: every
# string the QML asks for is translated, placeholders and markup kept, within
# the English's width but for the words listed in ALLOWED_WIDE) and the
# levels made from it (scripts/ja-ui-text.py: a few readings that must stay
# right).
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
shell="$(cd "$here/.." && pwd)"

if command -v node >/dev/null; then
  node "$here/anki-tests.js"
  node "$here/japanese-practice-tests.js"
else
  nix-shell -p nodejs --run "node '$here/anki-tests.js' && node '$here/japanese-practice-tests.js'"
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

# The readings: one per Japanese string, none for a string with nothing
# Japanese in it.
"$py" -I "$tool" generate "$shell/src/translations/ja_JP.json" "$tmp/readings" >/dev/null
"$py" -I - "$tmp/readings/ja_JP@reading.json" "$shell/src/translations/ja_JP.json" <<'EOF' || failed=1
import json, re, sys
readings, ja = (json.load(open(p)) for p in sys.argv[1:])
jp = re.compile("[\u3040-\u30ff\u4e00-\u9fff]")
bad = 0
missing = [k for k, v in ja.items() if jp.search(v) and not readings.get(k)]
if missing:
    print(f"FAIL - {len(missing)} Japanese strings have no reading, e.g. {missing[:3]}"); bad = 1
latin = [k for k in readings if not jp.search(ja.get(k, ""))]
if latin:
    print(f"FAIL - readings for strings with nothing Japanese: {latin[:3]}"); bad = 1
for key, want in {"Settings": "Settei", "Save": "Hozon"}.items():
    if key in readings and readings[key] != want:
        print(f"FAIL - reading of {key!r} is {readings[key]!r}, not {want!r}"); bad = 1
if jp.search("".join(readings.values())):
    print("FAIL - a reading has kana or kanji in it"); bad = 1
if not bad:
    print(f"ok   - {len(readings)} readings, one per Japanese string")
sys.exit(bad)
EOF

# The reading helper (nixbook-ja-reading: ja-ui-text.py serve), for Japanese
# that isn't the shell's own: a JSON string per line, its romaji back.
served=$(printf '%s\n' '"今夜は新しい曲を聴く"' '"11月30日(月)"' '"12月1日"' '"Hello"' | "$py" -I "$tool" serve)
for want in '"r": "Kon'"'"'ya wa atarashii kyoku o kiku"' '"r": "11-gatsu 30-nichi (getsu)"' '"r": "12-gatsu tsuitachi"' '"t": "Hello", "r": ""'; do
  if grep -qF -- "$want" <<<"$served"; then
    echo "ok   - serve $want"
  else
    echo "FAIL - serve: $want not in:"
    echo "$served"
    failed=1
  fi
done

exit "$failed"
