# Anki

Flashcards for anything you learn, in [Anki](https://apps.ankiweb.net/): its
own scheduler (FSRS), its phone apps and AnkiWeb sync. The shell shows
today's cards on the desktop, opens Anki to study them and puts one on the
lock screen; [learning Japanese](./japanese) uses it for the kana and DAI's
words.

## Turning it on

**Settings → Apps & accounts → Anki → Use Anki** (`anki.enable`). Set in Nix,
it also installs Anki with its
[AnkiConnect](https://git.sr.ht/~foosoft/anki-connect) add-on:

```nix
customHomeManagerModules.nixbookShellConfig.settings.anki.enable = true;
```

Turned on from the menu only, the shell uses the Anki you have, with
AnkiConnect added from Anki's add-on manager (Tools → Add-ons → Get Add-ons,
code `2055492159`).

The shell talks to AnkiConnect on `127.0.0.1:8765`, which answers only while
Anki is open: to programs on this computer and to pages of
`http://localhost`; a page from any other site gets a 403. Nothing is asked
of Anki while the switch is off.

| Setting                   | Key               | Default           |
| ------------------------- | ----------------- | ----------------- |
| Use Anki                  | `anki.enable`     | off               |
| Deck to study             | `anki.deck`       | empty: every deck |
| A card on the lock screen | `anki.lockScreen` | on                |

## The Anki widget

The **Anki** desktop widget (**Settings → Desktop widgets**, or the desktop
menu → Widgets) shows today's cards of the deck to study (with its subdecks)
as Anki counts them: new, learning, due. **Study** opens Anki's review of
that deck, starting Anki first when it is closed (its first start asks for a
language and a profile). While you are [learning Japanese](./japanese) it
also has **Add the kana** (until that deck exists) and **Practise** with DAI.

## On the lock screen

**A card on the lock screen** shows one of the cards you studied in the last
two weeks (another each hour), front and back; nothing to press. The last
cards read are kept, so it works with Anki closed.

`nixbook-shell ipc call japanese study` opens the review from a terminal or a
key binding.
