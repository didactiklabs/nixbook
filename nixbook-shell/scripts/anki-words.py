#!/usr/bin/env python3
"""DAI's practice words made into full Anki cards (nixbook-anki-words).

What DAI gives at a recap (the word as it is written, its reading in kana,
the meaning, a mnemonic, the kanji's parts, an example sentence and its
meaning, an emoji) becomes a "nixbook Japanese word" note like Kaishi's: the
word with furigana and romaji, the sentence with furigana and romaji, audio
of both, a picture.

Nothing here may teach wrong Japanese, so every reading and every sound is
checked, and what can't be checked is left out rather than guessed:

  - the reading: Kaishi's when Kaishi has the word (a curated deck), else
    DAI's when MeCab (unidic) reads the word the same way; when they
    disagree the note is tagged nixbook-check-reading and gets no made-up
    audio;
  - the audio: Kaishi's recording when Kaishi has the word, else VOICEVOX
    (offline), kept only when what VOICEVOX says (its own moras) is the
    checked reading: first from the text as written, then from the kana;
    neither matching, no audio;
  - the word's pitch accent: VOICEVOX's (its OpenJTalk dictionary) must be
    the one UniDic (an independent dictionary) gives first for the word.
    Measured on Kaishi's 1,500 words against their curated accents
    (2026-12-01): VOICEVOX alone is right 96.3 % of the time; agreeing with
    UniDic's first accent, 98.2 %, nearly every other case a second accent
    Japanese also says (考える 3 or 4); giving another accent (2.5 % of
    words), it and UniDic are each right about half the time, so there is
    no audio; a word UniDic can't check (a conjugated form, whose UniDic
    accent is its dictionary form's: 早く is [1], 早い [2]; an expression
    of several words, お疲れ様) keeps VOICEVOX's (90.3 % right) and the
    card says the accent wasn't checked;
  - the sentence's furigana and romaji come from MeCab, and its audio,
    made from the sentence as written, must say what MeCab reads (its
    accent isn't checked: nothing to check it against);
  - the picture: Kaishi's illustration, else DAI's emoji drawn as a small
    picture (Noto Color Emoji), nothing fetched from the internet.

  nixbook-anki-words add     stdin {deck, words: [{word, reading, meaning,
                             mnemonic, kanji, sentence, sentenceMeaning,
                             emoji}], tags} → one JSON report line; a note of
                             the deck with that word (or its kana) is
                             updated, not doubled
  nixbook-anki-words grammar stdin {deck, items: [{kind fix|fill, point,
                             sentence, wrong | blank, answer, hint, meaning,
                             rule}], tags} → one JSON report line: DAI's
                             grammar cards (a sentence to fix, or with a gap),
                             furigana, romaji and checked audio of the right
                             sentence; the same card updated, not doubled
  nixbook-anki-words model [grammar]   the note type as JSON (tests)
  nixbook-anki-words say TEXT KANA OUT.mp3   one checked clip (to try)

Environment: NIXBOOK_ANKI_URL (AnkiConnect, 127.0.0.1:8765),
NIXBOOK_JA_TEXT (ja-ui-text.py), NIXBOOK_EMOJI_FONT, NIXBOOK_VOICEVOX
(the engine's command), NIXBOOK_VOICEVOX_URL (an engine already running),
NIXBOOK_VOICEVOX_SPEAKER (style id).
"""

import base64
import hashlib
import importlib.util
import io
import json
import os
import re
import socket
import subprocess
import sys
import tempfile
import time
import urllib.parse
import urllib.request

ANKI_URL = os.environ.get("NIXBOOK_ANKI_URL", "http://127.0.0.1:8765")
# No.7, アナウンス: a newsreader's standard Japanese.
SPEAKER = int(os.environ.get("NIXBOOK_VOICEVOX_SPEAKER", "30"))
SPEED = 0.9  # a little slower than VOICEVOX's own pace, for a learner
KAISHI_MODELS = ["Kaishi 1.5k"]
CHECK_TAG = "nixbook-check-reading"

# ---------------------------------------------------------------- the note type
# AnkiCards.models() (anki_cards.js) creates the same one when this helper
# isn't installed: keep the field list in step (tests/anki.sh compares).

