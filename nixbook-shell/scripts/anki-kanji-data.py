#!/usr/bin/env python3
"""The kanji data the Anki add-on's Japanese decks use (anki-addon/japanese.py),
made at build time from KANJIDIC2 and KRADFILE (EDRDG, CC BY-SA 4.0, as JSON
from jmdict-simplified, pinned in npins/).

  anki-kanji-data.py KANJIDIC2.json KRADFILE.json OUT.json

OUT.json: {"kanji": {K: {"k": keyword, "m": [meanings], "on": [katakana],
"kun": [hiragana, okurigana after "."], "s": strokes, "f": frequency rank or
0, "g": grade or 0, "j": old JLPT level or 0, "v": [Hán Việt], "c":
[components]}}, "parts": {C: [shown as, meaning]}} — the kanji a learner
meets (a grade, a frequency rank or a JLPT level: about 3,000), plus the
kanji used as their components. Components are KRADFILE's, which lists
every part flat (遅: 王 込 并 羊 尸): a part inside another listed part (王
and 并 in 羊) is left out, and KRADFILE's stand-ins (化 for ⺅, 込 for ⻌…)
are shown as the radical they stand for.
"""

import json
import sys

# KRADFILE writes some radicals with a kanji containing them; what they
# stand for, and a name a learner can picture.
STAND_INS = {
    "化": ("亻", "person"),
    "个": ("𠆢", "umbrella"),
    "并": ("丷", "horns"),
    "刈": ("刂", "knife"),
    "込": ("辶", "road"),
    "尚": ("⺌", "little"),
    "忙": ("忄", "heart"),
    "扎": ("扌", "hand"),
    "汁": ("氵", "water"),
    "犯": ("犭", "beast"),
    "艾": ("艹", "grass"),
    "邦": ("阝", "village"),
    "阡": ("阝", "hill"),
    "老": ("耂", "old"),
    "杰": ("灬", "fire"),
    "礼": ("礻", "altar"),
    "疔": ("疒", "sickness"),
    "禹": ("禸", "track"),
    "初": ("衤", "clothes"),
    "買": ("罒", "net"),
    "乞": ("𠂉", "gun"),
}
# Parts that aren't kanji, or whose dictionary meaning doesn't picture the
# part (KANJIDIC2 gives 口 "mouth", fine; 亠 nothing).
PART_NAMES = {
    "ノ": "slash", "｜": "stick", "丨": "stick", "丶": "drop", "ハ": "legs", "ヨ": "broom",
    "マ": "ma", "ユ": "yu", "亠": "lid", "冖": "cover", "宀": "roof", "冫": "ice",
    "勹": "wrap", "匚": "box", "凵": "container", "厂": "cliff", "广": "shelter",
    "彳": "step", "囗": "enclosure", "彡": "hair", "攵": "strike", "夂": "winter",
    "廾": "two hands", "弋": "arrow", "尸": "flag", "儿": "legs", "几": "table",
    "亅": "hook", "乙": "fishhook", "乚": "fishhook", "卩": "seal", "已": "snake",
    "巛": "river", "癶": "footsteps", "隹": "bird", "辛": "spicy", "酉": "wine jar",
    "釆": "seeds", "禾": "grain", "爫": "claw", "⺍": "little", "⺧": "cow",
    "耒": "plough", "虍": "tiger", "罒": "net", "疋": "leg", "豕": "pig",
    "豸": "badger", "鬼": "ghost", "斤": "axe", "戈": "halberd", "殳": "weapon",
    "彐": "broom", "屮": "sprout", "寸": "inch", "幺": "thread", "糸": "thread",
    "攴": "strike", "欠": "yawn", "气": "steam", "爿": "split wood", "牙": "fang",
    "瓦": "tile", "甘": "sweet", "皿": "dish", "矛": "spear", "示": "altar",
    "缶": "can", "聿": "brush", "臼": "mortar", "舌": "tongue", "舛": "dance",
    "艮": "stop", "衣": "clothes", "西": "west", "見": "see", "角": "horn",
    "谷": "valley", "貝": "shell", "走": "run", "足": "foot", "身": "body",
    "車": "car", "辰": "dragon", "里": "village", "麦": "wheat", "黄": "yellow",
    "黒": "black", "鼻": "nose", "歯": "tooth", "亀": "turtle", "竜": "dragon",
    "五": "five", "王": "king", "羊": "sheep", "口": "mouth", "土": "soil",
    "木": "tree", "日": "sun", "月": "moon", "田": "rice field", "目": "eye",
    "人": "person", "大": "big", "小": "small", "山": "mountain", "川": "river",
    "火": "fire", "水": "water", "金": "gold", "女": "woman", "子": "child",
    "言": "say", "心": "heart", "手": "hand", "力": "power", "刀": "sword",
    "又": "again", "十": "ten", "一": "one", "二": "two", "八": "eight",
    "匕": "spoon", "夕": "evening", "工": "craft", "己": "self", "巾": "cloth",
    "干": "dry", "弓": "bow", "戸": "door", "方": "direction", "止": "stop",
    "毛": "fur", "氏": "clan", "犬": "dog", "玉": "jewel", "生": "life",
    "用": "use", "白": "white", "石": "stone", "立": "stand", "竹": "bamboo",
    "米": "rice", "羽": "feathers", "耳": "ear", "肉": "meat", "自": "oneself",
    "至": "arrive", "色": "colour", "虫": "insect", "血": "blood", "行": "go",
    "門": "gate", "雨": "rain", "青": "blue", "非": "not", "面": "face",
    "革": "leather", "音": "sound", "頁": "page", "風": "wind", "飛": "fly",
    "食": "eat", "首": "neck", "香": "fragrance", "馬": "horse", "骨": "bone",
    "高": "tall", "魚": "fish", "鳥": "bird", "鹿": "deer", "麻": "hemp",
    "斉": "even", "井": "well", "亡": "dead", "元": "origin", "免": "excuse",
    "入": "enter", "冂": "border", "凶": "evil", "刃": "blade", "勿": "not",
    "厶": "private", "及": "reach", "士": "samurai",
}


