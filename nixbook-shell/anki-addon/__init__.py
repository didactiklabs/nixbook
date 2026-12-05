"""nixbook-shell's Anki add-on: the AnkiWeb account, for the shell's Anki
settings (services/Anki.qml), as AnkiConnect actions.

Installed with AnkiConnect when anki.enable is set in Nix (hm-module.nix).
It adds three actions to AnkiConnect's server, so they answer on the same
127.0.0.1:8765 with its origin checks:

  nixbookAccount  -> {"user": the signed-in AnkiWeb account or None,
                      "syncing": bool}
  nixbookSignIn   -> opens Anki's own AnkiWeb sign-in window (the password
                     is typed there, never seen by the shell) and syncs
                     once signed in; already signed in: syncs
  nixbookSignOut  -> signs out as Anki's Preferences do
  nixbookImportPackage(path) -> a shared deck's .apkg imported as Anki's
                     current importer does it (notes, note types merged,
                     sounds and pictures; cards new, deck options kept):
                     {"added", "updated", "duplicates", "decks": new ones}.
  nixbookDeckOptions(deck) -> the deck's options preset (Anki's dict), the
                     decks sharing it, the deck's own limits, FSRS on/off
  nixbookSetDeckOptions(deck, preset, deckLimits, fsrs, ownPreset) -> changes
                     them (only the PRESET_PATHS / DECK_KEYS below; ownPreset:
                     a copy of the preset for this deck alone first), the
                     new options back. desktop-mcp's anki tool names and
                     checks them, and asks the user first.
                     AnkiConnect's importPackage uses the legacy importer,
                     which keeps a deck's saved progress and says nothing.

  nixbookJapaneseStatus -> what you know to read Japanese, from your
                     reviews: {kana: {known, learning, cards}, kanji: {...},
                     readingHelp, decks} (japanese.py)
  nixbookJapaneseSync(stories) -> the Kana words and Kanji decks made up to
                     date now; STORIES {kanji: story} fill empty Story
                     fields: {kanaWords, kanji} (new notes)

AnkiConnect's own `sync` syncs without a window.

Also (japanese.py): reading help on Japanese word cards that fades as you
learn the kana and the kanji, and those two decks made from your cards.

Also, without AnkiConnect (theme.py): Anki in the shell's colours while the
shell renders them for it, and pasted colours readable in dark mode.
"""

import sys

import aqt
from aqt import gui_hooks
from aqt.qt import QTimer


def _ankiconnect():
    """AnkiConnect's class, whatever its add-on folder is called."""
    for module in list(sys.modules.values()):
        cls = getattr(module, "AnkiConnect", None)
        if isinstance(cls, type) and hasattr(cls, "handler") and hasattr(cls, "sync"):
            return cls
    return None


def _api(func):
    # What AnkiConnect's util.api() sets: no versions, the method's name.
    func.api = True
    func.versions = ()
    return func


@_api
def nixbookAccount(self):
    mw = aqt.mw
    signed_in = bool(mw.pm.profile and mw.pm.profile.get("syncKey"))
    return {
        "user": (mw.pm.profile.get("syncUser") or "") if signed_in else None,
        "syncing": bool(mw.media_syncer.is_syncing()),
    }


@_api
def nixbookSignIn(self):
    mw = aqt.mw

    def show():
        # Anki's sync button: its sign-in window when signed out, a sync
        # when signed in; the window in front.
        mw.on_sync_button_clicked()
        mw.activateWindow()

    # After the request has answered: the window is modal.
    QTimer.singleShot(0, show)
    return True


@_api
def nixbookSignOut(self):
    mw = aqt.mw
    if mw.media_syncer.is_syncing():
        raise Exception("can't sign out while syncing")
    mw.pm.profile["syncKey"] = None
    mw.col.media.force_resync()
    return True


@_api
def nixbookImportPackage(self, path):
    import os
    from anki.collection import ImportAnkiPackageOptions, ImportAnkiPackageRequest

    path = os.path.realpath(os.path.expanduser(str(path or "")))
    if path.lower().endswith(".colpkg"):
        raise Exception("that is a whole collection (.colpkg), not a deck: it would replace yours")
    if not path.lower().endswith(".apkg"):
        raise Exception("an Anki deck package (.apkg) is needed")
    if not os.path.isfile(path):
        raise Exception("no such file")
    mw = aqt.mw
    col = mw.col
    before = {d.name for d in col.decks.all_names_and_ids()}
    out = col.import_anki_package(ImportAnkiPackageRequest(
        package_path=path,
        options=ImportAnkiPackageOptions(merge_notetypes=True, with_scheduling=False, with_deck_configs=True)))
    log = out.log
    decks = sorted({d.name for d in col.decks.all_names_and_ids()} - before, key=lambda n: (n.count("::"), n))
    # The deck list shows the new decks.
    QTimer.singleShot(0, lambda: mw.deckBrowser.refresh() if mw.state == "deckBrowser" else None)
    return {"added": len(log.new), "updated": len(log.updated), "duplicates": len(log.duplicate), "decks": decks}


# A deck's options: its preset (shared by the decks using it) and the deck's
# own limits. What may change, by path in Anki's preset dict; desktop-mcp
# (79-anki.py) names and checks them for the agents.
PRESET_PATHS = {
    "new.perDay", "rev.perDay", "new.delays", "lapse.delays", "new.ints.0", "new.ints.1", "rev.maxIvl",
    "lapse.minInt", "desiredRetention", "new.initialFactor", "rev.ease4", "rev.ivlFct", "rev.hardFactor",
    "lapse.mult", "lapse.leechFails", "lapse.leechAction", "new.bury", "rev.bury", "buryInterdayLearning",
    "newMix", "maxTaken", "timer", "autoplay", "replayq",
}
DECK_KEYS = {"newLimit", "reviewLimit", "desiredRetention"}