MODEL = "nixbook Japanese word"
FIELDS = [
    "Word", "Reading", "Meaning", "Romaji", "Furigana", "Pitch Accent", "Mnemonic", "Kanji",
    "Sentence", "Sentence Furigana", "Sentence Romaji", "Sentence Meaning",
    "Word Audio", "Sentence Audio", "Picture", "Credit",
]
CSS = """.card { font-family: 'Noto Sans CJK JP', 'Noto Sans JP', sans-serif; font-size: 22px; text-align: center; line-height: 1.5; }
.big { font-size: 64px; }
.sentence { font-size: 26px; margin-top: 18px; }
.romaji { font-size: 18px; opacity: 0.7; font-style: italic; }
.meaning { font-size: 22px; margin: 6px 0 4px; }
.small { font-size: 18px; }
.picture img { max-height: 160px; margin: 10px 0; }
.mnemonic, .kanji { font-size: 17px; text-align: left; max-width: 34em; margin: 14px auto 0; padding: 8px 12px; border-radius: 10px; background: rgba(127, 127, 127, 0.12); }
.credit { font-size: 12px; opacity: 0.45; margin-top: 16px; }
.pitch { font-size: 22px; letter-spacing: 0.05em; }
.pitch .hi { border-top: 2px solid currentColor; }
.pitch .drop { border-right: 2px solid currentColor; padding-right: 1px; }
ruby rt { font-size: 0.45em; }"""
FRONT = """<div lang="ja"><div class=big>{{Word}}</div>
{{#Sentence}}<div class=sentence>{{Sentence}}</div>{{/Sentence}}</div>"""
BACK = """<div lang="ja"><div class=big>{{furigana:Furigana}}</div>
<div class=romaji>{{Romaji}}</div>
{{#Pitch Accent}}<div class=pitch>{{Pitch Accent}}</div>{{/Pitch Accent}}
<div class=meaning>{{Meaning}}</div>
{{Word Audio}}
{{#Picture}}<div class=picture>{{Picture}}</div>{{/Picture}}
{{#Sentence}}<div class=sentence>{{furigana:Sentence Furigana}}</div>
<div class=romaji>{{Sentence Romaji}}</div>
<div class="meaning small">{{Sentence Meaning}}</div>
{{Sentence Audio}}{{/Sentence}}
{{#Mnemonic}}<div class=mnemonic>💡 {{Mnemonic}}</div>{{/Mnemonic}}
{{#Kanji}}<div class=kanji>{{Kanji}}</div>{{/Kanji}}
{{#Credit}}<div class=credit>{{Credit}}</div>{{/Credit}}</div>"""
TEMPLATE = "Recognise"


def model_json():
    return {
        "modelName": MODEL,
        "inOrderFields": FIELDS,
        "css": CSS,
        "cardTemplates": [{"Name": TEMPLATE, "Front": FRONT, "Back": BACK}],
    }


# DAI's grammar cards (a lesson's recap): one note type, one card each.
# "fix": a sentence the learner wrote, its mistake to correct; "fill": a
# sentence with the lesson's form taken out. The back: the right sentence
# with furigana, romaji, meaning, checked audio, the rule in a line.
# AnkiCards.grammarModel (anki_cards.js) creates the same one without this
# helper: keep the field list in step (tests/anki-words.sh compares).
GRAMMAR_MODEL = "nixbook Japanese grammar"
GRAMMAR_FIELDS = [
    "Point", "Kind", "Prompt", "Prompt Furigana", "Hint", "Sentence", "Sentence Furigana", "Sentence Romaji",
    "Meaning", "Answer", "Rule", "Audio", "Credit", "Key",
]
GRAMMAR_CSS = CSS + """
.kind { font-size: 15px; opacity: 0.7; letter-spacing: 0.04em; }
.prompt { font-size: 30px; margin-top: 10px; }
.hint { font-size: 18px; opacity: 0.8; margin-top: 8px; }
.rule { font-size: 18px; text-align: left; max-width: 34em; margin: 14px auto 0; padding: 8px 12px; border-radius: 10px; background: rgba(127, 127, 127, 0.12); }"""
GRAMMAR_FRONT = """<div class=kind>{{Kind}} · {{Point}}</div>
<div lang="ja" class=prompt>{{Prompt}}</div>
{{#Hint}}<div class=hint>{{Hint}}</div>{{/Hint}}"""
GRAMMAR_BACK = """{{FrontSide}}<hr id=answer>
<div lang="ja" class=sentence>{{furigana:Sentence Furigana}}</div>
<div class=romaji>{{Sentence Romaji}}</div>
<div class=meaning>{{Meaning}}</div>
{{Audio}}
{{#Rule}}<div class=rule>📐 {{Rule}}</div>{{/Rule}}
{{#Credit}}<div class=credit>{{Credit}}</div>{{/Credit}}"""
GRAMMAR_TEMPLATE = "Practise"


def grammar_model_json():
    return {
        "modelName": GRAMMAR_MODEL,
        "inOrderFields": GRAMMAR_FIELDS,
        "css": GRAMMAR_CSS,
        "cardTemplates": [{"Name": GRAMMAR_TEMPLATE, "Front": GRAMMAR_FRONT, "Back": GRAMMAR_BACK}],
    }


