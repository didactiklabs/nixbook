#!/usr/bin/env python3
"""The Japanese learning levels of the shell's interface (language.japanese.level).

From the Japanese translation (src/translations/ja_JP.json, written in kanji and
kana as a Japanese UI is), this makes the versions a learner reads on the way to it:

  ja_JP@romaji.json    level 1: the same Japanese in romaji ("Settei o hiraku")
  ja_JP@kana.json      level 2: kana only, kanji replaced by their reading
  ja_JP@furigana.json  level 3: kanji with their reading after them, 設定(せってい)

Level 4 is ja_JP.json itself. Readings come from MeCab (fugashi + unidic-lite).

No version may be wider than the English it replaces, or menus overflow: every
string has a width budget measured with the shell's fonts (Inter for Latin,
Noto Sans CJK JP for Japanese; advance widths from the fonts' own tables). A
version over its budget falls back: romaji → the English; kana → kanji put back
on the longest words until it fits; furigana → readings dropped, the widest
first. `check` reports the Japanese translation's own overflows (tests).

  ja-ui-text.py generate JA.json OUTDIR --latin FONT --cjk FONT
  ja-ui-text.py check JA.json --latin FONT --cjk FONT [--keys KEYS.json] [--strict]
  ja-ui-text.py show TEXT…   (the four versions of a Japanese text, to try)
"""

import argparse
import json
import os
import re
import sys
import unicodedata

# ---------------------------------------------------------------- widths


class Widths:
    """Advance width of a text in em: Latin from the UI font, the rest from
    the CJK one (what fontconfig falls back to)."""

    def __init__(self, latin, cjk):
        from fontTools.ttLib import TTCollection, TTFont

        self.latin = self._load(TTFont(latin))
        if cjk.endswith((".ttc", ".otc")):
            faces = TTCollection(cjk).fonts
            face = next(
                (f for f in faces if "JP" in (f["name"].getDebugName(1) or "")),
                faces[0],
            )
        else:
            face = TTFont(cjk)
        self.cjk = self._load(face)
        self.cache = {}

    @staticmethod
    def _load(font):
        upm = font["head"].unitsPerEm
        hmtx = font["hmtx"].metrics
        cmap = font.getBestCmap()
        return {cp: hmtx[g][0] / upm for cp, g in cmap.items() if g in hmtx}

    def char(self, c):
        w = self.cache.get(c)
        if w is None:
            cp = ord(c)
            w = self.latin.get(cp)
            if w is None:
                w = self.cjk.get(cp, 1.0)
            self.cache[c] = w
        return w

    def line(self, text):
        """The widest line (a multi-line string wraps where it says)."""
        return max(
            (sum(self.char(c) for c in ln) for ln in strip_markup(text).split("\n")),
            default=0.0,
        )


def strip_markup(text):
    return re.sub(r"<[^>]+>", "", text)


def budget(widths, english):
    """How wide a version may be. A short single-line label sits in a fixed
    place (a button, a menu row, a tab): barely wider than the English. Longer
    text wraps, so a little more room. The extra em lets a one-word label take
    its usual Japanese word (Stopwatch: ストップウォッチ is still too wide and is
    checked where it sits)."""
    w = widths.line(english)
    if "\n" not in english and len(english) <= 48:
        return w * 1.25 + 1.0
    return w * 1.35


# ---------------------------------------------------------------- tokens

KATA = (0x30A1, 0x30F6)
HIRA_OFFSET = 0x60


def has_kanji(s):
    return any(
        0x4E00 <= ord(c) <= 0x9FFF or 0x3400 <= ord(c) <= 0x4DBF or c in "々〆ヶ"
        for c in s
    )


def is_japanese(s):
    return any(
        0x3040 <= ord(c) <= 0x30FF or 0x4E00 <= ord(c) <= 0x9FFF or c in "々〆ー"
        for c in s
    )


def to_hira(s):
    return "".join(
        chr(ord(c) - HIRA_OFFSET) if KATA[0] <= ord(c) <= KATA[1] else c for c in s
    )


