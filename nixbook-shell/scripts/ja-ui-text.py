#!/usr/bin/env python3
"""How to read the shell's interface in Japanese (language.japanese).

From the Japanese translation (src/translations/ja_JP.json, written in kanji and
kana as a Japanese UI is), this makes ja_JP@reading.json: each string's romaji,
as you type it with Mozc ("Settei o hiraku"), which the shell writes in small
type under the Japanese where there is room (ReadingText.qml). Readings come
from MeCab (fugashi + unidic-lite). A string with nothing Japanese in it has
no reading.

The Japanese itself must not be wider than the English it replaces, or menus
overflow: `check` measures each string with the shell's fonts (Inter for
Latin, Noto Sans CJK JP for Japanese; advance widths from the fonts' own
tables) against a budget made from the English (tests).

  ja-ui-text.py generate JA.json OUTDIR
  ja-ui-text.py check JA.json --latin FONT --cjk FONT [--keys KEYS.json] [--strict]
  ja-ui-text.py show TEXT…   (a Japanese text's romaji, kana and furigana, to try)
  ja-ui-text.py serve        (the shell's reading helper, nixbook-ja-reading:
                              a JSON string per line in, {"t", "r"} per line out)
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
    # The copula is a word of its own (taihen deshita, not taihendeshita).
    if tok.pos1 == "助動詞" and tok.surface in ("に", "な", "で", "だ", "です", "でし", "でしょ", "だっ", "だろ"):
        return False
    return tok.pos1 in ("助動詞", "接尾辞") or (
        tok.pos1 == "助詞" and tok.pos2 == "接続助詞" and tok.surface in ("て", "で", "ば")
    )


def romaji(tokens):
    out = ""
    prev_jp = False
    prev_prefix = False
    for t in tokens:
        # Punctuation first: ・ sits in the katakana block (t.jp).
        if t.surface in PUNCT:
            out = out.rstrip(" ") + PUNCT[t.surface]
            prev_jp = False
        elif t.jp:
            if t.pos1 == "助詞" and t.surface in PARTICLE:
                r = PARTICLE[t.surface]
            else:
                r = kana_romaji(t.reading or t.surface)
            if out and not attaches(t) and not prev_prefix and not out[-1] in " (“\n":
                out += " "
            out += r
            prev_jp = True
            prev_prefix = t.pos1 == "接頭辞"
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


KEEP = "/*keep*/"


# ---------------------------------------------------------------- commands


def load(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


# Dates: MeCab reads 30日 as "30ka" and (月) as "gatsu". Days 1-10, 14, 20
# and 24 have their own words; the others are N-nichi; the weekday in
# brackets is its short reading.
DAY_WORDS = {
    1: "tsuitachi", 2: "futsuka", 3: "mikka", 4: "yokka", 5: "itsuka", 6: "muika",
    7: "nanoka", 8: "youka", 9: "kokonoka", 10: "tooka", 14: "juuyokka",
    20: "hatsuka", 24: "nijuuyokka",
}
WEEKDAYS = {"月": "getsu", "火": "ka", "水": "sui", "木": "moku", "金": "kin", "土": "do", "日": "nichi"}
DATE = re.compile(r"(?:(\d+)年)?(\d+)月(?:(\d+)日)?(?:\(([月火水木金土日])\))?|(\d+)日(?:\(([月火水木金土日])\))?")


def date_romaji(m):
    year, month, day, wd, day2, wd2 = m.groups()
    parts = []
    if year:
        parts.append(f"{year}-nen")
    if month:
        parts.append(f"{month}-gatsu")
    d = day or day2
    if d:
        parts.append(DAY_WORDS.get(int(d), f"{d}-nichi"))
    w = wd or wd2
    if w:
        parts.append(f"({WEEKDAYS[w]})")
    return " ".join(parts)


def reading(japanese, tok):
    """A Japanese string's romaji, or "" when it has nothing Japanese."""
    ja = japanese[: -len(KEEP)].strip() if japanese.endswith(KEEP) else japanese
    if not is_japanese(ja):
        return ""
    out, at = [], 0
    for m in DATE.finditer(ja):
        if m.start() > at:
            out.append(romaji(tok(ja[at:m.start()])))
        out.append(date_romaji(m))
        at = m.end()
    if at < len(ja):
        out.append(romaji(tok(ja[at:])))
    # romaji() capitalises each piece: only a sentence's start keeps it.
    for i in range(1, len(out)):
        if out[i] and out[i - 1] and not out[i - 1].rstrip().endswith((".", "!", "?")):
            out[i] = out[i][:1].lower() + out[i][1:]
    rom = re.sub(r" {2,}", " ", " ".join(x for x in out if x)).strip()
    rom = rom[:1].upper() + rom[1:] if rom else rom
    return "" if rom == ja else rom


def cmd_generate(a):
    ja = load(a.ja)
    tok = Tokenizer()
    out = {}
    for en, text in ja.items():
        if isinstance(text, str) and text.strip():
            r = reading(text, tok)
            if r:
                out[en] = r
    os.makedirs(a.outdir, exist_ok=True)
    with open(os.path.join(a.outdir, "ja_JP@reading.json"), "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=2, sort_keys=True)
        f.write("\n")
    print(f"{len(out)} readings")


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


def cmd_serve(a):
    """The romaji of Japanese text the shell shows that isn't one of its own
    strings (a song, a window title, a date): one JSON string per line on
    stdin, {"t": text, "r": romaji or ""} per line on stdout, in order."""
    tok = Tokenizer()
    for line in sys.stdin:
        line = line.strip()
        if not line:
            continue
        try:
            text = json.loads(line)
            r = reading(str(text)[:2000], tok)
        except Exception:
            text, r = line, ""
        sys.stdout.write(json.dumps({"t": text, "r": r}, ensure_ascii=False) + "\n")
        sys.stdout.flush()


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
    c.add_argument("--latin", required=True)
    c.add_argument("--cjk", required=True)
    sub.add_parser("serve")
    s = sub.add_parser("show")
    s.add_argument("text", nargs="+")
    a = p.parse_args()
    return {"generate": cmd_generate, "check": cmd_check, "show": cmd_show, "serve": cmd_serve}[a.cmd](a) or 0


if __name__ == "__main__":
    sys.exit(main())