def deck_options(col, deck):
    """{deck, preset: Anki's preset dict, deckLimits, sharedWith: the other
    decks on that preset, fsrs: the collection's FSRS switch}."""
    did = col.decks.id_for_name(deck)
    if not did:
        raise Exception(f"no deck {deck!r}")
    d = col.decks.get(did)
    if d.get("dyn"):
        raise Exception(f"{deck!r} is a filtered deck: it has no options preset")
    conf = col.decks.config_dict_for_deck_id(did)
    shared = sorted(col.decks.name(i) for i in col.decks.decks_using_config(conf) if i != did)
    return {"deck": col.decks.name(did), "preset": conf, "sharedWith": shared,
            "deckLimits": {k: d.get(k) for k in sorted(DECK_KEYS)}, "fsrs": bool(col.get_config("fsrs", False))}


def _set_path(conf, path, value):
    parts = path.split(".")
    node = conf
    for part in parts[:-1]:
        node = node[part]
    last = parts[-1]
    if isinstance(node, list):
        node[int(last)] = value
    else:
        node[last] = value


@_api
def nixbookDeckOptions(self, deck):
    return deck_options(aqt.mw.col, str(deck or ""))


@_api
def nixbookSetDeckOptions(self, deck, preset=None, deckLimits=None, fsrs=None, ownPreset=False):
    """Changes PRESET (path -> value, PRESET_PATHS only) on the deck's
    preset, or on a copy for this deck alone first when OWNPRESET; the deck's
    own DECKLIMITS; FSRS for the whole collection. The new options back."""
    col = aqt.mw.col
    deck = str(deck or "")
    before = deck_options(col, deck)
    preset, deckLimits = dict(preset or {}), dict(deckLimits or {})
    bad = sorted(set(preset) - PRESET_PATHS) + sorted(set(deckLimits) - DECK_KEYS)
    if bad:
        raise Exception("not an option this can change: " + ", ".join(bad))
    did = col.decks.id_for_name(deck)
    if preset:
        conf = before["preset"]
        if ownPreset and before["sharedWith"]:
            new_id = col.decks.add_config_returning_id(before["deck"], clone_from=conf)
            d = col.decks.get(did)
            col.decks.set_config_id_for_deck_dict(d, new_id)
            col.decks.save(d)
            conf = col.decks.config_dict_for_deck_id(did)
        for path, value in preset.items():
            _set_path(conf, path, value)
        col.decks.update_config(conf)
    if deckLimits:
        d = col.decks.get(did)
        for key, value in deckLimits.items():
            d[key] = value
        col.decks.save(d)
    if fsrs is not None:
        col.set_config("fsrs", bool(fsrs))
    # The deck list and the review counts with the new limits.
    QTimer.singleShot(0, lambda: aqt.mw.reset())
    return deck_options(col, deck)


@_api
def nixbookJapaneseStatus(self):
    from . import japanese

    return japanese.status(aqt.mw.col)


@_api
def nixbookJapaneseSync(self, stories=None):
    from . import japanese

    report = japanese.sync(aqt.mw.col, stories if isinstance(stories, dict) else None)
    japanese.cache.drop()
    _refresh_decks()
    return report


def _refresh_decks():
    QTimer.singleShot(0, lambda: aqt.mw.deckBrowser.refresh() if aqt.mw.state == "deckBrowser" else None)


def _japanese_sync(*_):
    """The made decks up to date, quietly (at the profile's opening, after a
    review session)."""
    try:
        from . import japanese

        if aqt.mw is None or aqt.mw.col is None:
            return
        report = japanese.sync(aqt.mw.col)
        japanese.cache.drop()
        if report.get("kanaWords") or report.get("kanji"):
            _refresh_decks()
    except Exception as error:  # never in the way of studying
        print(f"nixbook-shell: Japanese decks not made: {error}", file=sys.stderr)


def _install_japanese():
    from . import japanese

    gui_hooks.card_will_show.append(lambda text, card, kind: japanese.card_will_show(text, card, kind, aqt.mw.col))
    gui_hooks.reviewer_did_answer_card.append(japanese.cache.answered)
    gui_hooks.profile_did_open.append(lambda: QTimer.singleShot(1500, _japanese_sync))
    gui_hooks.reviewer_will_end.append(_japanese_sync)


def _install():
    cls = _ankiconnect()
    if cls is None or getattr(cls, "nixbookAccount", None) is not None:
        return
    for func in (nixbookAccount, nixbookSignIn, nixbookSignOut, nixbookImportPackage, nixbookDeckOptions,
                 nixbookSetDeckOptions, nixbookJapaneseStatus, nixbookJapaneseSync):
        setattr(cls, func.__name__, func)


# AnkiConnect may load after this add-on: again once the window is up.
_install()
gui_hooks.main_window_did_init.append(_install)
gui_hooks.profile_did_open.append(_install)

try:
    _install_japanese()
except Exception as error:  # never keep Anki from starting
    print(f"nixbook-shell: no reading help: {error}", file=sys.stderr)

try:
    from . import theme

    theme.install()
except Exception as error:  # never keep Anki from starting
    print(f"nixbook-shell: Anki's colours left as they are: {error}", file=sys.stderr)
