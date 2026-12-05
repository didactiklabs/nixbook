"""Reading Japanese before you can: help on the cards that fades as you
learn, and two decks made from your own cards (docs/nixbook-shell/anki.md,
"Learning to read").

What you know comes from your own reviews, nothing else:
  - a kana is known once its card in a kana deck (the shell's own, the
    Tofugu one offered in Settings, any note with hiragana/katakana or Kana
    fields) has an interval of KNOWN_KANA_DAYS or more;
  - a kanji once its card in the Kanji deck below has KNOWN_KANJI_DAYS.

Reading help (language.japanese.readingHelp, on): on word cards (Kaishi
1.5k, DAI's practice words) a kana you don't know yet gets its romaji over
it, a kanji you don't know yet its reading over it (in kana when you know
those kana, else in romaji); on the question side only the word and its
sentence, whose readings come from the note's furigana. Without a kana
deck at all nothing changes (someone who reads Japanese already).

Decks made from your cards (language.japanese.practiceDecks, on), under
the Japanese deck (language.japanese.ankiDeck):
  - Kana words: words of your word cards written only with kana you know
    (their reading, so 大丈夫 is だいじょうぶ), with their audio: reading
    whole words, not isolated kana; lookalikes (シ/ツ, ソ/ン, ぬ/め,
    わ/れ/ね, る/ろ) get a line on the back;
  - Kanji: one card per kanji of the words you have started, after the word
    (vocabulary first): its keyword, its parts with what they picture, a
    story (DAI's, or yours: edit it), and its readings as your own words say
    them, the first of them with a sound carrying it. Data: KANJIDIC2 and
    KRADFILE (EDRDG, CC BY-SA 4.0), kanji.json.
Made at the profile's opening, after each review session and on
AnkiConnect's nixbookJapaneseSync; a few new cards a day (the decks' own
limits).

This module needs only Anki's collection (tests/anki.sh drives it without
Anki's window); __init__.py wires it to Anki's hooks.
"""

import html
import json
import os
import re
import time
import unicodedata

KNOWN_KANA_DAYS = 3
KNOWN_KANJI_DAYS = 7
KANA_WORDS_NEW_PER_DAY = 10
KANJI_NEW_PER_DAY = 5
# New cards kept waiting in a made deck; more are made as they are studied.
PENDING = 30

WORD_MODELS = {
    "nixbook Japanese word": {"word": "Word", "furigana": "Furigana", "sentence": "Sentence",
                              "sentenceFurigana": "Sentence Furigana", "meaning": "Meaning", "audio": "Word Audio"},
    "Kaishi 1.5k": {"word": "Word", "furigana": "Word Furigana", "sentence": "Sentence",
                    "sentenceFurigana": "Sentence Furigana", "meaning": "Word Meaning", "audio": "Word Audio"},
}
# Cards the reading help is on, beyond the word cards: DAI's grammar cards
# (their sentence to fix, or with a gap, is the question).
HELP_MODELS = {**WORD_MODELS, "nixbook Japanese grammar": {"word": "Prompt", "furigana": "Prompt Furigana", "sentence": "",
                                                            "sentenceFurigana": "", "meaning": "Meaning", "audio": "Audio"}}
KANA_WORD_MODEL = "nixbook Kana word"
KANJI_MODEL = "nixbook Kanji"
KANA_WORD_FIELDS = ["Kana", "Romaji", "Meaning", "Word", "Audio", "Lookalikes", "Source"]
KANJI_FIELDS = ["Kanji", "Keyword", "Meanings", "Parts", "Story", "Words", "Readings", "Han Viet", "Strokes"]

DATA = os.path.join(os.path.dirname(os.path.abspath(__file__)), "kanji.json")

# ---------------------------------------------------------------- settings


# The last answer, read again only when config.json changed (its mtime and
# size): asked for each card shown, and the file is the shell's whole
# configuration (~35 KB of JSON).
_settings = {"stamp": None, "value": None}


def settings():
    """language.japanese.{ankiDeck, readingHelp, practiceDecks} and
    language.ui from the shell's config.json."""
    base = os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config")
    path = os.path.join(base, "nixbook-shell", "config.json")
    try:
        st = os.stat(path)
        stamp = (path, st.st_mtime_ns, st.st_size)
    except OSError:
        stamp = (path, None, None)
    if _settings["stamp"] == stamp and _settings["value"] is not None:
        return _settings["value"]
    try:
        with open(path) as f:
            lang = (json.load(f) or {}).get("language") or {}
    except (OSError, ValueError):
        lang = {}
    ja = lang.get("japanese") or {}
    value = {
        "deck": (ja.get("ankiDeck") or "").strip() or "Japanese",
        "readingHelp": ja.get("readingHelp") is not False,
        "practiceDecks": ja.get("practiceDecks") is not False,
        "ui": lang.get("ui") or "",
    }
    _settings["stamp"], _settings["value"] = stamp, value
    return value


# ---------------------------------------------------------------- kana

