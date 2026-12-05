#!/usr/bin/env bash
# nixbook-anki-words (scripts/anki-words.py): DAI's practice words made into
# full cards, against a fake AnkiConnect and a fake VOICEVOX (MeCab is the
# real one). A word Kaishi has: its reading, recording, picture and accent;
# another: VOICEVOX's clip only when it says the checked reading with
# UniDic's first accent (from the kana when the kanji are misread), none
# when they disagree or the reading isn't sure (tagged); an older kana card
# upgraded, not doubled; the sentence's furigana and romaji, its audio only
# when read right; an emoji picture; an older note type brought up to date;
# Anki closed; the fields the same as the shell's (anki_cards.js).
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
shell="$(cd "$here/.." && pwd)"
tmp=$(mktemp -d)
# shellcheck disable=SC2329 # run by the trap
cleanup() {
  [ -n "${anki_pid:-}" ] && kill "$anki_pid" 2>/dev/null || true
  [ -n "${vv_pid:-}" ] && kill "$vv_pid" 2>/dev/null || true
  rm -rf "$tmp"
}
trap cleanup EXIT
failed=0
check() {
  if [ "$2" = "$3" ]; then echo "ok   - $1"; else
    echo "FAIL - $1"$'\n'"       expected: $2"$'\n'"       actual:   $3"
    failed=1
  fi
}

pkgs="import (import $shell/npins).nixpkgs { }"
env=$(nix-build --no-out-link -E "($pkgs).python3.withPackages (ps: [ ps.fugashi ps.unidic-lite ps.pillow ])")
emoji=$(nix-build --no-out-link -E "($pkgs).noto-fonts-color-emoji")
py="$env/bin/python3"

mkdir -p "$tmp/bin"
# ffmpeg: the clip as it came (the fake's WAV stands for the MP3).
# shellcheck disable=SC2016 # expanded by the stub, not here
printf '#!/usr/bin/env bash\nin=""; for a; do [ "$prev" = -i ] && in=$a; prev=$a; out=$a; done; cp "$in" "$out"\n' >"$tmp/bin/ffmpeg"
chmod +x "$tmp/bin/ffmpeg"
export PATH="$tmp/bin:$PATH"

aport=$((33000 + RANDOM % 1000))
vport=$((34000 + RANDOM % 1000))

cat >"$tmp/anki.py" <<'PY'
import json, re, sys
from http.server import BaseHTTPRequestHandler, HTTPServer
state = json.load(open(sys.argv[2]))
def save(): json.dump(state, open(sys.argv[2], "w"), ensure_ascii=False)
def find(query):
    m_note = re.search(r'"note:([^"]+)"', query)
    m_deck = re.search(r'"deck:([^"]+)"', query)
    m_word = re.search(r'(Word|Key):"((?:[^"\\]|\\.)*)"', query)
    field = m_word.group(1) if m_word else None
    word = re.sub(r"\\(.)", r"\1", m_word.group(2)) if m_word else None
    return [n["id"] for n in state["notes"]
            if (not m_note or n["model"] == m_note.group(1)) and (not m_deck or n["deck"] == m_deck.group(1))
            and (word is None or n["fields"].get(field) == word)]
class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_POST(self):
        req = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        a, p = req["action"], req.get("params", {})
        r, err = None, None
        if a == "modelNames": r = list(state["models"])
        elif a == "createModel": state["models"][p["modelName"]] = {"fields": p["inOrderFields"], "templates": p["cardTemplates"]}
        elif a == "modelFieldNames": r = state["models"][p["modelName"]]["fields"]
        elif a == "modelFieldAdd": state["models"][p["modelName"]]["fields"].append(p["fieldName"])
        elif a == "updateModelTemplates": state["models"][p["model"]["name"]]["templates"] = p["model"]["templates"]
        elif a == "updateModelStyling": state["models"][p["model"]["name"]]["css"] = p["model"]["css"]
        elif a == "createDeck": state["decks"] = sorted(set(state["decks"]) | {p["deck"]})
        elif a == "findNotes": r = find(p["query"])
        elif a == "notesInfo":
            r = [{"noteId": n["id"], "fields": {k: {"value": v} for k, v in n["fields"].items()}} for n in state["notes"] if n["id"] in p["notes"]]
        elif a == "storeMediaFile": state["media"][p["filename"]] = len(p["data"]); r = p["filename"]
        elif a == "addNote":
            n = p["note"]
            fields = state["models"][n["modelName"]]["fields"]
            bad = [f for f in n["fields"] if f not in fields]
            if bad: err = f"unknown fields {bad}"
            else:
                nid = 1000 + len(state["notes"])
                state["notes"].append({"id": nid, "model": n["modelName"], "deck": n["deckName"], "fields": n["fields"], "tags": n["tags"]})
                r = nid
        elif a == "updateNoteFields":
            for n in state["notes"]:
                if n["id"] == p["note"]["id"]: n["fields"].update(p["note"]["fields"])
        elif a == "addTags":
            for n in state["notes"]:
                if n["id"] in p["notes"]: n["tags"] += p["tags"].split()
        else: err = f"unsupported action {a}"
        save()
        body = json.dumps({"result": r, "error": err}).encode()
        self.send_response(200); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
HTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
PY

# VOICEVOX: what MeCab says (UniDic's first accent) unless the table
# decides otherwise for that text: {"text": {"said": "カナ", "accent": n}}.
cat >"$tmp/voicevox.py" <<'PY'
import json, re, sys, urllib.parse, fugashi
from http.server import BaseHTTPRequestHandler, HTTPServer
table = json.load(open(sys.argv[2]))
tag = fugashi.Tagger()
SMALL = set("ャュョァィゥェォヮ")
def moras(k):
    out = []
    for c in k:
        if c in SMALL and out: out[-1] += c
        elif "ァ" <= c <= "ヿ": out.append(c)
    return out
def hira2kata(s): return "".join(chr(ord(c) + 0x60) if "ぁ" <= c <= "ゖ" else c for c in s)
def query(text):
    if text in table:
        said, acc = table[text]["said"], table[text]["accent"]
    else:
        toks = list(tag(text))
        said = "".join(hira2kata(getattr(t.feature, "pron", "") or t.surface) for t in toks if getattr(t.feature, "pron", "*") != "*")
        a = getattr(toks[0].feature, "aType", "*") if len(toks) == 1 else "*"
        acc = int(re.findall(r"\d+", a)[0]) if a and a != "*" else 0
    ms = moras(said)
    acc = acc or len(ms)
    return {"accent_phrases": [{"moras": [{"text": m} for m in ms], "accent": acc}], "speedScale": 1}
class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def reply(self, body, kind="application/json"):
        self.send_response(200); self.send_header("Content-Type", kind); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
    def do_GET(self):
        if self.path.startswith("/version"): self.reply(b'"0.0"')
        elif self.path.startswith("/speakers"): self.reply(json.dumps([{"name": "No.7", "styles": [{"name": "アナウンス", "id": 30}]}]).encode())
    def do_POST(self):
        u = urllib.parse.urlparse(self.path); q = urllib.parse.parse_qs(u.query)
        body = self.rfile.read(int(self.headers.get("Content-Length") or 0))
        if u.path == "/audio_query": self.reply(json.dumps(query(q["text"][0]), ensure_ascii=False).encode())
        elif u.path == "/synthesis":
            open(sys.argv[3], "a").write(json.dumps("".join(m["text"] for p in json.loads(body)["accent_phrases"] for m in p["moras"]), ensure_ascii=False) + "\n")
            self.reply(b"RIFFfakewav", "audio/wav")
HTTPServer(("127.0.0.1", int(sys.argv[1])), H).serve_forever()
PY

cat >"$tmp/state.json" <<'JSON'
{"models": {"nixbook Japanese word": {"fields": ["Word", "Reading", "Meaning"], "templates": []},
            "Kaishi 1.5k": {"fields": ["Word", "Word Reading", "Word Meaning", "Word Audio", "Picture", "Pitch Accent", "Sentence"]}},
 "decks": ["Japanese", "Japanese::DAI practice", "Kaishi 1.5k"], "media": {},
 "notes": [
  {"id": 1, "model": "Kaishi 1.5k", "deck": "Kaishi 1.5k", "tags": [],
   "fields": {"Word": "大変", "Word Reading": "たいへん", "Word Meaning": "terrible", "Word Audio": "[sound:kaishi-taihen.mp3]",
              "Picture": "<img src=\"kaishi-taihen.webp\">", "Pitch Accent": "タ<span>イヘン</span>", "Sentence": ""}},
  {"id": 2, "model": "nixbook Japanese word", "deck": "Japanese::DAI practice", "tags": ["nixbook"],
   "fields": {"Word": "はやく", "Reading": "はやく", "Meaning": "early"}}
 ]}