# Spans no tokenizer sees: placeholders, markup, links, line breaks.
PROTECTED = re.compile(r"(%\d+|%%|<[^>]+>|https?://\S+|\n|\{[^}]*\})")


class Token:
    __slots__ = ("surface", "reading", "pron", "pos1", "pos2", "space", "jp")

    def __init__(self, surface, reading="", pron="", pos1="", pos2="", space="", jp=False):
        self.surface = surface
        self.reading = reading  # katakana, as spelt (セッテイ)
        self.pron = pron  # katakana, as said (セッテー)
        self.pos1 = pos1
        self.pos2 = pos2
        self.space = space  # the white space before it in the source
        self.jp = jp


class Tokenizer:
    def __init__(self):
        import fugashi

        self.tagger = fugashi.Tagger()

    def __call__(self, text):
        out = []
        for i, part in enumerate(PROTECTED.split(text)):
            if not part:
                continue
            if i % 2 == 1:
                out.append(Token(part))
                continue
            for w in self.tagger(part):
                f = w.feature
                kana = getattr(f, "kana", None)
                kana = kana if kana and kana != "*" else ""
                pron = getattr(f, "pron", None)
                pron = pron if pron and pron != "*" else kana
                jp = is_japanese(w.surface)
                if jp and not kana:
                    kana = w.surface  # unknown word in kana: as written
                out.append(Token(w.surface, kana, pron, f.pos1, f.pos2, w.white_space, jp))
        return fix_readings(merge_affixes(out))


def fix_readings(tokens):
    """MeCab's few wrong readings in UI text: 何も/何か/何が/何を are なに;
    日本 (日本語, 日本人) is にほん, the usual reading (unidic gives にっぽん)."""
    for i, t in enumerate(tokens):
        if t.surface.startswith("日本") and t.reading.startswith("ニッポン"):
            t.reading = "ニホン" + t.reading[len("ニッポン"):]
            t.pron = t.reading
        nxt = tokens[i + 1].surface if i + 1 < len(tokens) else ""
        if t.surface == "何" and nxt in ("も", "か", "が", "を", "かを"):
            t.reading = t.pron = "ナニ"
    return tokens


# Nouns MeCab gives on their own that make one word with the kanji noun
# before them: 日本語 (nihongo, not "nihon go"), 自動的, 安全性 (not 人:
# じん after a nationality, にん in 管理人, MeCab knows the words).
SUFFIX_NOUNS = {"語", "的", "性", "化", "用", "者", "式", "版", "製", "類"}


def merge_affixes(tokens):
    """再 + 起動, 自動 + 的: one word, one reading."""
    out = []
    for t in tokens:
        p = out[-1] if out else None
        if (
            p is not None
            and p.jp
            and t.jp
            and not t.space
            and (p.pos1 == "接頭辞" or t.pos1 == "接尾辞" or (t.surface in SUFFIX_NOUNS and has_kanji(p.surface)))
            and (has_kanji(p.surface) or has_kanji(t.surface))
        ):
            p.surface += t.surface
            p.reading += t.reading
            p.pron += t.pron
            if p.pos1 == "接頭辞":
                p.pos1, p.pos2 = t.pos1, t.pos2
            continue
        out.append(t)
    return out


# ---------------------------------------------------------------- romaji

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
    "わ": "wa", "ゐ": "i", "ゑ": "e", "を": "wo", "ん": "n",
    "が": "ga", "ぎ": "gi", "ぐ": "gu", "げ": "ge", "ご": "go",
    "ざ": "za", "じ": "ji", "ず": "zu", "ぜ": "ze", "ぞ": "zo",
    "だ": "da", "ぢ": "ji", "づ": "zu", "で": "de", "ど": "do",
    "ば": "ba", "び": "bi", "ぶ": "bu", "べ": "be", "ぼ": "bo",
    "ぱ": "pa", "ぴ": "pi", "ぷ": "pu", "ぺ": "pe", "ぽ": "po",
    "ゔ": "vu",
    "ぁ": "a", "ぃ": "i", "ぅ": "u", "ぇ": "e", "ぉ": "o",
    "ゃ": "ya", "ゅ": "yu", "ょ": "yo", "ゎ": "wa",
}
# Two kana read as one sound: きゃ, しょ, ティ, ウィ, ファ…
DIGRAPH = {
    "ゃ": "a", "ゅ": "u", "ょ": "o",
}
SMALL_VOWEL = {"ぁ": "a", "ぃ": "i", "ぅ": "u", "ぇ": "e", "ぉ": "o"}
SPECIAL_PAIRS = {
    "てぃ": "ti", "でぃ": "di", "とぅ": "tu", "どぅ": "du",
    "うぃ": "wi", "うぇ": "we", "うぉ": "wo",
    "ふぁ": "fa", "ふぃ": "fi", "ふぇ": "fe", "ふぉ": "fo",
    "しぇ": "she", "じぇ": "je", "ちぇ": "che",
    "ゔぁ": "va", "ゔぃ": "vi", "ゔぇ": "ve", "ゔぉ": "vo",
}