SMALL = "ゃゅょぁぃぅぇぉゎャュョァィゥェォヮ"
LARGE = "やゆよあいうえおわヤユヨアイウエオワ"
ROMAJI = {
    "あ": "a", "い": "i", "う": "u", "え": "e", "お": "o",
    "か": "ka", "き": "ki", "く": "ku", "け": "ke", "こ": "ko",
    "さ": "sa", "し": "shi", "す": "su", "せ": "se", "そ": "so",
    "た": "ta", "ち": "chi", "つ": "tsu", "て": "te", "と": "to",
    "な": "na", "に": "ni", "ぬ": "nu", "ね": "ne", "の": "no",
    "は": "ha", "ひ": "hi", "ふ": "fu", "へ": "he", "ほ": "ho",
    "ま": "ma", "み": "mi", "む": "mu", "め": "me", "も": "mo",
    "や": "ya", "ゆ": "yu", "よ": "yo",
    "ら": "ra", "り": "ri", "る": "ru", "れ": "re", "ろ": "ro",
    "わ": "wa", "ゐ": "wi", "ゑ": "we", "を": "o", "ん": "n",
    "が": "ga", "ぎ": "gi", "ぐ": "gu", "げ": "ge", "ご": "go",
    "ざ": "za", "じ": "ji", "ず": "zu", "ぜ": "ze", "ぞ": "zo",
    "だ": "da", "ぢ": "ji", "づ": "zu", "で": "de", "ど": "do",
    "ば": "ba", "び": "bi", "ぶ": "bu", "べ": "be", "ぼ": "bo",
    "ぱ": "pa", "ぴ": "pi", "ぷ": "pu", "ぺ": "pe", "ぽ": "po",
    "ゔ": "vu", "ぁ": "a", "ぃ": "i", "ぅ": "u", "ぇ": "e", "ぉ": "o",
    "ゃ": "ya", "ゅ": "yu", "ょ": "yo", "ゎ": "wa",
}
# Two kana as one sound.
PAIRS = {"しゃ": "sha", "しゅ": "shu", "しょ": "sho", "しぇ": "she", "ちゃ": "cha", "ちゅ": "chu", "ちょ": "cho",
         "ちぇ": "che", "じゃ": "ja", "じゅ": "ju", "じょ": "jo", "じぇ": "je", "ぢゃ": "ja", "ぢゅ": "ju",
         "ぢょ": "jo", "ふぁ": "fa", "ふぃ": "fi", "ふぇ": "fe", "ふぉ": "fo", "てぃ": "ti", "でぃ": "di",
         "とぅ": "tu", "どぅ": "du", "うぃ": "wi", "うぇ": "we", "うぉ": "wo", "ゔぁ": "va", "ゔぃ": "vi",
         "ゔぇ": "ve", "ゔぉ": "vo", "いぇ": "ye"}


def is_kana(ch):
    return "ぁ" <= ch <= "ゖ" or "ァ" <= ch <= "ヺ" or ch == "ー" or ch == "ゝ" or ch == "ヽ"


def is_kanji(ch):
    return "㐀" <= ch <= "鿿" or "豈" <= ch <= "﫿" or ch == "々"


def hiragana(text):
    return "".join(chr(ord(c) - 0x60) if "ァ" <= c <= "ヶ" else c for c in text)


def romaji(text):
    """Kana as typed with Mozc's romaji (the shell's): きょう kyou, こうえん
    kouen, ほんや hon'ya, がっこう gakkou, コーヒー koohii."""
    h = hiragana(text)
    out, i = [], 0
    while i < len(h):
        two = h[i:i + 2]
        c = h[i]
        if len(two) == 2 and two in PAIRS:
            syl, i = PAIRS[two], i + 2
        elif len(two) == 2 and two[1] in "ゃゅょ" and c in ROMAJI and c not in "ゃゅょ":
            syl, i = ROMAJI[c][:-1] + ROMAJI[two[1]], i + 2
        elif c == "っ":
            # The next sound's consonant doubled: がっこう gakkou, まっちゃ
            # matcha; alone (あっ) it reads as a stop: "tsu".
            rest = romaji(h[i + 1:i + 3])
            if rest.startswith("ch"):
                syl = "t"
            elif rest and rest[0] not in "aiueon'":
                syl = rest[0]
            else:
                syl = "tsu"
            i += 1
        elif c == "ー":
            prev = "".join(out)
            syl, i = (prev[-1] if prev and prev[-1] in "aiueo" else "-"), i + 1
        elif c == "ん":
            nxt = h[i + 1:i + 2]
            syl, i = ("n'" if nxt and (nxt in "あいうえおやゆよ" or nxt in "ぁぃぅぇぉゃゅょ") else "n"), i + 1
        else:
            syl, i = ROMAJI.get(c, c), i + 1
        out.append(syl)
    return "".join(out)


def kana_units(text):
    """Text cut into readable kana units: っ joined to the sound after it,
    a small ゃ to the kana before, ー to it too. → [(unit, is_kana)]"""
    units, i = [], 0
    while i < len(text):
        c = text[i]
        if not is_kana(c):
            units.append((c, False))
            i += 1
            continue
        j = i
        if text[j] in "っッ" and j + 1 < len(text) and is_kana(text[j + 1]):
            j += 1
        j += 1
        while j < len(text) and (text[j] in SMALL or text[j] == "ー"):
            j += 1
        units.append((text[i:j], True))
        i = j
    return units


def base_kana(ch):
    """The kana a learner learns first: が → か, ぱ → は, ゃ → や."""
    if ch in SMALL:
        return LARGE[SMALL.index(ch)]
    d = unicodedata.normalize("NFD", ch)
    return d[0] if len(d) > 1 else ch