JSON
cat >"$tmp/table.json" <<'JSON'
{"毎日": {"said": "マイニチ", "accent": 0},
 "考える": {"said": "カンガエル", "accent": 4}, "かんがえる": {"said": "カンガエル", "accent": 4},
 "早く起きます。": {"said": "ソウクオキマス", "accent": 0}}
JSON
: >"$tmp/said.log"
"$py" "$tmp/anki.py" "$aport" "$tmp/state.json" &
anki_pid=$!
"$py" "$tmp/voicevox.py" "$vport" "$tmp/table.json" "$tmp/said.log" &
vv_pid=$!
for _ in $(seq 50); do
  curl -s -o /dev/null "http://127.0.0.1:$vport/version" && curl -s -o /dev/null -d '{"action":"modelNames"}' "http://127.0.0.1:$aport" && break
  sleep 0.2
done

export NIXBOOK_ANKI_URL="http://127.0.0.1:$aport" NIXBOOK_VOICEVOX_URL="http://127.0.0.1:$vport" \
  NIXBOOK_JA_TEXT="$shell/scripts/ja-ui-text.py" NIXBOOK_EMOJI_FONT="$emoji/share/fonts/noto/NotoColorEmoji.ttf"
words='{"deck": "Japanese::DAI practice", "words": [
 {"word": "大変", "reading": "たいへん", "meaning": "tough", "emoji": "😩"},
 {"word": "完璧", "reading": "かんぺき", "meaning": "perfect", "mnemonic": "can-peck-it: perfect", "kanji": "完 complete + 璧 jewel",
  "sentence": "完璧な答えです。", "sentenceMeaning": "A perfect answer.", "emoji": "💯"},
 {"word": "毎日", "reading": "まいにち", "meaning": "every day"},
 {"word": "お疲れ様", "reading": "おつかれさま", "meaning": "thanks for your hard work", "sentence": "今日も大変でした。"},
 {"word": "考える", "reading": "かんがえる", "meaning": "to think"},
 {"word": "止める", "reading": "やめる", "meaning": "to quit"},
 {"word": "早く", "reading": "はやく", "meaning": "early", "sentence": "早く起きます。", "sentenceMeaning": "I get up early."}
]}'
out=$(printf '%s' "$words" | "$py" -I "$shell/scripts/anki-words.py" add)
q() { printf '%s' "$out" | "$py" -c "import json,sys; r=json.load(sys.stdin); w={x['word']:x for x in r['words']}; print($1)"; }
n() { "$py" -c "import json; s=json.load(open('$tmp/state.json')); m={x['fields']['Word']:x for x in s['notes'] if x['model']=='nixbook Japanese word'}; print($1)"; }

check "six added, the old kana card upgraded" "6 1 0" "$(q "r['added'], r['updated'], r['failed']")"
check "Kaishi's word: its recording, picture and accent" "kaishi kaishi" "$(q "w['大変']['audio'], w['大変']['picture']")"
check "  copied into the card" '[sound:kaishi-taihen.mp3] <img src="kaishi-taihen.webp"> タ<span>イヘン</span>' \
  "$(n "m['大変']['fields']['Word Audio'], m['大変']['fields']['Picture'], m['大変']['fields']['Pitch Accent']")"
check "another word: VOICEVOX, its accent checked" "voicevox checked emoji" "$(q "w['完璧']['audio'], w['完璧']['accent'], w['完璧']['picture']")"
check "  furigana, romaji, the drawn accent, the credit" "完璧[かんぺき] kanpeki True Voice: VOICEVOX:No.7" \
  "$(n "m['完璧']['fields']['Furigana'], m['完璧']['fields']['Romaji'], 'class=\"hi\"' in m['完璧']['fields']['Pitch Accent'], m['完璧']['fields']['Credit']")"