# ---------------------------------------------------------------- AnkiConnect


class AnkiError(Exception):
    pass


def anki(action, **params):
    body = json.dumps({"action": action, "version": 6, "params": params}).encode()
    try:
        with urllib.request.urlopen(urllib.request.Request(ANKI_URL, body), timeout=30) as r:
            reply = json.loads(r.read())
    except OSError as e:
        raise AnkiError(f"unreachable: {e}") from e
    if reply.get("error"):
        raise AnkiError(f"{action}: {reply['error']}")
    return reply.get("result")


def ensure_model():
    """The note type, made or brought up to date (fields added, templates
    and style rewritten: nothing of a note is lost)."""
    if MODEL not in (anki("modelNames") or []):
        anki("createModel", **model_json())
        return
    have = anki("modelFieldNames", modelName=MODEL) or []
    for name in FIELDS:
        if name not in have:
            anki("modelFieldAdd", modelName=MODEL, fieldName=name, index=len(have))
            have.append(name)
    anki("updateModelTemplates", model={"name": MODEL, "templates": {TEMPLATE: {"Front": FRONT, "Back": BACK}}})
    anki("updateModelStyling", model={"name": MODEL, "css": CSS})


def ensure_grammar_model():
    """As ensure_model, for the grammar cards."""
    if GRAMMAR_MODEL not in (anki("modelNames") or []):
        anki("createModel", **grammar_model_json())
        return
    have = anki("modelFieldNames", modelName=GRAMMAR_MODEL) or []
    for name in GRAMMAR_FIELDS:
        if name not in have:
            anki("modelFieldAdd", modelName=GRAMMAR_MODEL, fieldName=name, index=len(have))
            have.append(name)
    anki("updateModelTemplates", model={"name": GRAMMAR_MODEL, "templates": {GRAMMAR_TEMPLATE: {"Front": GRAMMAR_FRONT, "Back": GRAMMAR_BACK}}})
    anki("updateModelStyling", model={"name": GRAMMAR_MODEL, "css": GRAMMAR_CSS})


def search_value(v):
    return '"' + v.replace("\\", "\\\\").replace('"', '\\"').replace("*", "\\*").replace("_", "\\_") + '"'


def kaishi_note(word):
    for m in KAISHI_MODELS:
        try:
            ids = anki("findNotes", query=f'"note:{m}" Word:{search_value(word)}')
        except AnkiError:
            continue
        if ids:
            info = anki("notesInfo", notes=ids[:1])[0]
            return {k: v["value"] for k, v in info["fields"].items()}
    return None


# ---------------------------------------------------------------- reading