class Knowledge:
    """What the learner knows, from their reviews. kana/kanji: {text:
    interval in days} for cards studied; `cards` the kana with a card at
    all (known or not)."""

    def __init__(self, kana=None, kanji=None, kana_cards=None, kanji_cards=None, mids=None):
        self.kana = kana or {}
        self.kanji = kanji or {}
        self.kana_cards = kana_cards if kana_cards is not None else set(self.kana)
        self.kanji_cards = kanji_cards if kanji_cards is not None else set(self.kanji)
        # The note types it was read from (kana decks, Kanji): only an answer
        # on one of their cards changes it.
        self.mids = set(mids or ())

    @property
    def learning_kana(self):
        return bool(self.kana_cards)

    def kana_known(self, text):
        if self.kana.get(text, 0) >= KNOWN_KANA_DAYS:
            return True
        if text in self.kana_cards:
            return False
        if len(text) == 1:
            if text in "ーヽゝ":
                return any(self.kana_known(k) for k in self.kana if k and "ァ" <= k[0] <= "ヺ")
            if text in "っッ":
                return self.kana_known("つ" if text == "っ" else "ツ")
            b = base_kana(text)
            return b != text and self.kana_known(b)
        return False

    def unit_known(self, unit):
        if self.kana_known(unit):
            return True
        if unit in self.kana_cards:
            return False
        return all(self.kana_known(c) for c in unit)

    def kanji_known(self, ch):
        return self.kanji.get(ch, 0) >= KNOWN_KANJI_DAYS

    def text_kana_known(self, text):
        return all(self.unit_known(u) for u, k in kana_units(text) if k)


# ---------------------------------------------------------------- reading help

TAG = re.compile(r"(<[^>]*>)")
VOID = {"br", "img", "hr", "input", "meta", "link", "source", "wbr", "area", "col", "embed", "param", "track"}
# Anki's own furigana syntax: 漢字[かんじ], a space before when needed.
FURIGANA = re.compile(r" ?([^ >\[\]]+?)\[([^\]]+)\]")


def _ruby(base, reading):
    return f'<ruby class="nbk">{base}<rt>{html.escape(reading)}</rt></ruby>'


# The particles は and へ, said wa and e: marked by furigana_html where they
# follow a word and end a phrase (私[わたし]は …), read back by help_text.
PARTICLE = {"\ue000": ("は", "wa"), "\ue001": ("へ", "e")}
PARTICLE_AFTER = re.compile(r"(\](?:</[a-zA-Z]+>)*)(は|へ)(?=[\s、。！？!?,.]|<|$)")


def help_text(text, know):
    """Plain text (no tags) with romaji over each kana unit not known."""
    out = []
    for unit, kana in kana_units(text):
        if unit in PARTICLE:
            said, sound = PARTICLE[unit]
            out.append(said if know.unit_known(said) else _ruby(said, sound))
        elif kana and not know.unit_known(unit):
            out.append(_ruby(unit, romaji(unit)))
        else:
            out.append(unit)
    return "".join(out)


def help_html(fragment, know):
    """FRAGMENT (HTML) with the help: kana not known get their romaji; an
    <rt> reading with kana not known becomes romaji; inside <script>,
    <style>, an existing <ruby>'s base and elements of class pitch or romaji
    nothing changes."""
    parts = TAG.split(fragment)
    stack = []  # (tag, skip)
    out = []
    for part in parts:
        if not part:
            continue
        if part.startswith("<"):
            m = re.match(r"</?\s*([a-zA-Z0-9]+)", part)
            name = (m.group(1).lower() if m else "")
            if part.startswith("</"):
                for i in range(len(stack) - 1, -1, -1):
                    if stack[i][0] == name:
                        del stack[i:]
                        break
            elif name and name not in VOID and not part.endswith("/>"):
                cls = re.search(r'class\s*=\s*["\']?([^"\'>]*)', part)
                classes = (cls.group(1) if cls else "").split()
                skip = name in ("script", "style", "rt", "rb", "ruby") or "pitch" in classes or "romaji" in classes \
                    or "nbk" in classes
                stack.append((name, skip, name))
            out.append(part)
            continue
        inside = [t for t, _, _ in stack]
        if "rt" in inside and not any(s for t, s, _ in stack if t not in ("rt", "ruby")):
            # A reading: in romaji while some of its kana aren't known.
            raw = html.unescape(part)
            if any(is_kana(c) for c in raw) and not know.text_kana_known(raw.strip()):
                out.append(html.escape(romaji(raw.strip())))
            else:
                out.append(part)
        elif any(s for _, s, _ in stack):
            out.append(part)
        else:
            out.append(help_text(html.unescape(part), know) if any(is_kana(c) or c in PARTICLE for c in part) else part)
    return "".join(out)


def furigana_html(field, know):
    """A furigana field (漢字[かんじ]) as shown on a question: a kanji word you
    know plain, else with its reading over it; then help_html."""

    def word(m):
        base, reading = m.group(1), m.group(2)
        kanji = [c for c in base if is_kanji(c)]
        if kanji and all(know.kanji_known(c) for c in kanji):
            return base
        return f"<ruby>{base}<rt>{reading}</rt></ruby>"

    marked = PARTICLE_AFTER.sub(lambda m: m.group(1) + ("\ue000" if m.group(2) == "は" else "\ue001"), field)
    return help_html(FURIGANA.sub(word, marked), know)


