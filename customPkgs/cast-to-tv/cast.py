"""cast-to-tv: send a video file or link to a TV on the local network.

Routes each thing to an app that already knows how to cast it:
  - a YouTube link: the TV's own YouTube app, through YouTube's Lounge API
    (pyytlounge; linked once with `cast-to-tv pair CODE`, the code from the
    TV's YouTube app: Settings > Link with TV code). Full quality, your TV's
    account. Not linked: the link goes to go2tv like any other site's, at
    the best quality yt-dlp finds with sound and picture in one stream.
  - a local file, another link: go2tv (DLNA smart TVs such as LG webOS,
    and Chromecasts), in a terminal, which is its remote (p pause, arrows
    seek, PgUp/PgDn volume, Esc stops). A web page is resolved with yt-dlp
    first; a direct media link goes as it is.

Usage:
  cast-to-tv [--tv NAME] [--start SECONDS] [--sub FILE] FILE|URL
  cast-to-tv list [--json]   the TVs found on the network (* = the chosen one)
  cast-to-tv use NAME        cast to that TV from now on (part of its name)
  cast-to-tv pair CODE       link with the TV's YouTube app
  cast-to-tv unpair          forget that link
  cast-to-tv stop            stop what plays on the chosen TV (DLNA)

Started without a terminal (mpv's C key, a launcher), it opens one for go2tv
and tells what it did with notifications.
"""

import asyncio
import html
import json
import os
import re
import shutil
import socket
import subprocess
import sys
import time
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET

APP = "cast-to-tv"
STATE = os.path.join(
    os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), APP
)
DEVICE_FILE = os.path.join(STATE, "device.json")
YOUTUBE_FILE = os.path.join(STATE, "youtube.json")
INTERACTIVE = sys.stdin.isatty() and sys.stdout.isatty()

AVT = "urn:schemas-upnp-org:service:AVTransport:1"
YOUTUBE_ID = re.compile(r"^[A-Za-z0-9_-]{11}$")


def say(text, urgent=False):
    """Tell the user: on the terminal, else as a notification."""
    if INTERACTIVE:
        print(text, file=sys.stderr if urgent else sys.stdout)
        return
    if shutil.which("notify-send"):
        subprocess.run(
            ["notify-send", "-a", "Cast to TV", "-i", "video-display"]
            + (["-u", "critical"] if urgent else [])
            + ["Cast to TV", text],
            check=False,
        )
    else:
        print(text, file=sys.stderr)


def fail(text):
    say(text, urgent=True)
    sys.exit(1)


def write_private(path, data):
    os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
    tmp = path + ".tmp"
    fd = os.open(tmp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w") as f:
        json.dump(data, f)
    os.replace(tmp, path)


def read_json(path):
    try:
        with open(path) as f:
            return json.load(f)
    except (OSError, ValueError):
        return None


# ---------------------------------------------------------------- discovery


def ssdp_search(wait=3.0):
    """Media renderers and Chromecasts that answer an SSDP search."""
    msg = (
        "M-SEARCH * HTTP/1.1\r\nHOST: 239.255.255.250:1900\r\n"
        'MAN: "ssdp:discover"\r\nMX: 2\r\nST: ssdp:all\r\n\r\n'
    ).encode()
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM, socket.IPPROTO_UDP)
    sock.setsockopt(socket.IPPROTO_IP, socket.IP_MULTICAST_TTL, 2)
    sock.settimeout(0.5)
    for _ in range(2):
        sock.sendto(msg, ("239.255.255.250", 1900))
    renderers, chromecasts = {}, {}
    end = time.time() + wait
    while time.time() < end:
        try:
            data, addr = sock.recvfrom(65535)
        except socket.timeout:
            continue
        head = {}
        for line in data.decode(errors="replace").split("\r\n")[1:]:
            if ":" in line:
                k, v = line.split(":", 1)
                head[k.strip().upper()] = v.strip()
        st, loc = head.get("ST", ""), head.get("LOCATION", "")
        if st == "urn:schemas-upnp-org:device:MediaRenderer:1" and loc:
            renderers[loc] = addr[0]
        elif "chromecast" in head.get("SERVER", "").lower() and loc:
            chromecasts[addr[0]] = loc
    sock.close()

    found = []
    for loc in renderers:
        dev = describe_renderer(loc)
        if dev:
            found.append(dev)
    for ip, loc in chromecasts.items():
        name = ip
        try:
            with urllib.request.urlopen(loc, timeout=3) as r:
                m = re.search(rb"<friendlyName>([^<]*)", r.read())
                if m:
                    name = html.unescape(m.group(1).decode(errors="replace"))
        except OSError:
            pass
        found.append(
            {"name": name, "kind": "chromecast", "url": f"http://{ip}:8009"}
        )
    return found


