# Anki

Flashcards for anything you learn (languages, medicine, code, music
theory…), with [Anki](https://apps.ankiweb.net/)'s own scheduler, right in
the shell: **no Anki app needed**. Sign in to AnkiWeb and the shell has the
same cards and progress as Anki on your phone and ankiweb.net.
[Learning Japanese](./japanese) uses it for the kana and DAI's words.

## Turning it on

**Settings → Apps & accounts → Anki → Use Anki** (`anki.enable`), or in Nix:

```nix
customHomeManagerModules.nixbookShellConfig.settings.anki.enable = true;
```

| Setting                   | Key               | Default           |
| ------------------------- | ----------------- | ----------------- |
| Use Anki                  | `anki.enable`     | off               |
| Deck to study             | `anki.deck`       | empty: every deck |
| A card on the lock screen | `anki.lockScreen` | on                |
| Sync server               | `anki.server`     | empty: AnkiWeb    |

## Your AnkiWeb account

In the same section, sign in with your AnkiWeb email and password (a free
account at ankiweb.net). The first sync downloads your collection (or, with
cards here and none on AnkiWeb, uploads them). After that the shell syncs
when a review opens and closes, after cards are added, and every 30 minutes;
**Sync now** and **Sign out** (a second click confirms) are there, and the
widget has a sync button. Pictures and sounds sync too.

Your password goes to AnkiWeb once, to sign in; it isn't kept. What AnkiWeb
gives back, its sync key, is kept in the keyring (`secret-tool`, service
`nixbook-anki`), and the account name in
`~/.local/state/nixbook-shell/anki-account.json`.

When both sides changed in a way that can't be merged (Anki asks the same),
the shell asks which to keep: **Keep AnkiWeb's cards** or **Keep the cards
here**.

**Sync server**: a self-hosted server (Anki's `anki-sync-server`) instead of
AnkiWeb, used at the next sign-in.

## Importing a shared deck

Decks other people made (on [AnkiWeb's shared decks](https://ankiweb.net/shared/decks)
or GitHub) come as an `.apkg` file. Download it in the browser, then
**Settings → Apps & accounts → Anki → Import a deck (.apkg)…** and pick it
(or `nixbook-shell ipc call anki importDeck ~/Downloads/deck.apkg`). Its
notes, sounds and pictures come in, its cards as **new** (the author's
progress is left out), its deck options kept; importing it again adds
nothing twice. Signed in, it then syncs to AnkiWeb. A whole collection
(`.colpkg`) is refused: it would replace yours.

## The Anki widget

The **Anki** desktop widget (**Settings → Desktop widgets**, or the desktop
menu → Widgets) shows today's cards of the deck to study, with its
subdecks, as Anki counts them: new, learning, due. **Study** opens the
review window.

## Reviewing

The review window works like Anki's: the card as Anki renders it (pictures
from the synced media), **Show answer**, then **Again**, **Hard**, **Good**,
**Easy** with the next interval of each. A card's sound plays by itself and
again with its ♪. Without a deck to study chosen, it starts on the deck list
with each deck's counts.

| Key               | Action                            |
| ----------------- | --------------------------------- |
| `Space` / `Enter` | Show the answer; once shown: Good |
| `1` `2` `3` `4`   | Again, Hard, Good, Easy           |
| Numpad `1`–`4`    | The same, Num Lock on or off      |
| `Ctrl+Z`          | Undo the last answer              |
| `Esc`             | Close (syncs when signed in)      |

On AZERTY, the digit-row keys without Shift (`&` `é` `"` `'`) work too.

## On the lock screen

**A card on the lock screen** shows one of the cards you studied in the last
two weeks (another each hour), front and back; nothing to press.

## What a card shows

The lock screen and DAI read a card's fields as text, whatever the deck is
about: HTML and sounds left out, a cloze note's deletions hidden on the
front (`[…]`, or its hint) and listed on the back, brackets kept as written
(`array[i]`) except Anki's furigana (`漢字[かんじ]` → `漢字(かんじ)`). The review
window shows the card as Anki renders it, without the note type's
stylesheet (colours follow the theme); a short card (a kana, a word) is
drawn large.

## How it works

`nixbook-anki` (`scripts/anki-client.py`) is Anki's own library, its Rust
core and scheduler without the desktop app's window (about 40 MB), on the
shell's PATH. The collection is `~/.local/share/nixbook-shell/anki/`
(`collection.anki2`, `collection.media/`), the shell's own: it doesn't touch
an Anki desktop app's collection, and both can sync with the same AnkiWeb
account. The client starts when the shell needs it and leaves after ten idle
minutes.

`nixbook-shell ipc call anki review|close|sync|status|importDeck PATH`;
`nixbook-shell ipc call japanese addKana` adds the kana deck.