def question_help(text, note_fields, model_name, know):
    """A word card's question with the help, or TEXT as it is."""
    spec = HELP_MODELS.get(model_name)
    if not spec or not know.learning_kana:
        return text
    pos = 0
    for plain, furi in (("word", "furigana"), ("sentence", "sentenceFurigana")):
        value = (note_fields.get(spec[plain]) or "").strip() if spec[plain] else ""
        if not value:
            continue
        at = text.find(value, pos)
        if at < 0:
            continue
        reading = (note_fields.get(spec[furi]) or "").strip()
        shown = furigana_html(reading, know) if reading else help_html(value, know)
        text = text[:at] + shown + text[at + len(value):]
        pos = at + len(shown)
    return text


def answer_help(text, model_name, know):
    if model_name not in HELP_MODELS or not know.learning_kana:
        return text
    return help_html(text, know)


HELP_CSS = ("<style>ruby.nbk rt, ruby rt { font-size: 0.5em; }"
            " ruby.nbk rt { font-style: italic; opacity: 0.8; }</style>")

# ---------------------------------------------------------------- what you know


def _field_names(model):
    return [f["name"] for f in model["flds"]]


def _template_names(model):
    return [t["name"] for t in model["tmpls"]]


def knowledge(col):
    kana, kanji, kana_cards, kanji_cards = {}, {}, set(), set()
    kana_models, kanji_mid = {}, None
    for m in col.models.all():
        names = [n.lower() for n in _field_names(m)]
        if m["name"] == KANJI_MODEL:
            kanji_mid = m["id"]
        elif "hiragana" in names and "katakana" in names:
            tm = [t.lower() for t in _template_names(m)]
            kana_models[m["id"]] = ("pair", names.index("hiragana"), names.index("katakana"), tm)
        elif m["name"] == "nixbook Kana" and "kana" in names:
            kana_models[m["id"]] = ("one", names.index("kana"))
    mids = list(kana_models) + ([kanji_mid] if kanji_mid else [])
    if not mids:
        return Knowledge(mids=())
    rows = col.db.all(
        "select c.ord, c.ivl, c.type, n.mid, n.flds from cards c join notes n on c.nid = n.id where n.mid in ("
        + ",".join(str(int(i)) for i in mids) + ")")
    for ord_, ivl, ctype, mid, flds in rows:
        fields = flds.split("\x1f")
        if mid == kanji_mid:
            ch = _strip(fields[0]) if fields else ""
            if ch:
                kanji_cards.add(ch)
                if ctype == 2:
                    kanji[ch] = max(kanji.get(ch, 0), ivl)
            continue
        spec = kana_models[mid]
        if spec[0] == "pair":
            tm = spec[3]
            name = tm[ord_] if ord_ < len(tm) else ""
            idx = spec[2] if "kata" in name else spec[1]
        else:
            idx = spec[1]
        text = _strip(fields[idx]) if idx < len(fields) else ""
        if not text or not all(is_kana(c) for c in text):
            continue
        kana_cards.add(text)
        if ctype == 2:
            kana[text] = max(kana.get(text, 0), ivl)
    return Knowledge(kana, kanji, kana_cards, kanji_cards, mids)


def _strip(value):
    return html.unescape(re.sub(r"<[^>]*>|\[sound:[^\]]*\]", "", value or "")).replace("\xa0", " ").strip()


def reading_of(furigana):
    """A furigana field's reading: 大丈夫[だいじょうぶ]ですか → だいじょうぶですか."""
    text = re.sub(r"<[^>]*>", "", furigana or "")
    text = FURIGANA.sub(lambda m: m.group(2), text)
    return html.unescape(text).replace(" ", "").replace("\xa0", "").strip()


def status(col):
    know = knowledge(col)
    kana_known = sorted(k for k in know.kana if know.kana_known(k))
    kana_learning = sorted(k for k in know.kana_cards if k in know.kana and k not in kana_known)
    kanji_known = sorted(k for k in know.kanji if know.kanji_known(k))
    kanji_learning = sorted(k for k in know.kanji_cards if k not in kanji_known)
    s = settings()
    return {
        "kana": {"known": kana_known, "learning": kana_learning, "cards": len(know.kana_cards)},
        "kanji": {"known": kanji_known, "learning": kanji_learning, "cards": len(know.kanji_cards)},
        "readingHelp": s["readingHelp"] and know.learning_kana,
        "decks": {"kanaWords": kana_words_deck(s["deck"]), "kanji": kanji_deck(s["deck"])},
    }


# ---------------------------------------------------------------- made decks

LOOKALIKES = [
    ("シ", "ツ", "シ shi: its strokes rise from the lower left. ツ tsu: they fall from the top."),
    ("ソ", "ン", "ソ so: the long stroke falls from the top. ン n: it rises from the lower left."),
    ("ぬ", "め", "ぬ nu ends in a loop; め me doesn't."),
    ("わ", "れ", "ね", "わ wa ends round, れ re kicks out, ね ne ends in a loop."),
    ("る", "ろ", "る ru ends in a loop; ろ ro doesn't."),
]