def kana_romaji(kana):
    """Hepburn as Mozc types it (きょう → kyou, ん → n, っ doubles)."""
    s = to_hira(kana)
    out = []
    i = 0
    double = False
    while i < len(s):
        c = s[i]
        nxt = s[i + 1] if i + 1 < len(s) else ""
        if c == "っ":
            double = True
            i += 1
            continue
        if c == "ー":
            last = next((ch for ch in reversed("".join(out)) if ch in "aeiou"), "")
            out.append(last)
            i += 1
            continue
        pair = c + nxt
        if c == "ん":
            # Before a vowel or y: n' (kan'i, not ka-ni).
            nr = ROMAJI.get(nxt, "")
            r = "n'" if nr[:1] in ("a", "e", "i", "o", "u", "y") and nxt not in "ゃゅょぁぃぅぇぉ" else "n"
            i += 1
        elif pair in SPECIAL_PAIRS:
            r = SPECIAL_PAIRS[pair]
            i += 2
        elif nxt in DIGRAPH and c in ROMAJI and c not in "ゃゅょ":
            base = ROMAJI[c]
            if base in ("shi", "chi", "ji"):
                r = base[:-1] + DIGRAPH[nxt]
            else:
                r = base[:-1] + "y" + DIGRAPH[nxt]
            i += 2
        elif c in ROMAJI:
            r = ROMAJI[c]
            i += 1
        else:
            r = unicodedata.normalize("NFKC", c)
            i += 1
        if double and r and r[0] not in "aeiou":
            r = ("t" if r.startswith("ch") else r[0]) + r
        double = False
        out.append(r)
    return "".join(out)


PUNCT = {
    "、": ", ", "。": ". ", "・": " · ", "「": "“", "」": "”", "『": "“", "』": "”",
    "（": " (", "）": ") ", "！": "! ", "？": "? ", "：": ": ", "；": "; ",
    "〜": "~", "～": "~", "…": "…", "　": " ",
}
PARTICLE = {"は": "wa", "へ": "e", "を": "o"}


def attaches(tok):
    """Written with the word before it: endings, auxiliaries, て/ば…"""
    if tok.pos1 == "助動詞" and tok.surface in ("に", "な", "で", "だ", "です"):
        return False
    return tok.pos1 in ("助動詞", "接尾辞") or (
        tok.pos1 == "助詞" and tok.pos2 == "接続助詞" and tok.surface in ("て", "で", "ば")
    )


def romaji(tokens):
    out = ""
    prev_jp = False
    prev_prefix = False
    for t in tokens:
        if t.jp:
            if t.pos1 == "助詞" and t.surface in PARTICLE:
                r = PARTICLE[t.surface]
            else:
                r = kana_romaji(t.reading or t.surface)
            if out and not attaches(t) and not prev_prefix and not out[-1] in " (“\n":
                out += " "
            out += r
            prev_jp = True
            prev_prefix = t.pos1 == "接頭辞"
        elif t.surface in PUNCT:
            out = out.rstrip(" ") + PUNCT[t.surface]
            prev_jp = False
        else:
            s = unicodedata.normalize("NFKC", t.surface)
            if prev_jp and not t.space and (s[:1].isalnum() or s[:1] == "("):
                out += " "
            out += t.space + s
            prev_jp = False
            prev_prefix = False
    out = re.sub(r" {2,}", " ", out).strip(" ")
    out = re.sub(r" +([,.!?:;)”])", r"\1", out)
    # Capitals where an English menu has them: the start, after a sentence.
    out = re.sub(r"(^|[.!?]\s+|\n)([a-z])", lambda m: m.group(1) + m.group(2).upper(), out)
    return out


