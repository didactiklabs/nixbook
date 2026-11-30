# Anki

Flashcards for anything you learn (languages, medicine, code, music
theory…), in [Anki](https://apps.ankiweb.net/): its
own scheduler (FSRS), its phone apps and AnkiWeb sync. The shell shows
today's cards on the desktop, opens Anki to study them and puts one on the
lock screen, and hands it decks other people shared;
[learning Japanese](./japanese) uses it for the kana, decks with audio and
DAI's words.

## Turning it on

**Settings → Apps & accounts → Anki → Use Anki** (`anki.enable`), or in Nix:

```nix
customHomeManagerModules.nixbookShellConfig.settings.anki.enable = true;
```

Anki comes with `desktopApps`, already with its
[AnkiConnect](https://git.sr.ht/~foosoft/anki-connect) add-on and the
shell's own, so the switch alone is enough there. Without `desktopApps`,
setting `anki.enable` in Nix installs that Anki
(`programs.nixbook-shell.anki.installApp`); turned on from the menu only,
the shell uses the Anki you have, with AnkiConnect added from Anki's add-on
manager (Tools → Add-ons → Get Add-ons, code `2055492159`).

The shell talks to AnkiConnect on `127.0.0.1:8765`, which answers only while
Anki is open: to programs on this computer and to pages of
`http://localhost`; a page from any other site gets a 403. Nothing is asked
of Anki while the switch is off.

| Setting                   | Key               | Default           |
| ------------------------- | ----------------- | ----------------- |
| Use Anki                  | `anki.enable`     | off               |
| Deck to study             | `anki.deck`       | empty: every deck |
| A card on the lock screen | `anki.lockScreen` | on                |

## Your AnkiWeb account

To have the same cards on Anki's phone apps and ankiweb.net, sign in to
AnkiWeb: **Settings → Apps & accounts → Anki → Sign in to AnkiWeb** opens
Anki's own sign-in window (your email and password go to Anki, never through
the shell), then syncs. The section then says who is signed in, with **Sync
now** and **Sign out** (a second click confirms); the widget has a sync
button. Anki also syncs by itself when it opens and closes.

This comes from the shell's own small Anki add-on (`anki-addon/`), installed
next to AnkiConnect when `anki.enable` is set in Nix. With an Anki you
installed yourself, sign in from Anki (Tools → Preferences → Syncing);
**Sync now** works there too. Anki is one of the apps AnkiWeb's terms allow,
so this is the way to sync.

## Importing a shared deck

Decks other people made (on [AnkiWeb's shared decks](https://ankiweb.net/shared/decks)
or GitHub) come as an `.apkg` file. Download it in the browser, then
**Settings → Apps & accounts → Anki → Import a deck (.apkg)…** and pick it
(or `nixbook-shell ipc call anki importDeck ~/Downloads/deck.apkg`). Anki
(opened first when closed) imports it with its current importer, through the
shell's add-on: notes, sounds and pictures, the cards **new** (the author's
progress left out), the deck options kept; importing it again adds nothing
twice. A whole collection (`.colpkg`) is refused: it would replace yours.
Without the shell's add-on, AnkiConnect's own import is used.

## Agents

DAI and other agents reach your cards through desktop-mcp's `anki` tool
(the reading, also with Anki closed: from its saved collection, said so): the decks and today's counts, a search in Anki's own
syntax, how the studying goes (reviews per day, streak, pass rate, new,
young and mature cards), the cards you fail most, and adding, fixing,
tagging, suspending or moving cards (cards an agent adds are tagged
`from-agent`). Deleting is asked to you first, in a notification. The
schedule stays Anki's: no tool sets when a card comes back. DAI's
[Japanese practice](./japanese#practise-with-dai) uses it to see your weak
cards and how you're doing. Adding, changing or deleting needs Anki open.

## What a card shows

The lock screen and DAI read a card's fields as text, whatever the deck is
about: HTML and sounds left out, a cloze note's deletions hidden on the
front (`[…]`, or its hint) and listed on the back, brackets kept as written
(`array[i]`) except Anki's furigana (`漢字[かんじ]` → `漢字(かんじ)`). A card
with only a picture on its front isn't shown.

## The Anki widget

The **Anki** desktop widget (**Settings → Desktop widgets**, or the desktop
menu → Widgets) shows today's cards of the deck to study (with its subdecks)
as Anki counts them: new, learning, due; under them, the last 12 weeks of
reviews (a column a week, today at the bottom right) and your **streak**
(days in a row with reviews; today not studied yet doesn't break it).
**Study** opens Anki's review of that deck, starting Anki first when it is
closed (its first start asks for a language and a profile). While you are
[learning Japanese](./japanese) it also has **Practise** with DAI (the
kana deck and the decks with audio are added from Settings → General →
Language).

The counts and the heatmap don't need Anki open: with Anki closed they come
from your collection as Anki last saved it. `nixbook-anki-read` makes a
read-only copy of it (SQLite's backup, so a consistent one) in
`$XDG_RUNTIME_DIR/nixbook-anki/`, again only when the collection changed,
and reads it with Anki's own library: your file is never opened for
writing. Anything that changes cards needs Anki open.

## Studying reminder

**Settings → AI assistant → On its own → Remind me to study Anki** (on by
default, with Anki turned on): in the evening (19:00 to 23:00), once a day,
when cards are due and nothing was studied today, DAI says so in its bubble
(with your streak when it's at stake) and offers to open Anki. The numbers
are Anki's, no model writes it, and it goes through DAI's usual gates: not
while you're busy (Do Not Disturb, a meeting, a full-screen window), not in
quiet hours, within its daily budget. "Don't tell me this" mutes it.

DAI's weekly report (Usage habits) ends with your week in Anki: reviews,
days studied, the streak and how many passed.

## On the lock screen

**A card on the lock screen** shows one of the cards you studied in the last
two weeks (another each hour), front and back; nothing to press. The last
cards read are kept, so it works with Anki closed.

From a terminal or a key binding:
`nixbook-shell ipc call anki review|sync|status|importDeck PATH|addDeck ID|offers`;
`anki review` opens Anki's review.