def lookalikes(text):
    lines = []
    for group in LOOKALIKES:
        chars, line = group[:-1], group[-1]
        if any(c in text for c in chars) and line not in lines:
            lines.append(line)
    return "<br>".join(lines)


def kana_words_deck(base):
    return (base or "Japanese") + "::Kana words"


def kanji_deck(base):
    return (base or "Japanese") + "::Kanji"


CARD_CSS = """.card { font-family: 'Noto Sans CJK JP', 'Noto Sans JP', sans-serif; font-size: 22px; text-align: center; line-height: 1.5; }
.big { font-size: 64px; }
.romaji { font-size: 22px; opacity: 0.75; font-style: italic; }
.meaning { font-size: 22px; margin: 6px 0; }
.small { font-size: 17px; opacity: 0.8; }
.box { font-size: 17px; text-align: left; max-width: 34em; margin: 14px auto 0; padding: 8px 12px; border-radius: 10px; background: rgba(127, 127, 127, 0.12); }
.parts { font-size: 22px; }
.word { margin: 2px 0; }
.how { font-size: 15px; opacity: 0.75; margin: 0 0 6px 0; }
ruby rt { font-size: 0.5em; }"""

KANA_WORD_FRONT = '<div lang="ja" class=big>{{Kana}}</div>'
KANA_WORD_BACK = """{{FrontSide}}<hr id=answer>
<div class=romaji>{{Romaji}}</div>
<div class=meaning>{{Meaning}}</div>
<div lang="ja" class=small>{{Word}}</div>
{{Audio}}
{{#Lookalikes}}<div class=box>👀 {{Lookalikes}}</div>{{/Lookalikes}}"""

KANJI_FRONT = '<div lang="ja" class=big>{{Kanji}}</div>'
KANJI_BACK = """{{FrontSide}}<hr id=answer>
<div class=meaning><b>{{Keyword}}</b></div>
{{#Meanings}}<div class=small>{{Meanings}}</div>{{/Meanings}}
{{#Parts}}<div lang="ja" class=parts>{{Parts}}</div>{{/Parts}}
{{#Story}}<div class=box>💡 {{Story}}</div>{{/Story}}
{{#Words}}<div lang="ja" class=box>{{Words}}</div>{{/Words}}
{{#Readings}}<div lang="ja" class=small>{{Readings}}</div>{{/Readings}}
{{#Han Viet}}<div class=small>Hán Việt: {{Han Viet}}</div>{{/Han Viet}}
{{#Strokes}}<div class=small>{{Strokes}} strokes</div>{{/Strokes}}"""


def ensure_model(col, name, fields, front, back, template):
    m = col.models.by_name(name)
    if m is None:
        m = col.models.new(name)
        for f in fields:
            col.models.add_field(m, col.models.new_field(f))
        t = col.models.new_template(template)
        t["qfmt"], t["afmt"] = front, back
        col.models.add_template(m, t)
        m["css"] = CARD_CSS
        col.models.add(m)
        return col.models.by_name(name)
    changed = False
    have = _field_names(m)
    for f in fields:
        if f not in have:
            col.models.add_field(m, col.models.new_field(f))
            changed = True
    t = m["tmpls"][0]
    if t["qfmt"] != front or t["afmt"] != back or m["css"] != CARD_CSS:
        t["qfmt"], t["afmt"], m["css"] = front, back, CARD_CSS
        changed = True
    if changed:
        col.models.update_dict(m)
    return col.models.by_name(name)


def ensure_deck(col, name, new_per_day):
    did = col.decks.id_for_name(name)
    if did:
        return did
    did = col.decks.id(name, create=True)
    d = col.decks.get(did)
    # Its own "This deck" limit: Anki's Default preset may allow 0 or 3.
    d["newLimit"] = new_per_day
    col.decks.save(d)
    return did


def _load_data():
    try:
        with open(DATA) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {"kanji": {}, "parts": {}}


_data = None


def data():
    global _data
    if _data is None:
        _data = _load_data()
    return _data


def word_notes(col):
    """Your word notes, the started ones first (in the order you first
    studied them), then the new ones in the order they come:
    [{note id, model, fields: {name: value}, started}]. Read once per sync
    (a revlog lookup per note), shared by both decks."""
    out = []
    for name, spec in WORD_MODELS.items():
        m = col.models.by_name(name)
        if m is None:
            continue
        names = _field_names(m)
        rows = col.db.all(
            "select n.id, n.flds, min(c.type), min(c.due), "
            "(select min(r.id) from revlog r join cards c2 on r.cid = c2.id where c2.nid = n.id) "
            "from notes n join cards c on c.nid = n.id where n.mid = ? group by n.id", m["id"])
        for nid, flds, ctype, due, first in rows:
            values = dict(zip(names, flds.split("\x1f")))
            out.append({"id": nid, "model": name, "spec": spec, "fields": values,
                        "started": ctype != 0, "order": (0, first or 0) if ctype != 0 else (1, due or 0)})
    out.sort(key=lambda w: w["order"])
    return out


def _pending(col, did):
    return len(col.find_cards(f"did:{did} is:new"))


def _existing(col, model, field):
    m = col.models.by_name(model)
    if m is None:
        return {}
    idx = _field_names(m).index(field)
    return {_strip(flds.split("\x1f")[idx]): nid for nid, flds in col.db.all("select id, flds from notes where mid = ?", m["id"])}