check "  the sentence's furigana, romaji, audio" "True True voicevox" \
  "$(n "' 完璧[かんぺき]' in ' '+m['完璧']['fields']['Sentence Furigana'], 'kanpeki' in m['完璧']['fields']['Sentence Romaji'].lower(), '$(q "w['完璧']['sentenceAudio']")'")"
check "  DAI's mnemonic and kanji kept" "can-peck-it: perfect|完 complete + 璧 jewel" "$(n "m['完璧']['fields']['Mnemonic'] + '|' + m['完璧']['fields']['Kanji']")"
check "  the picture stored as a PNG" "1" "$("$py" -c "import json; print(sum(1 for k in json.load(open('$tmp/state.json'))['media'] if k.startswith('nixbook-ja-picture-') and k.endswith('.png')))")"
check "the kanji read with the wrong accent: the kana's clip" "voicevox checked" "$(q "w['毎日']['audio'], w['毎日']['accent']")"
check "  said with UniDic's accent" "True" "$(n "'drop' in m['毎日']['fields']['Pitch Accent'] and m['毎日']['fields']['Pitch Accent'].index('drop') < m['毎日']['fields']['Pitch Accent'].index('イ')")"
check "VOICEVOX and UniDic disagree: no audio" "none: VOICEVOX and UniDic disagree on the accent" "$(q "w['考える']['audio']")"
check "  nor a credit" "" "$(n "m['考える']['fields']['Credit']")"
check "DAI's reading isn't the dictionary's: tagged, no audio" "True none: reading not checked" \
  "$(n "'nixbook-check-reading' in m['止める']['tags']") $(q "w['止める']['audio']")"
check "the old はやく card is now 早く" "早く early updated" "$(n "m['早く']['fields']['Word'], m['早く']['fields']['Meaning']") $(q "w['早く']['note']")"
check "  a conjugated form: its accent not checked, said so" "not checked accent not checked" \
  "$(q "w['早く']['accent']") $(n "m['早く']['fields']['Credit'].split(' · ')[-1]")"
check "  its sentence misread: no sentence audio" "True" "$(q "w['早く']['sentenceAudio'].startswith('none: VOICEVOX says ソウクオキマス')")"
check "  and the card is tagged for a look" "True" "$(n "'nixbook-check-reading' in m['早く']['tags']")"
check "no clip says ソウク or カンガエル with the wrong accent" "0" "$(grep -c 'ソウク' "$tmp/said.log" || true)"
check "the old note type: every field, the new templates" "True True" \
  "$("$py" -c "import json; m=json.load(open('$tmp/state.json'))['models']['nixbook Japanese word']; print(m['fields'][:3]==['Word','Reading','Meaning'] and len(m['fields'])==16, 'Recognise' in m['templates'])")"

fields_py=$("$py" -I "$shell/scripts/anki-words.py" model | "$py" -c "import json,sys; print(','.join(json.load(sys.stdin)['inOrderFields']))")
fields_js=$("$py" -c "import re; s=open('$shell/src/modules/common/functions/anki_cards.js').read(); m=re.search(r'var WORD_FIELDS = \[(.*?)\];', s, re.S); print(','.join(re.findall(r'\"([^\"]+)\"', m.group(1))))")
check "kana inside a word: furigana over each kanji" "お 疲[つか]れ 様[さま]" "$(n "m['お疲れ様']['fields']['Furigana']")"
check "the copula apart in the romaji" "True" "$(n "'taihen deshita' in m['お疲れ様']['fields']['Sentence Romaji'].lower()")"
check "the same fields as the shell's (anki_cards.js)" "$fields_py" "$fields_js"

