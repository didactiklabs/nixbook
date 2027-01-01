# Learning Japanese

The shell can teach you Japanese through what you already look at every day:
its own menus, [Anki](./anki) flashcards (starting with the kana), and
conversations with DAI.

## The interface in Japanese, with how to read it

**Settings → General → Language → Interface in Japanese**
(`language.japanese.enable`) puts the whole interface in Japanese, every
menu, panel, button and message, in place of the interface language
(`language.ui`, which a peek shows). With **Romaji under the Japanese**
(`language.japanese.romaji`, on by default) any Japanese on screen has how to
read it in small romaji, as you type it with Mozc:

```
設定を開く
Settei o hiraku
```

Where it goes, decided per text once it is laid out (`StyledText.qml`,
`Translation.fitReading`):

- **under** it, where its container grows with it or has room for the line:
  settings, menus, panels, notifications, the Settings sidebar; cards and
  buttons with a set height grow to fit it (`Translation.roomFor`: the
  battery and resources cards, buttons, dropdowns);
- **beside** it, in small type right after the text, where it would stick out
  of a box that keeps its height (a chip, a tab: 24時間 24 jikan);
- **on hover**, in a strip that can't take a second line (the bar, the dock):
  pointing at the text shows its romaji at once in a small pill over it,
  fitted to the text; nothing in the strip moves.

Nothing is cut or shrunk, and with the switch off (or a text without
Japanese) nothing is added: the interface is the same pixel for pixel.

The shell's own strings get their readings at build time from the Japanese
translation (`src/translations/ja_JP.json`) through `scripts/ja-ui-text.py`,
into `ja_JP@reading.json`. Japanese it didn't write (songs, window titles,
dates, a filled-in name) is read while it runs by `nixbook-ja-reading` (the
same script, `serve`; MeCab and its dictionary, ~320 MB), installed when
`language.japanese.enable` is set in Nix, or by adding
`programs.nixbook-shell.package.passthru.jaReading` to `home.packages` (as
totoro does, the switch staying in the menu); each text is read once and
kept. Without it, only the shell's own strings have readings. In both: MeCab (fugashi with
unidic-lite) reads each sentence and gives every word its reading; the romaji
is the one Mozc takes (きょう → kyou, っ doubles the next letter, particles as
said: は → wa, を → o; ・ → ·; dates by rule, 11月30日(月) →
11-gatsu 30-nichi (getsu)). Names are MeCab's best guess (米津玄師 is read
"Yonetsu genshi", not Yonezu Kenshi).

**Menus keep their size.** Japanese glyphs are about twice as wide as Latin
letters, so each Japanese string is checked against a width budget measured
with the shell's own fonts (Inter, Noto Sans CJK JP) from the English it
replaces (`nixbook-shell/tests/japanese.sh`); the few single words with no
shorter natural form (ストップウォッチ, バリエーション…) are listed there,
checked where they sit.

Kanji are drawn with the Japanese font: Inter has no CJK glyphs, and the
system's fallback was Noto Sans CJK **KR**, the Korean shapes of the same
characters. A fontconfig rule for the shell's process alone
(`~/.config/fontconfig/conf.d/56-nixbook-shell-japanese.conf`) puts Noto Sans
CJK JP after Inter.

Dates and times are Japanese too: day and month names (`Translation.locale`),
and a date format you haven't changed is written the Japanese way,
11月29日(日), 2026/11/29 (Settings → General → Time: a format of your own
stays yours).

Not translated: what the shell's shell scripts say in their own
notifications (recording, live wallpapers), and names (apps, themes,
services).

From a terminal: `nixbook-shell ipc call japanese set on|off|toggle`.

The five reading levels of 2026-11-29 (romaji, kana, kanji with readings,
Japanese) were replaced by this switch: a config that had a level on gets the
interface in Japanese.

## Help while you read

- **Back to your language for a moment**: `Mod+Shift+J`, the **あ** button in
  the bar or the one at the bottom of Settings flips the whole interface to
  your language (Settings → General → Language → Interface Language) at
  once, dates included; again, and it's Japanese. Both are kept loaded, so
  nothing reloads. `nixbook-shell ipc call japanese peek`.
- **What a setting says**: in Settings, hovering a setting shows it at the
  bottom of the window: the Japanese, its romaji and your language
  (設定を開く · Settei o hiraku — Open settings).

## Flashcards in Anki

The flashcards are [Anki](./anki)'s. With Anki turned on, **Anki deck for
Japanese** (`language.japanese.ankiDeck`, `Japanese`; under Interface in
Japanese) is where Japanese is learnt: the kana deck and DAI's new words go
into it, and DAI's practice uses its cards. All of it shows only while
**Interface in Japanese** is on: otherwise Anki is about whatever you learn,
with no Japanese buttons.