def describe_renderer(location):
    """Name and AVTransport control URL of a DLNA media renderer."""
    try:
        with urllib.request.urlopen(location, timeout=3) as r:
            root = ET.fromstring(r.read())
    except (OSError, ET.ParseError):
        return None
    ns = {"d": "urn:schemas-upnp-org:device-1-0"}
    name = root.findtext(".//d:device/d:friendlyName", default=location, namespaces=ns)
    control = None
    for svc in root.iterfind(".//d:service", ns):
        if svc.findtext("d:serviceType", namespaces=ns) == AVT:
            control = urllib.parse.urljoin(
                location, svc.findtext("d:controlURL", default="", namespaces=ns)
            )
    return {"name": name.strip(), "kind": "dlna", "url": location, "control": control}


def choose_device(wanted=None, remember=False):
    """The TV to cast to: --tv, else the remembered one, else the only one
    found (or a choice on the terminal)."""
    saved = read_json(DEVICE_FILE)
    if saved and not wanted:
        return saved
    found = ssdp_search()
    if not found:
        fail("No TV found on this network. Is it on, and on the same Wi-Fi?")
    if wanted:
        matches = [d for d in found if wanted.lower() in d["name"].lower()]
        if not matches:
            names = ", ".join(d["name"] for d in found)
            fail(f"No TV named like “{wanted}”. Found: {names}")
        found = matches
    if len(found) == 1:
        dev = found[0]
    elif INTERACTIVE:
        for i, d in enumerate(found, 1):
            print(f"  {i}. {d['name']} ({d['kind']})")
        try:
            dev = found[int(input("Cast to which one? ")) - 1]
        except (ValueError, IndexError, EOFError, KeyboardInterrupt):
            sys.exit(1)
        remember = True
    else:
        dlna = [d for d in found if d["kind"] == "dlna"]
        dev = (dlna or found)[0]
    if remember or not saved:
        write_private(DEVICE_FILE, dev)
    return dev


# --------------------------------------------------------------------- DLNA


