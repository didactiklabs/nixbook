"""Anki in the shell's colours (Settings > Appearance > Color generation >
Apps > Anki), and readable cards in dark mode.

The shell renders its palette for Anki into
$XDG_STATE_HOME/quickshell/user/generated/apps/anki.json
(scripts/colors/app-templates/anki.json, through apply-app-colors.sh):
{"mode": "light"|"dark", "colors": {NAME: css colour}}, NAME being one of
Anki's own colour names (aqt.colors: FG, CANVAS, BUTTON_BG…). While the file
is there, and live when it changes (written by rename):
  - Anki is light or dark as the shell is (its own Theme preference is left
    as it is, and comes back with the file gone);
  - its Qt windows (menus, the browser's table, dialogs) take the colours:
    Anki reads the aqt.colors values each time it styles them, so they are
    changed in place and the style applied again;
  - its web pages (deck list, reviewer, stats, editor, options) take them
    too: the same names as CSS variables (--fg, --canvas…), set by a script
    in each of Anki's web profiles (web.js) and sent to the open pages.
The file gone (the switch off, or the shell's app colours off): Anki's own
colours again.

web.js also makes pasted colours readable in dark mode, whatever the
palette: a card's text copied from a light page or an editor keeps its
light background and dark text, which Anki's dark mode leaves as they are
(light text on a light block, dark text on the dark canvas).
"""

import json
import os

import aqt
from aqt import gui_hooks
from aqt.qt import QFileSystemWatcher, QTimer, QWebEngineScript

_STATE = os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state")
APPS_DIR = os.path.join(_STATE, "quickshell", "user", "generated", "apps")
PALETTE_FILE = os.path.join(APPS_DIR, "anki.json")
WEB_JS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "web.js")

_original = {}  # NAME -> {"light", "dark"} as Anki had them
_current = None  # the palette shown: {"mode", "colors"} or None
_profiles = []  # Anki's web profiles our script is in
_watcher = None
_reload = None
_original_determine = None


def _read_palette():
    try:
        with open(PALETTE_FILE) as f:
            data = json.load(f)
    except (OSError, ValueError):
        return None
    if not isinstance(data, dict) or data.get("mode") not in ("light", "dark"):
        return None
    colors = data.get("colors")
    if not isinstance(colors, dict):
        return None
    known = _anki_colors()
    clean = {}
    for name, value in colors.items():
        if name in known and isinstance(value, str) and 0 < len(value) < 64 and all(
            c.isalnum() or c in "#(),. " for c in value
        ):
            clean[name] = value
    for name in WHITE_TEXT:
        if name in clean:
            clean[name] = under_white(clean[name])
    return {"mode": data["mode"], "colors": clean} if clean else None


# Anki writes white on these (its primary buttons, the study button, a
# pressed editor button); a dark palette's primary is light.
WHITE_TEXT = ("BUTTON_PRIMARY_BG", "BUTTON_PRIMARY_GRADIENT_START", "BUTTON_PRIMARY_GRADIENT_END")


def _luminance(rgb):
    def linear(c):
        return c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4

    r, g, b = map(linear, rgb)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def under_white(color):
    """COLOR ("#rrggbb"), darkened (same hue) until white text on it reads
    (4.5:1); anything else as it is."""
    import colorsys

    if not (len(color) == 7 and color.startswith("#")):
        return color
    try:
        rgb = tuple(int(color[i : i + 2], 16) / 255 for i in (1, 3, 5))
    except ValueError:
        return color
    h, lightness, s = colorsys.rgb_to_hls(*rgb)
    while lightness > 0 and 1.05 / (_luminance(rgb) + 0.05) < 4.5:
        lightness = max(0.0, lightness - 0.01)
        rgb = colorsys.hls_to_rgb(h, lightness, s)
    return "#" + "".join(f"{round(c * 255):02x}" for c in rgb)


def _anki_colors():
    from aqt import colors

    return {
        name: value
        for name, value in vars(colors).items()
        if name.isupper() and isinstance(value, dict) and "light" in value and "dark" in value
    }


def css_text(palette):
    """The colours as CSS variables, over Anki's own (:root and
    :root.night-mode) whatever their order in the page."""
    if not palette:
        return ""
    rules = "".join(
        f"--{name.lower().replace('_', '-')}: {value} !important;"
        for name, value in sorted(palette["colors"].items())
    )
    return f":root, :root.night-mode {{ {rules} color-scheme: {palette['mode']}; }}" + HEATMAP_CSS