def meanings(char):
    out = []
    for group in (char.get("readingMeaning") or {}).get("groups", []):
        for m in group.get("meanings", []):
            if m.get("lang") == "en" and m["value"] not in out:
                out.append(m["value"])
    return out


def readings(char, kind):
    out = []
    for group in (char.get("readingMeaning") or {}).get("groups", []):
        for r in group.get("readings", []):
            if r["type"] == kind and r["value"] not in out:
                out.append(r["value"])
    return out


def outermost(parts, krad):
    """The parts not inside another listed part."""
    keep = []
    for p in parts:
        inside = any(p != q and p in (krad.get(q) or []) for q in parts)
        if not inside:
            keep.append(p)
    return keep


def main(kanjidic_path, krad_path, out_path):
    with open(kanjidic_path) as f:
        chars = {c["literal"]: c for c in json.load(f)["characters"]}
    with open(krad_path) as f:
        krad = json.load(f)["kanji"]

    def wanted(c):
        misc = c.get("misc") or {}
        return bool(misc.get("grade") or misc.get("frequency") or misc.get("jlptLevel"))

    learnt = [k for k, c in chars.items() if wanted(c)]
    out, parts = {}, {}
    for k in learnt:
        c = chars[k]
        misc = c.get("misc") or {}
        comps = [p for p in outermost(krad.get(k) or [], krad) if p != k]
        shown = []
        for p in comps:
            if p in STAND_INS:
                glyph, name = STAND_INS[p]
            else:
                glyph = p
                first = (meanings(chars[p])[:1] or [""])[0] if p in chars else ""
                name = PART_NAMES.get(p) or first
            parts[glyph] = [glyph, name]
            shown.append(glyph)
        m = meanings(c)
        out[k] = {
            "k": (m[:1] or [""])[0],
            "m": m[:4],
            "on": readings(c, "ja_on")[:4],
            "kun": readings(c, "ja_kun")[:5],
            "s": (misc.get("strokeCounts") or [0])[0],
            "f": misc.get("frequency") or 0,
            "g": misc.get("grade") or 0,
            "j": misc.get("jlptLevel") or 0,
            "v": readings(c, "vietnam")[:2],
            "c": shown,
        }
    with open(out_path, "w") as f:
        json.dump({"kanji": out, "parts": parts}, f, ensure_ascii=False, separators=(",", ":"), sort_keys=True)


if __name__ == "__main__":
    main(*sys.argv[1:4])
