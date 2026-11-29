# Learning Japanese

The shell can teach you Japanese through what you already look at every day:
its own menus, a word a day on the desktop and the lock screen, and
conversations with DAI.

## The interface, a step at a time

**Settings → General → Language → Learning Japanese** (`language.japanese.level`)
sets how the whole interface is written: every menu, panel, button and message.

| Level        | How it reads                                 | "Open settings"            |
| ------------ | -------------------------------------------- | -------------------------- |
| Off          | the interface language (`language.ui`)       | Open settings              |
| Rōmaji       | Japanese in romaji, as you type it with Mozc | Settei o hiraku            |
| かな         | kana only: hiragana, katakana for loanwords  | せっていをひらく           |
| 漢字(かんじ) | kanji with their reading after them          | 設定(せってい)を開(ひら)く |
| 日本語       | Japanese as it is written                    | 設定を開く                 |

The levels are made at build time from the Japanese translation
(`src/translations/ja_JP.json`, every string of the shell) by
`scripts/ja-ui-text.py`: MeCab (fugashi with unidic-lite) reads each sentence
and gives every word its reading; the romaji is the one Mozc takes (きょう →
kyou, っ doubles the next letter, particles as said: は → wa, を → o).

**Menus keep their size.** Japanese glyphs are about twice as wide as Latin
letters and romaji runs longer than English, so nothing is counted in
characters: each string has a width budget measured with the shell's own
fonts (Inter, Noto Sans CJK JP), from the English it replaces. A version
wider than its budget falls back a step:

- romaji too wide: the English stays;
- kana too wide: the kanji come back on the longest words until it fits;
- kanji with readings too wide: the readings go first on the words you see
  most often in the interface (設定, 表示…), so rare words keep theirs.

The Japanese translation itself is checked against the same budgets
(`nixbook-shell/tests/japanese.sh`); the few single words with no shorter
natural form (ストップウォッチ, バリエーション…) are listed there, checked where
they sit.

Kanji are drawn with the Japanese font: Inter has no CJK glyphs, and the
system's fallback was Noto Sans CJK **KR**, the Korean shapes of the same
characters. A fontconfig rule for the shell's process alone
(`~/.config/fontconfig/conf.d/56-nixbook-shell-japanese.conf`) puts Noto Sans
CJK JP after Inter.

Dates and times follow from the kanji level up: day and month names in
Japanese (`Translation.locale`), and a date format you haven't changed is
written the Japanese way, 11月29日(日), 2026/11/29 (Settings → General → Time:
a format of your own stays yours). At the romaji and kana levels dates keep
the system's language: a Japanese date has no kana form (日 is a kanji).

Not translated: what the shell's shell scripts say in their own
notifications (recording, live wallpapers), and names (apps, themes,
services).

From a terminal: `nixbook-shell ipc call japanese level 2`.

## Help while you read

- **Back to your language for a moment**: `Mod+Shift+J`, the **あ** button in
  the bar or the one at the bottom of Settings flips the whole interface to
  your language (Settings → General → Language → Interface Language) at
  once, dates included; again, and it's Japanese. Both are kept loaded, so
  nothing reloads. `nixbook-shell ipc call japanese peek`.
- **What a setting says**: in Settings, hovering a setting shows it at the
  bottom of the window: the Japanese, its kana, its romaji and your
  language (設定を開く · せっていをひらく · Settei o hiraku — Open settings).

## A word at a time

The **Japanese word** desktop widget (**Settings → Desktop widgets**, or the
desktop menu → Widgets) shows one word, written at your level: romaji with the
kana under it, kana with the romaji under it, kanji with real furigana above,
or kanji alone. Say what it means, press **Show**, then:

- **Again**: it comes back in 10 minutes;
- **Know it**: it comes back later each time, 1, 3, 7, 16, 35, 90 and 180 days.

New words come in the order a learner meets them: JMdict's common words in
the order they are written most (wordfreq), the ones in your own menus brought
forward, so 表示, 設定, 保存 and 通知 come early. **New words a day** (5) is under
the level setting; reviews come on top. Your progress is in
`~/.local/state/nixbook-shell/japanese-words.json`; the schedule is plain code
(`src/modules/common/functions/japanese_srs.js`), no AI.

While a level is on, the lock screen shows today's word with its meaning
(**Today's word on the lock screen**).

The deck (`assets/japanese/words.json`, 6000 words) is made at build time from
[JMdict](https://www.edrdg.org/jmdict/j_jmdict.html) (EDRDG, CC BY-SA 4.0,
through [jmdict-simplified](https://github.com/scriptin/jmdict-simplified))
and [wordfreq](https://github.com/rspeer/wordfreq).

`nixbook-shell ipc call japanese status|know|again`.

## Practise with DAI

**Practise** on the widget, `/japanese` in DAI's chat, a right click on the
bar's **あ** button or `nixbook-shell ipc call japanese practice` opens a
conversation with DAI in the left panel, a conversation partner aimed
at the Japanese people really speak, not only the textbook's. How it teaches
comes from [the research](./japanese-research):

- **You produce most of the Japanese.** Its turns are short, it answers what
  you said first and ends with an easy question; now and then it asks you to
  say something in Japanese from your language.
- **One new thing at a time**: about one new word per message, glossed in
  your language (with the Hán Việt reading for a Vietnamese speaker), often
  guessed first from two or three choices; one grammar point per session.
- **Your widget's words come back**: the word on the widget and the ones
  you're learning are used and asked for again, and the session's new words
  go into the widget at the recap (`japanese addWords`), first in its
  queue.
- **Corrections you can fix**: one or two per turn. A new mistake is
  recast (its corrected form in **bold** in a natural reply); one you've met
  before is pointed at ("せんせい**を**…？") so you fix it yourself. "Wrong",
  "correct but a friend would say…" and "with staff keep です/ます" are told
  apart. It keeps a correction you dispute when it's right.
- **Real registers**: plain Japanese with friends (contractions, ね/よ, 〜の？,
  うんうん, えー、まじで？), です/ます with staff, keigo at work, each scene
  keeping its register; anime and rough forms explained, never its default.
- **You hold the dial**: "easier", "harder", "more casual", "more polite",
  "no corrections", "correct everything", "why?", a topic or a role-play.
- **Sessions**: small talk, a task or role-play, then a recap when you say
  "recap": two or three corrections, the new words, a naturalness tip; the
  mistakes you keep making are remembered (DAI's memory, topic "Japanese
  practice") and worked on next time. It points you to captioned videos,
  shadowing and real people too.

`nixbook-shell ipc call japanese prompt` prints its instructions as they are
now.

It needs DAI (Claude Code) and online AI on (`policies.ai`). A practice
conversation reopened from the history goes on as one.