def _audio(value):
    return " ".join(re.findall(r"\[sound:[^\]]+\]", value or ""))


def sync_kana_words(col, base, know, words=None):
    """New Kana words cards (→ how many). WORDS: word_notes(col), when
    already read."""
    if not know.learning_kana:
        return 0
    m = ensure_model(col, KANA_WORD_MODEL, KANA_WORD_FIELDS, KANA_WORD_FRONT, KANA_WORD_BACK, "Read")
    did = ensure_deck(col, kana_words_deck(base), KANA_WORDS_NEW_PER_DAY)
    have = _existing(col, KANA_WORD_MODEL, "Kana")
    room = PENDING - _pending(col, did)
    added = 0
    for w in (word_notes(col) if words is None else words):
        if room <= 0:
            break
        f, spec = w["fields"], w["spec"]
        kana = reading_of(f.get(spec["furigana"]) or "") or _strip(f.get(spec["word"]) or "")
        if not kana or kana in have or not all(is_kana(c) for c in kana):
            continue
        units = [u for u, k in kana_units(kana) if k]
        if not 2 <= len(units) <= 8 or not all(know.unit_known(u) for u in units):
            continue
        n = col.new_note(m)
        n["Kana"] = kana
        n["Romaji"] = romaji(kana)
        n["Meaning"] = _strip(f.get(spec["meaning"]) or "")
        word = _strip(f.get(spec["word"]) or "")
        n["Word"] = word if word != kana else ""
        n["Audio"] = _audio(f.get(spec["audio"]))
        n["Lookalikes"] = lookalikes(kana)
        n["Source"] = str(w["id"])
        n.tags = ["nixbook", "kana-words"]
        col.add_note(n, did)
        have[kana] = n.id
        room -= 1
        added += 1
    return added


# How a kanji sounds inside a word: the word's reading cut per character,
# each kanji matched to one of its dictionary readings or their usual sound
# changes in compounds (voiced: ほん → ぼん; shortened: ニチ → に in 日本;
# doubled: がく → がっ in 学校). A word none of them fits (今日 きょう, 大人
# おとな) has a special reading of the whole word.
VOICED = {"か": "が", "き": "ぎ", "く": "ぐ", "け": "げ", "こ": "ご", "さ": "ざ", "し": "じ", "す": "ず", "せ": "ぜ",
          "そ": "ぞ", "た": "だ", "ち": "ぢじ", "つ": "づず", "て": "で", "と": "ど", "は": "ばぱ", "ひ": "びぴ",
          "ふ": "ぶぷ", "へ": "べぺ", "ほ": "ぼぽ"}
CHANGE_WORDS = {"": "", "voiced": "voiced", "shortened": "shortened", "doubled": "with a doubled consonant (っ)"}


def kun_shown(r):
    """A dictionary kun reading for a learner: やす.む → やす(む), -び →
    び (as a suffix), はや- → はや (as a prefix)."""
    note = " (as a suffix)" if r.startswith("-") else " (as a prefix)" if r.endswith("-") else ""
    r = r.strip("-")
    if "." in r:
        stem, oku = r.split(".", 1)
        r = f"{stem}({oku})"
    return r + note


def reading_choices(ch):
    """[(kana, kind on|kun, shown, change)], the plain readings first."""
    d = data()["kanji"].get(ch) or {}
    plain = [(hiragana(r), "on", r, "") for r in d.get("on", [])]
    plain += [(r.strip("-").split(".")[0], "kun", kun_shown(r), "") for r in d.get("kun", []) if r.strip("-").split(".")[0]]
    changed = []
    for kana, kind, shown, _ in plain:
        for v in VOICED.get(kana[0], ""):
            changed.append((v + kana[1:], kind, shown, "voiced"))
        if len(kana) >= 2 and kana[-1] in "つちくき":
            changed.append((kana[:-1] + "っ", kind, shown, "doubled"))
            changed.append((kana[:-1], kind, shown, "shortened"))
    seen, out = set(), []
    for c in plain + changed:
        if c[0] and (c[0], c[3]) not in seen:
            seen.add((c[0], c[3]))
            out.append(c)
    return out


def align(word, reading):
    """WORD's reading cut per character: [(char, kana, (kind, shown, change)
    or None)], or None when no reading of its kanji fits."""
    reading = hiragana(reading)

    def go(i, r, prev):
        if i == len(word):
            return [] if r == len(reading) else None
        c = word[i]
        if not is_kanji(c):
            h = hiragana(c)
            if reading.startswith(h, r):
                rest = go(i + 1, r + len(h), None)
                return None if rest is None else [(c, h, None)] + rest
            return None
        key = prev if c == "々" and prev else c
        for kana, kind, shown, change in sorted(reading_choices(key), key=lambda x: (x[3] != "", -len(x[0]))):
            if reading.startswith(kana, r):
                rest = go(i + 1, r + len(kana), key)
                if rest is not None:
                    return [(c, kana, (kind, shown, change))] + rest
        return None

    return go(0, 0, None)


