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
                     AnkiConnect's importPackage uses the legacy importer,
                     which keeps a deck's saved progress and says nothing.

AnkiConnect's own `sync` syncs without a window.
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


def _install():
    cls = _ankiconnect()
    if cls is None or getattr(cls, "nixbookAccount", None) is not None:
        return
    for func in (nixbookAccount, nixbookSignIn, nixbookSignOut, nixbookImportPackage):
        setattr(cls, func.__name__, func)


# AnkiConnect may load after this add-on: again once the window is up.
_install()
gui_hooks.main_window_did_init.append(_install)
gui_hooks.profile_did_open.append(_install)