# ---------------------------------------------------------------- kana, furigana


def kana_form(t):
    return to_hira(t.reading) if t.jp and has_kanji(t.surface) and t.reading else t.surface


def furigana_form(t):
    """設定 → 設定(せってい); 開く → 開(ひら)く: the kana around the kanji stay."""
    if not (t.jp and has_kanji(t.surface) and t.reading):
        return t.surface
    surf, read = t.surface, to_hira(t.reading)
    pre = 0
    while pre < len(surf) and pre < len(read) and not has_kanji(surf[pre]) and to_hira(surf[pre]) == read[pre]:
        pre += 1
    suf = 0
    while (
        suf < len(surf) - pre
        and suf < len(read) - pre
        and not has_kanji(surf[-1 - suf])
        and to_hira(surf[-1 - suf]) == read[-1 - suf]
    ):
        suf += 1
    core = surf[pre: len(surf) - suf]
    core_read = read[pre: len(read) - suf]
    if not core_read:
        return surf
    return surf[:pre] + core + "(" + core_read + ")" + surf[len(surf) - suf:]


def join(tokens, forms):
    return "".join(t.space + f for t, f in zip(tokens, forms))


def fitted(tokens, full, plain, widths, room, seen=None):
    """Each token's `full` form while the whole fits in `room`, putting the
    `plain` form back first on the words seen most often in the interface
    (`seen`: they are learnt first; a rare word keeps its reading), then on
    the widest."""
    forms = [full(t) for t in tokens]
    seen = seen or {}
    gain = sorted(
        (i for i, t in enumerate(tokens) if forms[i] != plain(t)),
        key=lambda i: (
            -seen.get(tokens[i].surface, 0),
            widths.line(plain(tokens[i])) - widths.line(forms[i]),
        ),
    )
    for i in gain:
        if widths.line(join(tokens, forms)) <= room:
            break
        forms[i] = plain(tokens[i])
    return join(tokens, forms)


KEEP = "/*keep*/"


def versions(english, japanese, tok, widths, seen=None):
    keep = japanese.endswith(KEEP)
    ja = japanese[: -len(KEEP)].strip() if keep else japanese
    room = budget(widths, english)
    tokens = tok(ja)
    rom = romaji(tokens)
    if widths.line(rom) > room:
        rom = english
    kana = fitted(tokens, kana_form, lambda t: t.surface, widths, room, seen)
    furi = fitted(tokens, furigana_form, lambda t: t.surface, widths, room, seen)
    return {"romaji": rom, "kana": kana, "furigana": furi}


# ---------------------------------------------------------------- commands