# DAI's grammar cards.
grammar='{"deck": "Japanese::Grammar", "items": [
 {"kind": "fix", "point": "〜に会う", "wrong": "先生を会います。", "sentence": "先生に会います。", "answer": "に",
  "meaning": "I meet the teacher.", "rule": "The person you meet takes に."},
 {"kind": "fill", "point": "past polite", "sentence": "映画を見ました。", "blank": "見ました", "hint": "見る, past, polite",
  "meaning": "I watched a film.", "rule": "〜ます → 〜ました for the past."},
 {"kind": "fill", "point": "x", "sentence": "映画を見ました。", "blank": "食べました"},
 {"kind": "fix", "point": "x", "wrong": "同じ。", "sentence": "同じ。"}
]}'
gout=$(printf '%s' "$grammar" | "$py" -I "$shell/scripts/anki-words.py" grammar)
gq() { printf '%s' "$gout" | "$py" -c "import json,sys; r=json.load(sys.stdin); print($1)"; }
g() { "$py" -c "import json; s=json.load(open('$tmp/state.json')); m={x['fields']['Sentence']:x for x in s['notes'] if x['model']=='nixbook Japanese grammar'}; print($1)"; }
check "grammar: two cards, the bad items refused" "2 0 2" "$(gq "r['added'], r['updated'], r['failed']")"
check "  a fix card: what was written, the right sentence, the rule" "Fix it|先生を会います。|The person you meet takes に." \
  "$(g "'|'.join([m['先生に会います。']['fields'][k] for k in ('Kind', 'Prompt', 'Rule')])")"
check "  a fill card: the gap, the form in bold behind" "映画を＿＿。 True" \
  "$(g "m['映画を見ました。']['fields']['Prompt'], '<b>' in m['映画を見ました。']['fields']['Sentence Furigana']")"
check "  furigana, romaji and checked audio of the right sentence" "True True voicevox" \
  "$(g "' 先生[せんせい]' in ' '+m['先生に会います。']['fields']['Sentence Furigana'], 'sensei' in m['先生に会います。']['fields']['Sentence Romaji'].lower()") $(gq "r['items'][0]['audio']")"
check "  tagged with its point" "True" "$(g "'grammar::〜に会う' in m['先生に会います。']['tags']")"
again=$(printf '%s' "$grammar" | "$py" -I "$shell/scripts/anki-words.py" grammar)
check "grammar again: updated, not doubled" "0 2" "$(printf '%s' "$again" | "$py" -c "import json,sys; r=json.load(sys.stdin); print(r['added'], r['updated'])")"
gfields_py=$("$py" -I "$shell/scripts/anki-words.py" model grammar | "$py" -c "import json,sys; print(','.join(json.load(sys.stdin)['inOrderFields']))")
gfields_js=$("$py" -c "import re; s=open('$shell/src/modules/common/functions/anki_cards.js').read(); m=re.search(r'var GRAMMAR_FIELDS = \[(.*?)\];', s, re.S); print(','.join(re.findall(r'\"([^\"]+)\"', m.group(1))))")
check "grammar: the same fields as the shell's (anki_cards.js)" "$gfields_py" "$gfields_js"

# A clip that can't be made (ffmpeg failing): the word still added, without
# audio, and the run ends well (a failed run is tried again, VOICEVOX and
# all, so one bad clip used to keep the whole batch waiting).
mkdir -p "$tmp/badbin"
printf '#!/usr/bin/env bash\necho "ffmpeg broke" >&2\nexit 1\n' >"$tmp/badbin/ffmpeg"
chmod +x "$tmp/badbin/ffmpeg"
set +e
broken=$(printf '%s' '{"deck": "Japanese::DAI practice", "words": [{"word": "猫", "reading": "ねこ", "meaning": "cat"}]}' |
  PATH="$tmp/badbin:$PATH" "$py" -I "$shell/scripts/anki-words.py" add 2>/dev/null)
code=$?
set -e
check "ffmpeg failing: exit 0, the word added without audio" "0 1 0 True" \
  "$code $(printf '%s' "$broken" | "$py" -c "import json,sys; r=json.load(sys.stdin); print(r['added'], r['failed'], r['words'][0]['audio'].startswith('none: VOICEVOX'))")"
check "  its card has no sound" "" "$(n "m['猫']['fields']['Word Audio']")"

set +e
closed=$(printf '%s' "$words" | NIXBOOK_ANKI_URL="http://127.0.0.1:1" "$py" -I "$shell/scripts/anki-words.py" add)
code=$?
set -e
check "Anki closed: exit 2, said" "2 True" "$code $(printf '%s' "$closed" | "$py" -c "import json,sys; print('unreachable' in json.load(sys.stdin)['error'])")"

[ "$failed" = 0 ] && echo "all passed"
exit "$failed"