def kanji_in_word(ch, word, furigana):
    """How CH sounds in WORD: {"kana", "kind", "shown", "change"} (from its
    readings), {"kana"} (the furigana's own, not one of the dictionary's),
    {"special": the whole word's reading}, or None (no reading)."""
    pieces = []  # (base, reading) for each furigana word; kana alone as itself
    last = 0
    text = re.sub(r"<[^>]*>", "", furigana or "")
    for m in FURIGANA.finditer(text):
        if m.start() > last:
            for c in text[last:m.start()].strip():
                pieces.append((c, hiragana(c)))
        pieces.append((m.group(1), m.group(2)))
        last = m.end()
    for c in text[last:].strip():
        pieces.append((c, hiragana(c)))
    for p, (base, reading) in enumerate(pieces):
        if ch not in base:
            continue
        # The sound after it: っ is written as the next consonant (がっこう: gak).
        after = hiragana(pieces[p + 1][1])[:1] if p + 1 < len(pieces) else ""
        if base == ch:  # its own furigana (DAI's cards: one per kanji)
            for kana, kind, shown, change in reading_choices(ch):
                if kana == hiragana(reading):
                    return {"kana": reading, "kind": kind, "shown": shown, "change": change, "next": after}
            return {"kana": reading, "next": after}
        cut = align(base, reading)
        if cut is None:
            return {"special": reading}
        for i, (c, kana, how) in enumerate(cut):
            if c == ch and how:
                kind, shown, change = how
                nxt = cut[i + 1][1][:1] if i + 1 < len(cut) else after
                return {"kana": kana, "kind": kind, "shown": shown, "change": change, "next": nxt}
    return None


def segment_romaji(kana, after=""):
    """KANA's romaji where it stands: a final っ is the next sound's
    consonant (がっ before こ: gak)."""
    if kana.endswith(("っ", "ッ")) and after:
        whole, tail = romaji(kana + after), romaji(after)
        return whole[:-len(tail)] if tail and whole.endswith(tail) else romaji(kana)
    return romaji(kana)


def how_line(ch, how, word=""):
    if not how:
        return ""
    if "special" in how:
        return f"Here the whole word is read {how['special']} ({romaji(how['special'])}): a special reading, {ch} isn't said on its own"
    said = f"{how['kana']} ({segment_romaji(how['kana'], how.get('next', ''))})"
    if not how.get("kind"):
        return f"{ch} here is {said}"
    name = "its on reading" if how["kind"] == "on" else "its kun reading"
    if word == ch:
        return f"On its own: {said}, {name}"
    return f"{ch} here is {said}: {name} {how['shown']}" + (f", {CHANGE_WORDS[how['change']]}" if how["change"] else "")


def kanji_words(word_list, ch, limit=4):
    """Your words with CH, each with how CH sounds in it: the word, its
    reading with CH's part in bold, romaji, meaning, and a line saying which
    reading it is. Words where CH has a regular reading come first; the
    first with a sound (Kaishi's recording, a DAI card's checked audio)
    carries it, so the back says the kanji in a word you know (in this field,
    not one of its own: a field added to a note type that has notes makes
    AnkiWeb's next sync a full upload)."""
    found, seen = [], set()
    for order, w in enumerate(word_list):
        f, spec = w["fields"], w["spec"]
        word = _strip(f.get(spec["word"]) or "")
        if ch not in word or word in seen:
            continue
        seen.add(word)
        furigana = f.get(spec["furigana"]) or ""
        reading = reading_of(furigana)
        how = kanji_in_word(ch, word, furigana) if reading and reading != word else None
        # The kanji alone first (its audio is the kanji's), then words where
        # it keeps a reading of its own, then changed ones, then special.
        rank = (-1 if word == ch else 0) if how and how.get("kind") and not how.get("change") \
            else 1 if how and how.get("kind") else 2
        found.append((rank, order, word, reading, _strip(f.get(spec["meaning"]) or ""), how,
                      re.search(r"\[sound:[^\]]+\]", f.get(spec["audio"]) or "")))
    found.sort(key=lambda x: (x[0], x[1]))
    lines, sounded = [], False
    for rank, order, word, reading, meaning, how, sound in found[:limit]:
        shown_reading = html.escape(reading)
        if how and how.get("kana") and how["kana"] in reading:
            i = reading.index(how["kana"])
            shown_reading = (html.escape(reading[:i]) + "<b>" + html.escape(how["kana"]) + "</b>"
                             + html.escape(reading[i + len(how["kana"]):]))
        line = html.escape(word) + (f" {shown_reading} ({html.escape(romaji(reading))})" if reading and reading != word else "")
        line += f" · {html.escape(meaning)}" if meaning else ""
        if sound and not sounded:
            line += " " + sound.group(0)
            sounded = True
        explain = how_line(ch, how, word)
        lines.append(f"<div class=word>{line}</div>" + (f"<div class=how>{html.escape(explain)}</div>" if explain else ""))
    return "".join(lines)


def readings_text(k):
    """The kanji's readings, said plainly: on (Chinese, mostly in
    compounds), kun (Japanese, alone or with kana after it)."""
    out = []
    if k.get("on"):
        out.append("on (from Chinese, mostly in words of several kanji): " + "、".join(k["on"]))
    if k.get("kun"):
        kun = []
        for r in k["kun"]:
            shown = kun_shown(r)
            if shown not in kun:
                kun.append(shown)
        out.append("kun (Japanese, alone or with kana after it): " + "、".join(kun))
    return "<br>".join(html.escape(x) for x in out)