def load(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def cmd_generate(a):
    ja = load(a.ja)
    widths = Widths(a.latin, a.cjk)
    tok = Tokenizer()
    out = {"romaji": {}, "kana": {}, "furigana": {}}
    # How often each word with kanji is in the interface.
    seen = {}
    for text in ja.values():
        if isinstance(text, str):
            for t in tok(text):
                if t.jp and has_kanji(t.surface):
                    seen[t.surface] = seen.get(t.surface, 0) + 1
    for en, text in ja.items():
        if not isinstance(text, str) or not text.strip():
            continue
        for level, v in versions(en, text, tok, widths, seen).items():
            out[level][en] = v
    os.makedirs(a.outdir, exist_ok=True)
    for level, d in out.items():
        with open(os.path.join(a.outdir, f"ja_JP@{level}.json"), "w", encoding="utf-8") as f:
            json.dump(d, f, ensure_ascii=False, indent=2, sort_keys=True)
            f.write("\n")
    print(f"{len(out['kana'])} strings, 3 versions")


PLACEHOLDER = re.compile(r"%\d+|<[^>]+>|\{[^}]*\}")


def cmd_check(a):
    ja = load(a.ja)
    widths = Widths(a.latin, a.cjk)
    problems = []
    for en, text in ja.items():
        t = text[: -len(KEEP)].strip() if text.endswith(KEEP) else text
        if sorted(PLACEHOLDER.findall(en)) != sorted(PLACEHOLDER.findall(t)):
            problems.append(f"placeholders differ: {en!r} → {t!r}")
        if en.count("\n") != t.count("\n") and "\n" in en and len(en) <= 120:
            problems.append(f"line breaks differ: {en!r} → {t!r}")
        w, room = widths.line(t), budget(widths, en)
        if w > room:
            problems.append(f"too wide ({w:.1f} > {room:.1f} em): {en!r} → {t!r}")
    missing = []
    if a.keys:
        missing = [k for k in load(a.keys) if k not in ja]
    for p in problems:
        print(p)
    if missing:
        print(f"{len(missing)} strings untranslated, e.g. {missing[:5]}")
    print(f"{len(ja)} strings, {len(problems)} problems")
    return 1 if a.strict and (problems or missing) else 0


# ---------------------------------------------------------------- deck

# Parts of speech that aren't words to learn on their own.
SKIP_POS = {"prt", "aux", "aux-v", "aux-adj", "conj", "cop", "suf", "pref", "ctr", "int", "unc"}
POS_NAME = [
    ("v", "verb"), ("adj-i", "i-adjective"), ("adj-na", "na-adjective"), ("adj", "adjective"),
    ("adv", "adverb"), ("n", "noun"), ("pn", "pronoun"), ("exp", "expression"),
]


def pos_name(tags):
    for prefix, name in POS_NAME:
        if any(t == prefix or t.startswith(prefix + "-") or t.startswith(prefix) for t in tags):
            return name
    return ""


# Fragments of endings and tokenizer splits that look like words (まし of
# ました, イン of ログイン).
DECK_SKIP = {"まし", "イン", "アウト", "まじ", "てる", "ちゃう"}

# MeCab's parts of speech worth learning as words (not particles, endings,
# names, numbers).
WORD_POS = {"名詞", "動詞", "形容詞", "形状詞", "副詞", "代名詞", "連体詞", "感動詞"}


def dictionary_form(tagger, text):
    """(surface, lemma) when `text` is one word in its dictionary form, else None."""
    words = list(tagger(text))
    if len(words) != 1:
        return None
    w = words[0]
    f = w.feature
    if f.pos1 not in WORD_POS or f.pos2 in ("固有名詞", "数詞"):
        return None
    cform = getattr(f, "cForm", None) or "*"
    if f.pos1 in ("動詞", "形容詞") and not cform.startswith("終止形"):
        return None
    lemma = (getattr(f, "lemma", None) or w.surface).split("-")[0]
    return w.surface, lemma


def cmd_deck(a):
    """words.json for the word widget: JMdict's common words in the order of
    how often they are written (wordfreq), each with its reading, romaji,
    meaning and how often it appears in the shell's own menus (`u`)."""
    import wordfreq

    jm = load(a.jmdict)["words"]
    by_kanji, by_kana = {}, {}
    for e in jm:
        for k in e["kanji"]:
            if k["common"]:
                by_kanji.setdefault(k["text"], []).append(e)
        for k in e["kana"]:
            if k["common"]:
                by_kana.setdefault(k["text"], []).append(e)

    tagger = Tokenizer().tagger

    def kanji_entry(text, reading=None):
        # 居る is two entries, いる and おる: the one read as written.
        es = by_kanji.get(text) or []
        if reading:
            for e in es:
                if any(k["text"] == reading for k in e["kana"]):
                    return e
        return es[0] if es else None

    def entry(surface, lemma):
        if has_kanji(surface):
            return kanji_entry(surface) or kanji_entry(lemma)
        # A kana word: its kanji form when MeCab knows one (いる → 居る,
        # not 要る), else the kana entry.
        ks = by_kana.get(surface) or []
        if not has_kanji(lemma):
            return ks[0] if ks else None
        for k in ks:
            if any(x["text"] == lemma for x in k["kanji"]):
                return k
        return kanji_entry(lemma, surface)

    def usually_kana(e):
        return any("uk" in s.get("misc", []) for s in e["sense"][:2])

    # How often each word is in the menus (their dictionary forms).
    ui = {}
    for text in load(a.ja).values():
        if not isinstance(text, str):
            continue
        for w in tagger(text):
            f = w.feature
            if f.pos1 not in WORD_POS or f.pos2 in ("固有名詞", "数詞"):
                continue
            lemma = (getattr(f, "lemma", None) or w.surface).split("-")[0]
            e = entry(w.surface, lemma) or entry(lemma, lemma)
            if e is not None:
                ui[e["id"]] = ui.get(e["id"], 0) + 1

    out, seen = [], set()

    def add(surface, lemma, rank):
        e = entry(surface, lemma)
        if e is None or e["id"] in seen:
            return
        senses = [s for s in e["sense"] if not all(t in SKIP_POS for t in s.get("partOfSpeech", []))]
        if not senses:
            return
        kana = next((k["text"] for k in e["kana"] if k["common"]), e["kana"][0]["text"])
        if not has_kanji(surface) and any(k["text"] == surface for k in e["kana"]):
            kana = surface  # いる, not the entry's first reading おる
        if len(kana) < 2 or surface in DECK_SKIP:
            return  # 卯 (う), fragments of endings
        kanji = next((k["text"] for k in e["kanji"] if k["common"]), "")
        word = kana if (usually_kana(e) or not kanji) else (surface if has_kanji(surface) else kanji)
        if len(word) == 1 and not has_kanji(word):
            return
        seen.add(e["id"])
        out.append(
            {
                "id": e["id"],
                "w": word,
                "r": kana,
                "ro": kana_romaji(kana),
                "m": "; ".join(s["gloss"][0]["text"] for s in senses[:3] if s.get("gloss")),
                "p": pos_name(senses[0].get("partOfSpeech", [])),
                "f": rank,
                "u": ui.get(e["id"], 0),
            }
        )

    rank = 0
    for word in wordfreq.iter_wordlist("ja"):
        if not is_japanese(word):
            continue
        rank += 1
        form = dictionary_form(tagger, word)
        if form:
            add(*form, rank)
        if len(out) >= a.size:
            break
    # Menu words beyond the frequency list's reach still count.
    by_id = {e["id"]: e for e in jm}
    for eid in sorted(ui, key=lambda i: -ui[i]):
        e = by_id[eid]
        k = next((x["text"] for x in e["kanji"] if x["common"]), None) or e["kana"][0]["text"]
        add(k, k, rank + 1)
    os.makedirs(os.path.dirname(a.out) or ".", exist_ok=True)
    with open(a.out, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
    print(f"{len(out)} words, {sum(1 for w in out if w['u'])} in the menus")


def cmd_show(a):
    tok = Tokenizer()
    for text in a.text:
        tokens = tok(text)
        print(text)
        print("  romaji  ", romaji(tokens))
        print("  kana    ", join(tokens, [kana_form(t) for t in tokens]))
        print("  furigana", join(tokens, [furigana_form(t) for t in tokens]))


def main():
    p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    sub = p.add_subparsers(dest="cmd", required=True)
    g = sub.add_parser("generate")
    g.add_argument("ja")
    g.add_argument("outdir")
    c = sub.add_parser("check")
    c.add_argument("ja")
    c.add_argument("--keys")
    c.add_argument("--strict", action="store_true")
    for s in (g, c):
        s.add_argument("--latin", required=True)
        s.add_argument("--cjk", required=True)
    s = sub.add_parser("show")
    s.add_argument("text", nargs="+")
    d = sub.add_parser("deck")
    d.add_argument("ja")
    d.add_argument("jmdict")
    d.add_argument("out")
    d.add_argument("--size", type=int, default=6000)
    a = p.parse_args()
    return {"generate": cmd_generate, "check": cmd_check, "show": cmd_show, "deck": cmd_deck}[a.cmd](a) or 0


if __name__ == "__main__":
    sys.exit(main())
