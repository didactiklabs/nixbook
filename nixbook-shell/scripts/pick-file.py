"""nixbook-pick-file: the shell's open file dialog, as the desktop's own.

Asks the desktop portal (org.freedesktop.portal.FileChooser), so the window
is the one the other apps get: the file manager's (Dux Files) on nixbook,
GTK's elsewhere. Without a portal, kdialog's. Arguments and output are
kdialog's for what the shell needs:

  nixbook-pick-file [--title TITLE] --getopenfilename [START [FILTER]]

FILTER: MIME types ("image/png image/webp") or patterns with a label, either
"*.zip | Preset ZIP" or "Audio (*.mp3 *.ogg)". Prints the file's path; exit 1
when the dialog was cancelled.
"""

import os
import re
import sys

import gi

gi.require_version("Gio", "2.0")
from gi.repository import Gio, GLib  # noqa: E402


def parse_args(argv):
    title, positional, rest = "", [], list(argv)
    while rest:
        arg = rest.pop(0)
        if arg == "--title" and rest:
            title = rest.pop(0)
        elif not arg.startswith("--"):
            positional.append(arg)
        elif arg != "--getopenfilename":
            sys.exit(__doc__)
    start = os.path.abspath(os.path.expanduser(positional[0] if positional else "~"))
    return title, start, positional[1] if len(positional) > 1 else ""


def parse_filter(text):
    """[(label, [(0, glob) | (1, MIME type)])], as the portal takes them."""
    text = text.strip()
    if not text:
        return []
    if "|" in text:
        patterns, label = (part.strip() for part in text.split("|", 1))
    elif m := re.fullmatch(r"(.*\S)\s*\((.*)\)", text):
        label, patterns = m.groups()
    else:
        label, patterns = "", text
    rules = [(1, p) if "/" in p else (0, p) for p in patterns.split()]
    if not label:
        # "PNG, JPEG, WEBP" for a list of MIME types.
        names = [p.rsplit("/", 1)[-1].lstrip("*.").upper() for _, p in rules]
        label = ", ".join(dict.fromkeys(names))
    return [(label, rules)]


def ask_portal(title, start, filters):
    """The path chosen, "" when cancelled, None when no portal answers."""
    try:
        bus = Gio.bus_get_sync(Gio.BusType.SESSION)
        folder = start if os.path.isdir(start) else os.path.dirname(start)
        token = f"nixbook{os.getpid()}"
        options = {
            "handle_token": GLib.Variant("s", token),
            "current_folder": GLib.Variant("ay", os.fsencode(folder) + b"\0"),
        }
        if filters:
            options["filters"] = GLib.Variant("a(sa(us))", filters)
        loop, answer = GLib.MainLoop(), []

        def on_response(_bus, _sender, _path, _iface, _signal, params):
            answer.append(params.unpack())
            loop.quit()

        # Subscribed first: the answer can't come before we listen.
        sender = bus.get_unique_name()[1:].replace(".", "_")
        bus.signal_subscribe(
            "org.freedesktop.portal.Desktop", "org.freedesktop.portal.Request", "Response",
            f"/org/freedesktop/portal/desktop/request/{sender}/{token}", None,
            Gio.DBusSignalFlags.NONE, on_response)
        # The portal gone while its dialog was open: no answer will come.
        Gio.bus_watch_name_on_connection(
            bus, "org.freedesktop.portal.Desktop", Gio.BusNameWatcherFlags.NONE, None, lambda *_: loop.quit())
        bus.call_sync(
            "org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop",
            "org.freedesktop.portal.FileChooser", "OpenFile",
            GLib.Variant("(ssa{sv})", ("", title or "Open file", options)),
            GLib.VariantType("(o)"), Gio.DBusCallFlags.NONE, 30000)
    except GLib.Error as e:
        print(f"nixbook-pick-file: no portal dialog: {e.message}", file=sys.stderr)
        return None
    loop.run()
    code, results = answer[0] if answer else (1, {})
    uris = results.get("uris") or []
    if code != 0 or not uris:
        return ""
    return Gio.File.new_for_uri(uris[0]).get_path() or ""


def main(argv):
    title, start, filter_text = parse_args(argv)
    path = ask_portal(title, start, parse_filter(filter_text))
    if path is None:
        os.execvp("kdialog", ["kdialog", *argv])
    if not path:
        return 1
    print(path)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