def kanji_fields(ch, word_list, ui):
    d = data()
    k = d["kanji"].get(ch) or {}
    parts = d["parts"]
    shown = [f"{p} {parts.get(p, [p, ''])[1]}".strip() for p in k.get("c", [])]
    return {
        "Kanji": ch,
        "Keyword": k.get("k", ""),
        "Meanings": html.escape(", ".join(k.get("m", [])[1:])),
        "Parts": html.escape(" + ".join(shown)),
        "Words": kanji_words(word_list, ch),
        "Readings": readings_text(k),
        "Han Viet": html.escape(", ".join(k.get("v", []))) if ui.startswith("vi") else "",
        "Strokes": str(k.get("s") or ""),
    }


def sync_kanji(col, base, ui, stories=None, words=None):
    """New Kanji cards for the kanji of the words you've started; the words
    and stories of the existing ones brought up to date. → how many new.
    WORDS: word_notes(col), when already read."""
    stories = {k: v for k, v in (stories or {}).items() if isinstance(k, str) and len(k) == 1 and isinstance(v, str)}
    words = word_notes(col) if words is None else words
    started = [w for w in words if w["started"]]
    wanted = []
    for w in started:
        for ch in _strip(w["fields"].get(w["spec"]["word"]) or ""):
            if is_kanji(ch) and ch != "々" and ch not in wanted:
                wanted.append(ch)
    have = _existing(col, KANJI_MODEL, "Kanji")
    if not wanted and not have:
        return 0
    m = ensure_model(col, KANJI_MODEL, KANJI_FIELDS, KANJI_FRONT, KANJI_BACK, "Recognise")
    did = ensure_deck(col, kanji_deck(base), KANJI_NEW_PER_DAY)
    # The ones there: their words follow what you study; a story given
    # fills an empty one (yours is never replaced).
    for ch, nid in have.items():
        note = col.get_note(nid)
        fields = kanji_fields(ch, started, ui)
        changed = False
        for name in ("Words", "Readings"):
            if note[name] != fields[name]:
                note[name] = fields[name]
                changed = True
        if ch in stories and not _strip(note["Story"]):
            note["Story"] = html.escape(stories[ch].strip()[:400])
            changed = True
        if changed:
            col.update_note(note)
    room = PENDING - _pending(col, did)
    added = 0
    for ch in wanted:
        if room <= 0:
            break
        if ch in have or ch not in data()["kanji"]:
            continue
        n = col.new_note(m)
        for name, value in kanji_fields(ch, started, ui).items():
            n[name] = value
        if ch in stories:
            n["Story"] = html.escape(stories[ch].strip()[:400])
        n.tags = ["nixbook", "kanji"]
        col.add_note(n, did)
        have[ch] = n.id
        room -= 1
        added += 1
    return added


# What the last sync saw: the collection (its path and modification time,
# which every review, edit and note added moves) and the settings it used.
# The same again with no stories to put in: nothing to make, and the sync
# (on Anki's own thread, after each review session) is skipped.
_last_sync = {"key": None}


def sync(col, stories=None):
    s = settings()
    if not s["practiceDecks"]:
        return {"kanaWords": 0, "kanji": 0, "off": True}
    key = (getattr(col, "path", ""), col.mod, s["deck"], s["ui"])
    if not stories and _last_sync["key"] == key:
        return {"kanaWords": 0, "kanji": 0}
    know = knowledge(col)
    words = word_notes(col)
    report = {"kanaWords": sync_kana_words(col, s["deck"], know, words),
              "kanji": sync_kanji(col, s["deck"], s["ui"], stories, words)}
    # Read after: the notes it added moved it.
    _last_sync["key"] = (getattr(col, "path", ""), col.mod, s["deck"], s["ui"])
    return report


# ---------------------------------------------------------------- cached for the reviewer


class Cache:
    """Knowledge for card_will_show, read again after an answer or 60 s."""

    def __init__(self):
        self.know, self.at = None, 0

    def get(self, col):
        if self.know is None or time.monotonic() - self.at > 60:
            self.know, self.at = knowledge(col), time.monotonic()
        return self.know

    def drop(self, *_):
        self.know = None

    def answered(self, reviewer, card, ease=None):
        """reviewer_did_answer_card: dropped only when the card answered is
        a kana or Kanji card (what it is read from); a word card answered
        changes nothing it knows."""
        know = self.know
        if know is None:
            return
        try:
            mid = card.note().mid
        except Exception:  # noqa: BLE001 - not sure: read it again
            self.know = None
            return
        if mid in know.mids:
            self.know = None


cache = Cache()


def card_will_show(text, card, kind, col):
    """Anki's card_will_show: the help on word cards."""
    if not kind.startswith(("review", "preview", "clayout")):
        return text
    try:
        # The note type first: most cards shown aren't word cards, and need
        # nothing else read.
        note = card.note()
        model = note.note_type()["name"]
        if model not in HELP_MODELS:
            return text
        if not settings()["readingHelp"]:
            return text
        know = cache.get(col)
        if not know.learning_kana:
            return text
        if kind.endswith("Question"):
            fields = dict(note.items())
            out = question_help(text, fields, model, know)
        else:
            out = answer_help(text, model, know)
        return HELP_CSS + out if out != text else text
    except Exception as error:  # never keep a card from showing
        print(f"nixbook-shell: reading help left out: {error}")
        return text