def soap(control, action, args=""):
    body = (
        '<?xml version="1.0"?><s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/"'
        ' s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/"><s:Body>'
        f'<u:{action} xmlns:u="{AVT}"><InstanceID>0</InstanceID>{args}</u:{action}>'
        "</s:Body></s:Envelope>"
    ).encode()
    req = urllib.request.Request(
        control,
        data=body,
        headers={
            "Content-Type": 'text/xml; charset="utf-8"',
            "SOAPACTION": f'"{AVT}#{action}"',
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=5) as r:
            return r.read().decode(errors="replace")
    except OSError:
        return ""


def hms(seconds):
    s = int(seconds)
    return f"{s // 3600:02d}:{s % 3600 // 60:02d}:{s % 60:02d}"


def seek_when_playing(control, start):
    """In a child process: once the TV plays, jump to `start` (go2tv has no
    start position). Gives up after a minute."""
    if os.fork():
        return
    os.setsid()
    devnull = os.open(os.devnull, os.O_RDWR)
    for fd in (0, 1, 2):
        os.dup2(devnull, fd)
    end = time.time() + 60
    while time.time() < end:
        time.sleep(1)
        if "<CurrentTransportState>PLAYING<" in soap(control, "GetTransportInfo"):
            time.sleep(0.5)
            soap(control, "Seek", f"<Unit>REL_TIME</Unit><Target>{hms(start)}</Target>")
            break
    os._exit(0)


# ------------------------------------------------------------------ YouTube


def youtube_id(url):
    p = urllib.parse.urlparse(url)
    host = (p.hostname or "").lower()
    if host.endswith("youtu.be"):
        vid = p.path.strip("/").split("/")[0]
    elif host == "youtube.com" or host.endswith(".youtube.com"):
        q = urllib.parse.parse_qs(p.query)
        if "v" in q:
            vid = q["v"][0]
        else:
            parts = p.path.strip("/").split("/")
            vid = parts[1] if len(parts) > 1 and parts[0] in (
                "shorts", "live", "embed", "v"
            ) else ""
    else:
        return None
    return vid if YOUTUBE_ID.match(vid or "") else None


def link_start(url):
    """A YouTube link's own start time (t=90, t=1m30s, start=90)."""
    q = urllib.parse.parse_qs(urllib.parse.urlparse(url).query)
    t = (q.get("t") or q.get("start") or [""])[0]
    if t.isdigit():
        return float(t)
    m = re.fullmatch(r"(?:(\d+)h)?(?:(\d+)m)?(?:(\d+)s?)?", t)
    if t and m:
        h, mi, s = (int(x or 0) for x in m.groups())
        return float(h * 3600 + mi * 60 + s)
    return 0.0


def lounge():
    from pyytlounge import YtLoungeApi  # only loaded for YouTube

    return YtLoungeApi("nixbook (" + socket.gethostname() + ")")


async def youtube_pair(code):
    async with lounge() as api:
        if not await api.pair(re.sub(r"\D", "", code)):
            fail("The TV refused this code. Show a new one: YouTube on the TV > Settings > Link with TV code.")
        write_private(YOUTUBE_FILE, api.store_auth_state())
        say(f"Linked with YouTube on “{api.screen_name or 'the TV'}”.")


async def youtube_play(vid, start):
    auth = read_json(YOUTUBE_FILE)
    async with lounge() as api:
        api.load_auth_state(auth)
        try:
            ok = await api.connect()
        except Exception:
            ok = False
        if not ok:
            try:
                await api.refresh_auth()
                ok = await api.connect()
            except Exception:
                ok = False
        if not ok:
            return False
        write_private(YOUTUBE_FILE, api.store_auth_state())
        await api.play_video(vid)
        if start >= 5:
            await asyncio.sleep(4)
            await api.seek_to(float(int(start)))
        await api.disconnect()
    return True


# -------------------------------------------------------------------- go2tv


def resolve_link(url):
    """A web page → a stream with picture and sound together (yt-dlp); a
    direct media link stays as it is."""
    path = urllib.parse.urlparse(url).path.lower()
    if re.search(r"\.(mp4|mkv|webm|avi|mov|ts|m2ts|mp3|flac|m4a|ogg|wav|m3u8)$", path):
        return url
    if "/videos/" in path and "/stream" in path:  # Jellyfin
        return url
    out = subprocess.run(
        ["yt-dlp", "--no-playlist", "-g", "-f",
         "b[vcodec!=none][acodec!=none][protocol^=http]/b", url],
        capture_output=True, text=True,
    )
    links = out.stdout.split()
    return links[0] if out.returncode == 0 and links else url


def in_terminal(argv):
    """Run this command again in a terminal window (go2tv's remote)."""
    term = os.environ.get("TERMINAL") or "kitty"
    if not shutil.which(term):
        fail("go2tv needs a terminal, and none was found (set $TERMINAL).")
    cmd = [term]
    if os.path.basename(term) == "kitty":
        cmd += ["--class", APP, "--title", "Cast to TV"]
    cmd += ["-e"] + argv
    subprocess.Popen(cmd, start_new_session=True)
    sys.exit(0)


def go2tv(device, media, start=0, sub=None):
    args = ["go2tv", "-t", device["url"]]
    args += ["-u" if re.match(r"^[a-z][a-z0-9+.-]*://", media) else "-v", media]
    if sub:
        args += ["-s", sub]
    if start >= 5 and device.get("kind") == "dlna" and device.get("control"):
        seek_when_playing(device["control"], start)
    print(f"Casting to {device['name']}. p: pause, ←/→: seek, PgUp/PgDn: volume, Esc: stop.")
    os.execvp("go2tv", args)


# --------------------------------------------------------------------- main


def main(argv):
    if not argv or argv[0] in ("-h", "--help", "help"):
        print(__doc__.strip())
        return
    cmd = argv[0]
    if cmd == "list":
        saved = read_json(DEVICE_FILE) or {}
        found = ssdp_search()
        if argv[1:] == ["--json"]:
            for d in found:
                d["chosen"] = d["url"] == saved.get("url")
            print(json.dumps(found))
            return
        for d in found:
            mark = "*" if d["url"] == saved.get("url") else " "
            print(f"{mark} {d['name']}  ({d['kind']}, {d['url']})")
        return
    if cmd == "use" and len(argv) == 2:
        dev = choose_device(argv[1], remember=True)
        say(f"Casting to “{dev['name']}” from now on.")
        return
    if cmd == "pair" and len(argv) == 2:
        asyncio.run(youtube_pair(argv[1]))
        return
    if cmd == "unpair":
        try:
            os.remove(YOUTUBE_FILE)
        except FileNotFoundError:
            pass
        say("Forgot the link with the TV's YouTube app.")
        return
    if cmd == "stop":
        dev = choose_device()
        if dev.get("control"):
            soap(dev["control"], "Stop")
        return

    # Casting: [--tv NAME] [--start S] [--sub FILE] FILE|URL
    tv, start, sub, media = None, 0.0, None, None
    rest = list(argv)
    while rest:
        a = rest.pop(0)
        if a == "--tv" and rest:
            tv = rest.pop(0)
        elif a == "--start" and rest:
            try:
                start = max(0.0, float(rest.pop(0)))
            except ValueError:
                pass
        elif a == "--sub" and rest:
            sub = rest.pop(0)
        elif media is None:
            media = a
        else:
            fail(f"Unexpected argument: {a}")
    if not media:
        fail("Nothing to cast: give a file or a link.")

    is_link = bool(re.match(r"^[a-z][a-z0-9+.-]*://", media))
    if not is_link:
        media = os.path.abspath(os.path.expanduser(media))
        if not os.path.isfile(media):
            fail(f"No such file: {media}")
    sub = os.path.abspath(os.path.expanduser(sub)) if sub else None
    if sub and not os.path.isfile(sub):
        sub = None

    vid = youtube_id(media) if is_link else None
    if vid and not start:
        start = link_start(media)
    if vid and read_json(YOUTUBE_FILE):
        if asyncio.run(youtube_play(vid, start)):
            say("Playing on the TV's YouTube app.")
            return
        say("The TV's YouTube app didn't answer (is it on? link again with "
            "`cast-to-tv pair CODE` if it says so): casting the video another way.")

    if not INTERACTIVE:
        in_terminal([sys.executable, "-I", os.path.abspath(__file__)] + argv)
    device = choose_device(tv, remember=bool(tv))
    if is_link:
        if vid and not read_json(YOUTUBE_FILE):
            print("Tip: `cast-to-tv pair CODE` plays YouTube links in the TV's own "
                  "app, at full quality (code: YouTube on the TV > Settings > Link with TV code).")
        media = resolve_link(media)
    go2tv(device, media, start, sub)


if __name__ == "__main__":
    main(sys.argv[1:])