def _heatmap_css():
    """Review Heatmap (installed with Anki by nixbook) in the same colours:
    its cells (q11-q20 the reviews done, light to heavy; q1-q10 the
    reviews due) and its streak numbers are its own scale, whatever the
    page's colours."""
    def mix(color, percent):
        return f"color-mix(in srgb, {color} {percent}%, var(--canvas))"

    cells = ".cal-heatmap-container"
    rules = [
        f"{cells} .graph-rect {{ fill: var(--border-subtle) !important; }}",
        ".hm-btn { background-color: var(--button-bg) !important; }",
        ".hm-btn:hover { background-color: var(--canvas-overlay) !important; }",
    ]
    for level in range(1, 11):
        rules.append(f"{cells} .q{level} {{ fill: {mix('var(--fg-subtle)', 15 + level * 5)} !important; }}")
        done = mix("var(--accent-card)", 25 + (level - 1) * 75 // 9)
        rules.append(f"{cells} .q{level + 10} {{ fill: {done} !important; background-color: {done} !important; }}")
        rules.append(f".rh-col{level + 10} {{ color: var(--accent-card) !important; }}")
    return " " + " ".join(rules)


HEATMAP_CSS = _heatmap_css()


def _script_source():
    try:
        with open(WEB_JS) as f:
            code = f.read()
    except OSError:
        return ""
    return f"window.__nixbookAnkiCss = {json.dumps(css_text(_current))};\n{code}"


def _make_script():
    script = QWebEngineScript()
    script.setName("nixbook-shell-colors")
    script.setSourceCode(_script_source())
    script.setInjectionPoint(QWebEngineScript.InjectionPoint.DocumentCreation)
    script.setWorldId(QWebEngineScript.ScriptWorldId.MainWorld)
    script.setRunsOnSubFrames(True)
    return script


def _put_script(profile):
    scripts = profile.scripts()
    for old in scripts.toList():
        if old.name() == "nixbook-shell-colors":
            scripts.remove(old)
    scripts.insert(_make_script())


def _adopt(profile):
    if profile is not None and not any(p is profile for p in _profiles):
        _profiles.append(profile)
        _put_script(profile)


def _patch_pages():
    """Anki's web profiles get the script: the ones already made (Anki
    builds its main window's views before loading add-ons) and any made
    later."""
    import aqt.webview as webview
    from aqt.webview import AnkiWebPage

    _adopt(webview._profile_with_api_access)
    _adopt(webview._profile_without_api_access)
    if getattr(AnkiWebPage, "_nixbook_colors", False):
        return
    original_profile = AnkiWebPage._profileForPage

    def profile_for_page(self, kind):
        profile = original_profile(self, kind)
        _adopt(profile)
        return profile

    AnkiWebPage._profileForPage = profile_for_page
    AnkiWebPage._nixbook_colors = True


def _send_to_pages():
    """The open pages: the script (for a page loaded before it was in its
    profile; nothing again otherwise), then the colours."""
    from aqt.qt import QApplication
    from aqt.webview import AnkiWebView

    js = (
        _script_source()
        + f"\nwindow.__nixbookAnkiSetCss({json.dumps(css_text(_current))});"
    )
    for widget in QApplication.allWidgets():
        if isinstance(widget, AnkiWebView):
            try:
                widget.page().runJavaScript(js)
            except RuntimeError:  # deleted on the C++ side
                pass


def _night_mode():
    from aqt.theme import theme_manager

    if _current is not None:
        return _current["mode"] == "dark"
    return _original_determine(theme_manager)


def _apply(palette):
    """Anki's colours set to PALETTE (None: its own), then shown."""
    global _current
    from aqt.theme import theme_manager

    known = _anki_colors()
    for name, value in known.items():
        if name not in _original:
            _original[name] = {"light": value["light"], "dark": value["dark"]}
        value["light"] = _original[name]["light"]
        value["dark"] = _original[name]["dark"]
    if palette:
        for name, color in palette["colors"].items():
            known[name][palette["mode"]] = color
    _current = palette

    for profile in _profiles:
        _put_script(profile)
    mw = aqt.mw
    if mw is None or getattr(mw, "pm", None) is None or mw.pm.profile is None:
        return
    night = _night_mode()
    if night != theme_manager.night_mode:
        # Light/dark changed: Anki's own path (palette, style, every open
        # web view told).
        theme_manager.apply_style()
    else:
        theme_manager._apply_palette(mw.app)
        theme_manager._apply_style(mw.app)
        gui_hooks.theme_did_change()
    _send_to_pages()


def _changed(*_):
    # A rename shows as the file going then coming: read once it settled.
    _reload.start(150)


def _check():
    palette = _read_palette()
    if palette != _current:
        _apply(palette)
    # A watched file replaced by a rename stops being watched.
    if os.path.exists(PALETTE_FILE) and PALETTE_FILE not in _watcher.files():
        _watcher.addPath(PALETTE_FILE)


def _watch():
    global _watcher, _reload
    if _watcher is not None:
        return
    os.makedirs(APPS_DIR, exist_ok=True)
    _watcher = QFileSystemWatcher()
    _watcher.addPath(APPS_DIR)
    if os.path.exists(PALETTE_FILE):
        _watcher.addPath(PALETTE_FILE)
    _watcher.directoryChanged.connect(_changed)
    _watcher.fileChanged.connect(_changed)
    _reload = QTimer()
    _reload.setSingleShot(True)
    _reload.timeout.connect(_check)


def install():
    """At the add-on's load: before Anki's window builds its web views."""
    global _current, _original_determine
    from aqt.theme import ThemeManager

    if _original_determine is None:
        _original_determine = ThemeManager._determine_night_mode
        ThemeManager._determine_night_mode = lambda self: _night_mode()
    _patch_pages()
    palette = _read_palette()
    if palette:
        _apply(palette)

    def opened():
        _watch()
        _check()
        # Anki styled itself before the profile opened: again, with ours.
        if _current is not None:
            _apply(_current)

    gui_hooks.profile_did_open.append(opened)
