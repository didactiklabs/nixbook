"""The server Komelia proposes on its sign-in page: default-server.py APP_DIR URL

Two changes in the jars of APP_DIR; a release where one of them no longer
applies fails the build instead of shipping without it.

- AppSettings: the address a new installation starts with.
- LoginViewModel: signed out, the page empties the address and the user before
  showing them (`user.value = ""; url.value = ""`). The address stays: the one
  above, or the last one used.
"""

import os
import re
import sys
import zipfile

DEFAULT = "http://localhost:25600"


def constant(text):
    """A string in a class file's constant pool: tag 1, length, bytes."""
    data = text.encode("utf-8")
    return b"\x01" + len(data).to_bytes(2, "big") + data


# `this.this$0.getX().setValue("")`: aload_0, getfield, invokevirtual, ldc,
# invokeinterface.
EMPTY = rb"\x2a\xb4..\xb6..\x12(?:%s)\xb9..\x02\x00"
# if (cookie == null) { user.value = ""; url.value = "" }: ifnonnull over both
# (3 + 2 * 14 bytes), the same constant twice.
CLEARED = re.compile(
    rb"(\xc7\x00\x1f" + EMPTY % rb"(?P<empty>.)" + rb")" + EMPTY % rb"(?P=empty)", re.S
)


def default_server(data, url):
    return data.replace(constant(DEFAULT), constant(url)), data.count(constant(DEFAULT))


def keep_server(data, _url):
    return CLEARED.subn(lambda m: m[1] + b"\x00" * 14, data)


CHANGES = {
    "snd/komelia/db/AppSettings.class": default_server,
    "snd/komelia/ui/login/LoginViewModel$initialize$1.class": keep_server,
}


def main(app, url):
    missing = set(CHANGES)
    for name in sorted(os.listdir(app)):
        path = os.path.join(app, name)
        if not name.endswith(".jar"):
            continue
        with zipfile.ZipFile(path) as jar:
            if not missing.intersection(jar.namelist()):
                continue
            entries = [(info, jar.read(info)) for info in jar.infolist()]
        os.chmod(path, 0o644)
        with zipfile.ZipFile(path, "w") as jar:
            for info, data in entries:
                if info.filename in missing:
                    data, count = CHANGES[info.filename](data, url)
                    if count != 1:
                        sys.exit(f"default-server: {info.filename} changed ({count} matches)")
                    missing.remove(info.filename)
                jar.writestr(info, data, info.compress_type)
    if missing:
        sys.exit(f"default-server: not found: {', '.join(sorted(missing))}")


main(*sys.argv[1:])