def load_ja():
    path = os.environ.get("NIXBOOK_JA_TEXT") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "ja-ui-text.py")
    spec = importlib.util.spec_from_file_location("ja_ui_text", path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


JA = None
TOK = None


def ja():
    global JA, TOK
    if JA is None:
        JA = load_ja()
        TOK = JA.Tokenizer()
    return JA, TOK


def sound_key(kana):
    """Two spellings of one sound compare equal: おう/おお/オー, えい/ええ,
    を/お, づ/ず; no accent or pause marks."""
    j, _ = ja()
    r = j.kana_romaji(j.to_hira(re.sub(r"[^぀-ヿー]", "", kana)))
    r = r.replace("'", "").replace("wo", "o")
    r = re.sub(r"ou", "oo", r)
    r = re.sub(r"ei", "ee", r)
    return re.sub(r"[^a-z]", "", r)


def mecab_reading(text):
    _, tok = ja()
    return "".join(t.reading for t in tok(text) if t.jp)


def mecab_sound(text):
    _, tok = ja()
    return "".join(t.pron for t in tok(text) if t.jp)


def anki_furigana(tokens_forms):
    """[(surface, reading)] → Anki's furigana text: 起[お]こりました, a
    space before each kanji group so the bracket covers only it."""
    j, _ = ja()
    out = ""
    for surf, read in tokens_forms:
        if not (j.has_kanji(surf) and read):
            out += surf
            continue
        hira = j.to_hira(read)
        pre = 0
        while pre < len(surf) and pre < len(hira) and not j.has_kanji(surf[pre]) and j.to_hira(surf[pre]) == hira[pre]:
            pre += 1
        suf = 0
        while (suf < len(surf) - pre and suf < len(hira) - pre and not j.has_kanji(surf[-1 - suf])
               and j.to_hira(surf[-1 - suf]) == hira[-1 - suf]):
            suf += 1
        core, core_read = surf[pre:len(surf) - suf], hira[pre:len(hira) - suf]
        if not core_read:
            out += surf
            continue
        out += surf[:pre] + split_core(core, core_read) + surf[len(surf) - suf:]
    return out.strip()


def split_core(core, read):
    """Kana inside a word (疲れ様) cut its furigana in pieces, each kanji
    run over its own kana: " 疲[つか]れ 様[さま]"; one bracket for the whole
    when the kana can't be placed."""
    j, _ = ja()
    runs = re.findall(r"[^ぁ-ゖァ-ヺ]+|[ぁ-ゖァ-ヺ]+", core)
    if len(runs) > 1:
        pattern = "".join("(.+?)" if j.has_kanji(r) else re.escape(j.to_hira(r)) for r in runs)
        m = re.fullmatch(pattern, read)
        if m:
            groups = iter(m.groups())
            return "".join(" " + r + "[" + next(groups) + "]" if j.has_kanji(r) else r for r in runs)
    return " " + core + "[" + read + "]"


def sentence_parts(sentence):
    j, tok = ja()
    tokens = tok(sentence)
    return {
        "furigana": anki_furigana([(t.space + t.surface, t.reading) if not t.space else (t.surface, t.reading) for t in tokens]),
        "romaji": j.romaji(tokens),
        "sound": "".join(t.pron for t in tokens if t.jp),
    }


# ---------------------------------------------------------------- VOICEVOX


class Voice:
    """An engine for the clips of one run: the one at NIXBOOK_VOICEVOX_URL,
    else voicevox-engine started on a free local port and stopped after."""

    def __init__(self):
        self.url = os.environ.get("NIXBOOK_VOICEVOX_URL", "").rstrip("/")
        self.proc = None
        self.failed = ""
        self.name = ""

    def start(self):
        if self.url or self.failed:
            return bool(self.url)
        cmd = os.environ.get("NIXBOOK_VOICEVOX", "voicevox-engine")
        s = socket.socket()
        s.bind(("127.0.0.1", 0))
        port = s.getsockname()[1]
        s.close()
        try:
            self.proc = subprocess.Popen([cmd, "--host", "127.0.0.1", "--port", str(port)],
                                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        except OSError as e:
            self.failed = f"no VOICEVOX ({e})"
            return False
        url = f"http://127.0.0.1:{port}"
        for _ in range(240):
            if self.proc.poll() is not None:
                self.failed = "VOICEVOX stopped while starting"
                return False
            try:
                urllib.request.urlopen(url + "/version", timeout=2).read()
                self.url = url
                return True
            except OSError:
                time.sleep(0.5)
        self.failed = "VOICEVOX didn't start"
        self.stop()
        return False

    def stop(self):
        if self.proc and self.proc.poll() is None:
            self.proc.terminate()
            try:
                self.proc.wait(10)
            except subprocess.TimeoutExpired:
                self.proc.kill()

    def post(self, path, query, body=None, timeout=120):
        url = f"{self.url}{path}?{urllib.parse.urlencode(query)}"
        data = json.dumps(body).encode() if body is not None else b""
        req = urllib.request.Request(url, data, {"Content-Type": "application/json"}, method="POST")
        with urllib.request.urlopen(req, timeout=timeout) as r:
            return r.read()

    def speaker_name(self):
        if self.name:
            return self.name
        try:
            with urllib.request.urlopen(self.url + "/speakers", timeout=10) as r:
                for sp in json.loads(r.read()):
                    for st in sp.get("styles", []):
                        if st.get("id") == SPEAKER:
                            self.name = sp["name"]
        except OSError:
            pass
        return self.name or f"speaker {SPEAKER}"

    def query(self, text):
        q = json.loads(self.post("/audio_query", {"text": text, "speaker": SPEAKER}))
        said = "".join(m["text"] for p in q["accent_phrases"] for m in p["moras"])
        return q, said

    def say(self, candidates, expected, word=None):
        """The first candidate text whose spoken moras are EXPECTED's sound
        (and, for a WORD, whose accent UniDic doesn't contradict) →
        (mp3 bytes, which, accent) or (None, why, None); accent =
        {moras, nucleus, checked: True | None (no single UniDic entry)}."""
        if not self.start():
            return None, self.failed, None
        want = sound_key(expected)
        if not want:
            return None, "nothing to say", None
        heard, contradicted = [], []
        for text in candidates:
            if not text:
                continue
            try:
                q, said = self.query(text)
            except (OSError, ValueError, KeyError) as e:
                return None, f"VOICEVOX: {e}", None
            if sound_key(said) != want:
                heard.append(said)
                continue
            accent = None
            if word is not None:
                accent = word_accent(word, q)
                if accent["checked"] is False:
                    contradicted.append(accent)
                    continue
            q["speedScale"] = SPEED
            q["outputSamplingRate"] = 24000
            # A clip that can't be made (VOICEVOX gone mid-run, ffmpeg
            # failing) leaves the card without it, as an unchecked reading
            # does: the word is still added.
            try:
                wav = self.post("/synthesis", {"speaker": SPEAKER}, q)
                return to_mp3(wav), text, accent
            except (OSError, subprocess.SubprocessError) as e:
                return None, f"VOICEVOX: {e}", None
        if contradicted:
            return None, "VOICEVOX and UniDic disagree on the accent", None
        return None, f"VOICEVOX says {' / '.join(heard)}, not {expected}", None


def word_accent(word, q):
    """VOICEVOX's accent for a word, checked against the first of UniDic's
    accent types (aType: "0", "1,0"…, the usual one first): True, False,
    or None when UniDic can't tell (several words, or a conjugated form:
    aType is the dictionary form's). A flat word and one dropping after its
    last mora sound the same alone, so both count as 0."""
    ph = q["accent_phrases"]
    moras = [m["text"] for p in ph for m in p["moras"]]
    if len(ph) != 1:
        return {"moras": moras, "nucleus": None, "checked": None}
    n = len(moras)
    v = ph[0]["accent"]
    v = 0 if v in (0, n) else v
    _, tok = ja()
    toks = list(tok.tagger(word))
    f = toks[0].feature if len(toks) == 1 else None
    c_form = str(getattr(f, "cForm", "*") or "*") if f is not None else ""
    a = getattr(f, "aType", None) if f is not None and (c_form == "*" or c_form.startswith("終止形")) else None
    types = [int(x) for x in re.findall(r"\d+", a or "")]
    if not types:
        return {"moras": moras, "nucleus": v, "checked": None}
    first = 0 if types[0] in (0, n) else types[0]
    return {"moras": moras, "nucleus": v, "checked": v == first}


def pitch_html(moras, nucleus):
    """The accent drawn as Kaishi does: a line over the high moras, a tick
    where the pitch drops (none: flat). Moras in katakana, as VOICEVOX
    gives them."""
    if not moras or nucleus is None:
        return ""
    n = len(moras)
    high = [False] * n
    if nucleus == 1:
        high[0] = True
    else:
        for i in range(1, nucleus if nucleus else n):
            high[i] = True
    out = ""
    for i, m in enumerate(moras):
        cls = ("hi" if high[i] else "") + (" drop" if nucleus and i == nucleus - 1 else "")
        out += f'<span class="{cls.strip()}">{esc(m)}</span>' if cls.strip() else esc(m)
    return out


def to_mp3(wav):
    with tempfile.TemporaryDirectory() as d:
        src, dst = os.path.join(d, "in.wav"), os.path.join(d, "out.mp3")
        with open(src, "wb") as f:
            f.write(wav)
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", src, "-codec:a", "libmp3lame", "-q:a", "4", dst], check=True)
        with open(dst, "rb") as f:
            return f.read()


# ---------------------------------------------------------------- picture


def emoji_png(emoji):
    font = os.environ.get("NIXBOOK_EMOJI_FONT", "")
    if not emoji or not font or not os.path.exists(font):
        return None
    try:
        from PIL import Image, ImageDraw, ImageFont
    except ImportError:
        return None
    f = ImageFont.truetype(font, 109)  # Noto Color Emoji's only bitmap size
    img = Image.new("RGBA", (160, 160), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    box = d.textbbox((0, 0), emoji, font=f, embedded_color=True)
    w, h = box[2] - box[0], box[3] - box[1]
    if w <= 0 or h <= 0:
        return None
    d.text(((160 - w) / 2 - box[0], (160 - h) / 2 - box[1]), emoji, font=f, embedded_color=True)
    out = io.BytesIO()
    img.save(out, "PNG", optimize=True)
    return out.getvalue()


def store(name, data):
    anki("storeMediaFile", filename=name, data=base64.b64encode(data).decode())
    return name


def media_name(kind, text, ext):
    return f"nixbook-ja-{kind}-{hashlib.sha1(text.encode()).hexdigest()[:16]}.{ext}"


# ---------------------------------------------------------------- a word


def esc(t):
    return str(t or "").replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").strip()


def make_fields(entry, voice):
    """→ (fields, tags, report) for one word."""
    j, _ = ja()
    word = str(entry.get("word") or "").strip()
    reading = j.to_hira(str(entry.get("reading") or "").strip()) or (word if not j.has_kanji(word) else "")
    report = {"word": word}
    tags = []
    kaishi = kaishi_note(word)
    if kaishi and kaishi.get("Word Reading"):
        k_read = j.to_hira(re.sub(r"<[^>]+>", "", kaishi["Word Reading"]))
        if reading and sound_key(k_read) != sound_key(reading):
            report["readingFixed"] = f"{reading} → {k_read} (Kaishi)"
        reading = k_read
        trusted = True
    else:
        m = j.to_hira(mecab_reading(word)) if j.has_kanji(word) else word
        trusted = bool(reading) and sound_key(m) == sound_key(reading)
        if not trusted:
            tags.append(CHECK_TAG)
            report["check"] = f"DAI reads {reading or '?'}, the dictionary {m or '?'}"
            reading = reading or m

    f = {k: "" for k in FIELDS}
    f["Word"] = esc(word)
    f["Reading"] = esc(reading)
    f["Meaning"] = esc(entry.get("meaning"))
    f["Romaji"] = esc(j.kana_romaji(reading).replace("'", "") if reading else "")
    f["Furigana"] = esc(anki_furigana([(word, reading)])) or esc(word)
    f["Mnemonic"] = esc(entry.get("mnemonic"))
    f["Kanji"] = esc(entry.get("kanji"))
    credits = []
    notes = []

    # The word's audio and pitch accent.
    if kaishi and kaishi.get("Pitch Accent"):
        f["Pitch Accent"] = kaishi["Pitch Accent"]
    if kaishi and "[sound:" in (kaishi.get("Word Audio") or ""):
        f["Word Audio"] = kaishi["Word Audio"]
        report["audio"] = "kaishi"
    elif trusted:
        mp3, why, accent = voice.say([word, reading] if j.has_kanji(word) else [word], reading, word=word)
        if mp3:
            f["Word Audio"] = f"[sound:{store(media_name('word', word + '|' + reading, 'mp3'), mp3)}]"
            report["audio"] = "voicevox"
            credits.append(voice.speaker_name())
            if accent and not f["Pitch Accent"]:
                f["Pitch Accent"] = pitch_html(accent["moras"], accent["nucleus"])
            if accent and accent["checked"] is None:
                notes.append("accent not checked")
                report["accent"] = "not checked"
            else:
                report["accent"] = "checked"
        else:
            report["audio"] = "none: " + why
    else:
        report["audio"] = "none: reading not checked"

    # The sentence: DAI's, else Kaishi's (with its recording).
    sentence = str(entry.get("sentence") or "").strip()
    if sentence:
        parts = sentence_parts(sentence)
        f["Sentence"] = esc(sentence).replace(esc(word), f"<b>{esc(word)}</b>", 1) if word else esc(sentence)
        f["Sentence Furigana"] = esc(parts["furigana"])
        f["Sentence Romaji"] = esc(parts["romaji"])
        f["Sentence Meaning"] = esc(entry.get("sentenceMeaning"))
        # From the text as written only: read from kana, VOICEVOX's accent
        # is worse (84 % right for words, against 96 %), and a sentence's
        # accent has no dictionary to be checked against.
        mp3, why, _ = voice.say([sentence], parts["sound"])
        if mp3:
            f["Sentence Audio"] = f"[sound:{store(media_name('sentence', sentence, 'mp3'), mp3)}]"
            report["sentenceAudio"] = "voicevox"
            if voice.speaker_name() not in credits:
                credits.append(voice.speaker_name())
        else:
            report["sentenceAudio"] = "none: " + why
            # VOICEVOX and MeCab read it differently: one of them is wrong
            # (MeCab read 日曜日 にちようひ), so its furigana and romaji
            # may be too.
            if why.startswith("VOICEVOX says"):
                tags.append(CHECK_TAG)
                report["check"] = "the sentence's reading: " + why[len("VOICEVOX says "):]
    elif kaishi and kaishi.get("Sentence"):
        for k in ("Sentence", "Sentence Furigana", "Sentence Meaning", "Sentence Audio"):
            f[k] = kaishi.get(k, "")
        plain = re.sub(r"<[^>]+>", "", kaishi.get("Sentence", ""))
        f["Sentence Romaji"] = esc(sentence_parts(plain)["romaji"])
        report["sentenceAudio"] = "kaishi"

    # The picture.
    if kaishi and "<img" in (kaishi.get("Picture") or ""):
        f["Picture"] = kaishi["Picture"]
        report["picture"] = "kaishi"
    else:
        png = emoji_png(str(entry.get("emoji") or "").strip())
        if png:
            f["Picture"] = f'<img src="{store(media_name("picture", entry["emoji"], "png"), png)}">'
            report["picture"] = "emoji"
        else:
            report["picture"] = "none"
    if credits:
        notes.insert(0, "Voice: " + ", ".join(f"VOICEVOX:{c}" for c in credits))
    f["Credit"] = esc(" · ".join(notes))
    return f, tags, report


def existing_note(deck, word, reading):
    for value in [v for v in (word, reading) if v]:
        ids = anki("findNotes", query=f'"deck:{deck}" "note:{MODEL}" Word:{search_value(value)}')
        if ids:
            return ids[0]
    return None


def cmd_add():
    req = json.load(sys.stdin)
    deck = str(req.get("deck") or "Japanese::DAI practice")
    # 50 a run at most: services/Anki.qml sends its queue in batches of
    # that size (wordsBatch) and keeps the rest for the next run.
    words = [w for w in req.get("words") or [] if isinstance(w, dict) and str(w.get("word") or "").strip()][:50]
    tags = list(req.get("tags") or ["nixbook", "dai-practice"])
    try:
        ensure_model()
        anki("createDeck", deck=deck)
    except AnkiError as e:
        print(json.dumps({"error": str(e)}))
        return 2
    voice = Voice()
    out = {"added": 0, "updated": 0, "failed": 0, "words": []}
    try:
        for entry in words:
            try:
                fields, extra, report = make_fields(entry, voice)
                # The same word, or an older card of it written in kana.
                nid = existing_note(deck, fields["Word"], fields["Reading"])
                if nid:
                    anki("updateNoteFields", note={"id": nid, "fields": fields})
                    if extra:
                        anki("addTags", notes=[nid], tags=" ".join(extra))
                    out["updated"] += 1
                    report["note"] = "updated"
                else:
                    anki("addNote", note={"deckName": deck, "modelName": MODEL, "fields": fields,
                                          "options": {"allowDuplicate": False, "duplicateScope": "deck"},
                                          "tags": tags + extra})
                    out["added"] += 1
                    report["note"] = "added"
            except AnkiError as e:
                if "unreachable" in str(e):
                    print(json.dumps({"error": str(e)}))
                    return 2
                out["failed"] += 1
                report = {"word": entry.get("word"), "error": str(e)}
            except Exception as e:  # noqa: BLE001 - one word, never the batch
                # Anything else (a reading MeCab chokes on, a picture) fails
                # that word alone: a run ending in an error left the whole
                # batch waiting, tried again every 30 s, VOICEVOX started each
                # time.
                out["failed"] += 1
                report = {"word": entry.get("word"), "error": f"{type(e).__name__}: {e}"}
            out["words"].append(report)
    finally:
        voice.stop()
    print(json.dumps(out, ensure_ascii=False))
    return 0


# ---------------------------------------------------------------- grammar

GAP = "＿＿"


def grammar_key(kind, sentence):
    return kind + ":" + re.sub(r"\s+", "", sentence)


def grammar_fields(item, voice):
    """→ (fields, tags, report) for one grammar card, or raises ValueError
    for an item that can't make one."""
    kind = str(item.get("kind") or "").strip().lower()
    sentence = str(item.get("sentence") or "").strip()
    point = str(item.get("point") or "").strip()
    if kind not in ("fix", "fill") or not sentence:
        raise ValueError("needs kind fix|fill and the right sentence")
    tags, report = [], {"kind": kind, "sentence": sentence}
    if kind == "fix":
        prompt = str(item.get("wrong") or "").strip()
        if not prompt or prompt == sentence:
            raise ValueError("a fix card needs the sentence as written, with its mistake")
        answer = str(item.get("answer") or "").strip()
        hint = str(item.get("hint") or "").strip() or "Fix the mistake"
        shown_kind = "Fix it"
    else:
        answer = str(item.get("blank") or item.get("answer") or "").strip()
        if not answer or answer not in sentence:
            raise ValueError("a fill card needs `blank`, the part of the sentence to take out")
        prompt = sentence.replace(answer, GAP, 1)
        hint = str(item.get("hint") or "").strip() or str(item.get("meaning") or "").strip()
        shown_kind = "Fill the gap"
    f = {k: "" for k in GRAMMAR_FIELDS}
    f["Kind"] = shown_kind
    f["Point"] = esc(point)
    f["Prompt"] = esc(prompt)
    f["Hint"] = esc(hint)
    f["Meaning"] = esc(item.get("meaning"))
    f["Rule"] = esc(item.get("rule"))
    f["Answer"] = esc(answer)
    f["Key"] = esc(grammar_key(kind, sentence))
    parts = sentence_parts(sentence)
    furigana = esc(parts["furigana"])
    if answer and kind == "fill":
        # The form the card is about in bold on the back: the furigana of
        # what comes before it, of it and after it, each on its own.
        i = sentence.index(answer)
        pieces = [sentence[:i], answer, sentence[i + len(answer):]]
        furi = [esc(sentence_parts(x)["furigana"]) if x else "" for x in pieces]
        furigana = furi[0] + " <b>" + furi[1] + "</b>" + furi[2]
    f["Sentence"] = esc(sentence)
    f["Sentence Furigana"] = furigana
    f["Sentence Romaji"] = esc(parts["romaji"])
    f["Prompt Furigana"] = esc(sentence_parts(prompt)["furigana"]) if kind == "fix" else esc(
        sentence_parts(prompt.replace(GAP, "、"))["furigana"].replace("、", GAP, 1))
    mp3, why, _ = voice.say([sentence], parts["sound"])
    if mp3:
        f["Audio"] = f"[sound:{store(media_name('grammar', sentence, 'mp3'), mp3)}]"
        f["Credit"] = esc(f"Voice: VOICEVOX:{voice.speaker_name()}")
        report["audio"] = "voicevox"
    else:
        report["audio"] = "none: " + why
        if why.startswith("VOICEVOX says"):
            tags.append(CHECK_TAG)
            report["check"] = "the sentence's reading: " + why[len("VOICEVOX says "):]
    return f, tags, report


def cmd_grammar():
    """stdin {deck, items: [{kind fix|fill, point, sentence, wrong | blank,
    answer, hint, meaning, rule}], tags} → one JSON report line; the same
    card (kind + sentence) is updated, not doubled."""
    req = json.load(sys.stdin)
    deck = str(req.get("deck") or "Japanese::Grammar")
    # 20 a run at most, as Anki.qml's grammarBatch.
    items = [i for i in req.get("items") or [] if isinstance(i, dict)][:20]
    tags = list(req.get("tags") or ["nixbook", "dai-grammar"])
    try:
        ensure_grammar_model()
        anki("createDeck", deck=deck)
    except AnkiError as e:
        print(json.dumps({"error": str(e)}))
        return 2
    voice = Voice()
    out = {"added": 0, "updated": 0, "failed": 0, "items": []}
    try:
        for item in items:
            try:
                fields, extra, report = grammar_fields(item, voice)
                point_tag = re.sub(r"[^\w〜ー]+", "-", str(item.get("point") or "")).strip("-")[:40]
                ids = anki("findNotes", query=f'"deck:{deck}" "note:{GRAMMAR_MODEL}" Key:{search_value(fields["Key"])}')
                if ids:
                    anki("updateNoteFields", note={"id": ids[0], "fields": fields})
                    out["updated"] += 1
                    report["note"] = "updated"
                else:
                    anki("addNote", note={"deckName": deck, "modelName": GRAMMAR_MODEL, "fields": fields,
                                          "options": {"allowDuplicate": False, "duplicateScope": "deck"},
                                          "tags": tags + extra + ([f"grammar::{point_tag}"] if point_tag else [])})
                    out["added"] += 1
                    report["note"] = "added"
            except ValueError as e:
                out["failed"] += 1
                report = {"sentence": item.get("sentence"), "error": str(e)}
            except AnkiError as e:
                if "unreachable" in str(e):
                    print(json.dumps({"error": str(e)}))
                    return 2
                out["failed"] += 1
                report = {"sentence": item.get("sentence"), "error": str(e)}
            except Exception as e:  # noqa: BLE001 - one card, never the batch (as cmd_add)
                out["failed"] += 1
                report = {"sentence": item.get("sentence"), "error": f"{type(e).__name__}: {e}"}
            out["items"].append(report)
    finally:
        voice.stop()
    print(json.dumps(out, ensure_ascii=False))
    return 0


def cmd_say(text, kana, path):
    voice = Voice()
    try:
        mp3, why, accent = voice.say([text, kana], kana, word=text)
        name = voice.speaker_name() if mp3 else ""
    finally:
        voice.stop()
    if not mp3:
        print(why)
        return 1
    with open(path, "wb") as f:
        f.write(mp3)
    print(json.dumps({"from": why, "voice": name, "accent": accent}, ensure_ascii=False))
    return 0


def main():
    a = sys.argv[1:]
    if a[:1] == ["add"]:
        return cmd_add()
    if a[:1] == ["grammar"]:
        return cmd_grammar()
    if a[:1] == ["model"]:
        print(json.dumps(grammar_model_json() if a[1:2] == ["grammar"] else model_json(), ensure_ascii=False))
        return 0
    if a[:1] == ["say"] and len(a) == 4:
        return cmd_say(a[1], a[2], a[3])
    print(__doc__)
    return 64


if __name__ == "__main__":
    sys.exit(main())