### Starting with the kana

Not reading kana yet: press **Add the kana deck to Anki** under Interface in
Japanese
(or `nixbook-shell ipc call japanese addKana`). It makes
`Japanese::Kana::1 Hiragana` and `Japanese::Kana::2 Katakana`, 211 cards
(the kana alone in front, its sound in romaji behind, a note for を, ぢ, づ, っ
and ー), in the order they are taught: hiragana row by row (あいうえお,
かきくけこ…), the voiced ones, the combinations (きゃ…), then katakana the same
way. Anki shows new cards in the order they were added, 20 a day by default
(its deck options). Pressing it again adds nothing twice.

`nixbook-shell ipc call japanese status|addKana`.

### Decks with audio

The built-in kana deck has no sound. Under **Interface in Japanese** (with
Anki on), **Add** puts one of the decks most recommended in 2026 in your
collection:

- **Kana with audio**: [Japanese Kana (Hiragana, Katakana, Mnemonics, 2x
  Audio, Stroke)](https://ankiweb.net/shared/info/1133476087): each kana
  with a male and a female voice, Tofugu's mnemonics and the stroke order.
  It is only on AnkiWeb, whose terms allow nothing but a browser and Anki's
  own apps: **Add** opens its page in the browser, you press **Download**
  there, and the shell imports the file when it lands in Downloads (within
  20 minutes).
- **First words**: [Kaishi 1.5k](https://ankiweb.net/shared/info/1196762551)
  (also on GitHub): the 1,500 most useful words, each with its audio, an
  example sentence with audio and its pitch accent; kept up to date. About
  ten new words a day takes five months. Then Core 2k/6k for more. **Add**
  downloads its author's latest GitHub release (about 110 MB) and imports
  it in one click.

- **Numbers**: [Japanese numbers, counters, time, age, days and more +
  AUDIO](https://ankiweb.net/shared/info/1074716649), the best rated
  numbers deck on AnkiWeb and kept up to date (2026-11): numbers up to a
  trillion, the common counters (people 人, things つ, flat things 枚, small
  things 個…), time, minutes, days of the month, dates, years and ages, 605
  notes with native audio. You type the answers, in hiragana by default
  (its description says how to type romaji instead). On AnkiWeb only, like
  the kana deck: **Add** opens its page.

Any other shared deck: [Importing a shared deck](./anki#importing-a-shared-deck).
`nixbook-shell ipc call anki addDeck kaishi|kanaAudio|numbers`, `anki offers`.

Kaishi is words only: grammar comes from elsewhere (and DAI's practice).

## Learning to read

Kaishi's cards, and DAI's, show the word in kanji: unreadable before you
know the kana. The shell's Anki add-on makes them readable from the first
day, and takes the help away as you learn, from what your own reviews say
(how it was chosen: [the research](./japanese-research#learning-to-read-kana-and-kanji)).
It only works in Anki on the computer (the add-on), not on a phone.

**What you know.** A kana counts as known once its card in a kana deck (the
Tofugu deck above, the built-in one, any deck with `hiragana`/`katakana` or
`Kana` fields) is due again in 3 days or more; a kanji once its card in the
Kanji deck below is due in 7 days or more. `nixbook-shell ipc call japanese
status` and AnkiConnect's `nixbookJapaneseStatus` list them.

**Reading help** (`language.japanese.readingHelp`, on; Settings > General >
Language > Reading help on Anki cards). On Kaishi's and DAI's word cards:

| On the card              | You don't know it yet                                                                               | Once you know it |
| ------------------------ | --------------------------------------------------------------------------------------------------- | ---------------- |
| A kana                   | its romaji over it (ruby): <ruby>み<rt>mi</rt></ruby>                                               | the kana alone   |
| A kanji word             | its reading over it, in kana when you know those kana, else in romaji: <ruby>休<rt>yasu</rt></ruby> | the kanji alone  |
| The particles は, へ, を | over them wa, e, o (how they're said), not ha, he, wo                                               | the kana alone   |

The question shows the word and its sentence that way (their readings from
the note's furigana); the answer keeps the furigana and turns a reading
into romaji while its kana aren't known. With no kana deck at all, nothing
changes (someone who reads Japanese already).

**Decks made from your cards** (`language.japanese.practiceDecks`, on;
Settings > General > Language > Kana words and Kanji decks from my cards),
under your Japanese deck, made when Anki opens, after each review session
and after DAI's recap:

- `Japanese::Kana words` (10 new a day): real words from your Kaishi and
  DAI cards written only with kana you know (their reading: 家 is いえ),
  with their audio, kana alone in front, romaji, meaning and the word in
  kanji behind. Reading whole words, not isolated kana, as soon as you can;
  a word with a lookalike (シ/ツ, ソ/ン, ぬ/め, わ/れ/ね, る/ろ) says how to
  tell them apart.
- `Japanese::Kanji` (5 new a day): one card per kanji of the words you've
  started, after the word (vocabulary first: you meet a kanji in a word you
  know). The kanji in front; behind, its keyword, other meanings, its parts
  and what they picture (休 = 亻 person + 木 tree), a story, your words with
  it, each saying how the kanji sounds in it: its part of the reading in
  bold and which reading that is (日本語 **に**ほんご: "日 here is に (ni):
  its on reading ニチ, shortened"; voiced as in 仕事 し**ごと**, doubled as in
  学校 **がっ**こう; a whole-word reading like 今日 きょう said to be one),
  the kanji alone first when you have it; the first of them with audio
  (Kaishi's recording or the DAI card's) plays on the back. Then its
  readings in plain words (on: from Chinese, mostly in words of several
  kanji; kun: Japanese, alone or with kana after it, やす(む)), the
  Hán Việt reading when your interface is in Vietnamese, the stroke count.
  The story is DAI's (each recap word comes with one per kanji) or yours:
  edit it in Anki, it's never replaced. Data: KANJIDIC2 and KRADFILE
  ([EDRDG](https://www.edrdg.org/), CC BY-SA 4.0).

At most 30 new cards wait in each; more are made as you study them. Turn
the switch off and nothing more is made (what's there stays, yours to keep
or delete). AnkiConnect's `nixbookJapaneseSync` makes them at once.

The kana deck's own pace matters most: the research gives one to two weeks
for the hiragana, about 10 new kana a day, but Anki's Default preset gives
a shared deck like the Tofugu one 3 (80 days for its 244 cards). Raise it in
its options (**This deck** tab), or ask DAI ("set my kana deck to 10 new
cards a day").

## Practise with DAI

**Practise** on the Anki widget (while the interface is in Japanese), `/japanese` in DAI's chat, a right click on the
bar's **あ** button or `nixbook-shell ipc call japanese practice` opens a
conversation with DAI in the chat window, a conversation partner aimed
at the Japanese people really speak, not only the textbook's. How it teaches
comes from [the research](./japanese-research):

The interface being in Japanese doesn't make DAI talk Japanese: outside the
practice it answers in your own interface language (**language.ui**, the
system's when it is `auto`) unless you write to it in Japanese or ask for
it, and the practice opens with "Let's practise Japanese." in your language
(said in Japanese, DAI used to answer in nothing but Japanese, too hard to
learn from), then pitches its Japanese at your level with explanations in
your language.

- **You produce most of the Japanese.** Its turns are short, it answers what
  you said first and ends with an easy question; now and then it asks you to
  say something in Japanese from your language.
- **One new thing at a time**: about one new word per message, glossed in
  your language (with the Hán Việt reading for a Vietnamese speaker), often
  guessed first from two or three choices; one grammar point per session.
- **Your Anki cards come back**: the cards you've studied in the last two
  weeks (the weakest first) are used and asked for again, and the session's
  new words go into `Japanese::DAI practice` in Anki at the recap
  (`japanese addWords "旅行|りょこう|trip; …"`; kept until Anki is open).
  A deck the shell makes (that one, `Japanese` above it, the kana deck)
  gets its own limit of 20 new cards a day (the deck options' **This
  deck** tab): a new deck takes Anki's Default preset, and with that at 0
  new cards a day it would look empty.

### The practice cards

Each word of a recap becomes a card like Kaishi's: the word as it is
written (kanji when it has them) on the front with its example sentence;
on the back the word with furigana, its romaji, its pitch accent drawn
out, the meaning, audio, a picture, the sentence with furigana, romaji and
meaning and its audio, a mnemonic and what each kanji means. DAI writes the
meaning, mnemonic, kanji, sentence and emoji; the rest is made on the
computer by `nixbook-anki-words`, with nothing sent anywhere. It comes
with learning Japanese set in Nix (or `home.packages`, as on totoro):
VOICEVOX and its voices are about 2.4 GB. Without it, the cards hold DAI's
text only.

Nothing on a card may teach wrong Japanese, so what can't be checked is
left out rather than guessed:

|            | Where it comes from                                              | Checked                                                                                                                                                                                                 |
| ---------- | ---------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Reading    | Kaishi's when Kaishi has the word, else DAI's                    | DAI's must be the dictionary's (MeCab, UniDic); if not, the card is tagged `nixbook-check-reading` and gets no audio                                                                                    |
| Word audio | Kaishi's recording, else VOICEVOX (voice No.7, newsreader style) | what VOICEVOX says must be that reading, and its accent UniDic's first one (else no audio); a conjugated form or an expression of several words keeps VOICEVOX's accent and says **accent not checked** |
| Sentence   | DAI's, else Kaishi's with its recording                          | its furigana and romaji from MeCab; its audio must say what MeCab reads                                                                                                                                 |
| Picture    | Kaishi's illustration, else DAI's emoji                          | —                                                                                                                                                                                                       |

Measured on Kaishi's 1,500 words against their curated readings and pitch
accents: VOICEVOX misreads 2.4 % of words from their kanji (all caught by
the reading check) and gives the wrong accent for 3.7 % of the rest; with
its accent agreeing with UniDic's it is right 98.2 % of the time, nearly
all the others an accent Japanese also says (考える ⁽³⁾ or ⁽⁴⁾).
VOICEVOX's voices ask to be credited: each card says `VOICEVOX:No.7`.

- **Written for what you can read**, from what your Anki says you know
  ([Learning to read](#learning-to-read)):
  - not all the basic hiragana yet: **romaji first**, each line in romaji
    (what you read and answer in), the same line in Japanese under it to
    get used to it; you never have to write kana;
  - hiragana known: kana, a katakana word with its romaji the first time,
    a kanji word in kana with its kanji in brackets (たいへん(大変)) unless
    you know its kanji, romaji under each line until you say "no romaji";
  - all the kana known: the kanji you know as kanji, the others in kana with
    the kanji in brackets the first time, romaji under a line with kanji
    you don't know yet.
    Without Anki's add-on (or Anki never opened), as the interface is: each
    line's romaji under it while **Romaji under the Japanese** is on (with it
    off, kana readings in brackets after the kanji you haven't met).
- **Where you are**: it starts as a beginner and moves up a step when you
  handle it easily or say "harder", down when you struggle or say "easier".
- **A kana warm-up**: while you're learning kana in Anki, each session starts
  with three to five of the kana you know, or a real word made of them, to
  read aloud, the lookalikes you mix up side by side.
- **Grammar, taught**: one point a session on a beginner's path (X は Y です,
  の, questions, verbs in 〜ます, に/で, adjectives, あります/います, 〜たい,
  the て-form, plain and casual forms, 〜から/けど, 〜ない…), two or three lines
  in your language with two examples, then a task that needs it. Say
  "grammar" (what we just used), "grammar X" or "next grammar". The points
  you've met and keep missing are remembered (topic "Japanese practice") and
  revised.
- **Pictures**: now and then it draws a kanji large with its parts
  labelled, a lookalike pair side by side or a role-play's scene, shown in
  the chat ([Pictures in the chat](./desktop-agents#pictures-in-the-chat)).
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
- **Lessons with an end**: each practice is one numbered lesson of about
  fifteen minutes, so it's easy to start and to stop:
  1. the opening: "Lesson 4: the past in です/ます", its three steps;
  2. a warm-up (kana to read, or two of your Anki words);
  3. the lesson's grammar point, then a task or role-play that needs it;
  4. the recap (two or three corrections, the new words, one tip), the cards
     added to Anki, and a close: "✓ Lesson 4 done.", what the next one is
     about, and nothing more asked. Say "continue" (or "next lesson") to go
     on; "recap" or "end" finishes early. The lessons done, the mistakes you
     keep making and the next point are kept in DAI's memory (topic
     "Japanese practice"), so the next lesson picks up from there. It points
     you to captioned videos, shadowing and real people too.

### Grammar cards

At each recap DAI also puts the lesson's grammar into
`Japanese::Grammar` (2 new cards a day), one to three cards:

- **Fix it**: a sentence you wrote during the lesson, mistake included
  (先生を会います。), to correct; behind, the right sentence
  (先生に会います。) and the rule in one line ("the person you meet takes
  に").
- **Fill the gap**: a new short sentence using the lesson's point with the
  form taken out (映画を＿＿。, hint "見る, past, polite"); behind, the
  whole sentence with that form in bold.

Behind, also the sentence's furigana, romaji, meaning and audio, made and
checked by `nixbook-anki-words` like the word cards' (without it: DAI's
text only). Each card is tagged `grammar::<point>`, so a point's cards can
be found in Anki's browser, and the reading help works on them too.
`nixbook-shell ipc call japanese addGrammar JSON`.

`nixbook-shell ipc call japanese prompt` prints its instructions as they are
now.

It needs DAI (Claude Code) and online AI on (`policies.ai`). A practice
conversation reopened from the history goes on as one.
