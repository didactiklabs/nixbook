# ---------------------------------------------------------------- pictures
# make_image: a picture an agent draws as SVG (a diagram, a chart, an
# illustration, a kanji with its parts…), rendered here by resvg into a PNG
# in $XDG_DATA_HOME/nixbook-shell/ai-images/, nothing sent anywhere. The
# shell's chat shows a line `![alt](/that/path.png)` of an answer as the
# picture itself (StringUtils.splitMarkdownBlocks, MessageImageBlock.qml).
# The SVG may load nothing: no file, no address (an image or a style with
# one is refused), so a picture can't carry a file of the home into view.

AI_IMAGE_SVG_MAX = 400_000
AI_IMAGE_WIDTH_DEFAULT = 900
AI_IMAGE_WIDTH_MAX = 2400
AI_IMAGE_KEEP = 400
# The tallest picture drawn (4 widths at the widest), and what resvg may use.
AI_IMAGE_HEIGHT_MAX = 4 * AI_IMAGE_WIDTH_MAX
AI_IMAGE_MEMORY = 2 << 30
# Fonts on a NixOS machine (resvg looks in the usual places only).
AI_IMAGE_FONT_DIRS = ("/run/current-system/sw/share/X11/fonts", "~/.nix-profile/share/fonts",
                      "/etc/profiles/per-user/{user}/share/fonts", "~/.local/share/fonts")


def ai_images_dir():
    return os.path.join(xdg("XDG_DATA_HOME", "~/.local/share"), "nixbook-shell", "ai-images")


def svg_refusal(svg):
    """Why SVG can't be drawn ("" when it can): it loads nothing from
    outside, has no script and no document type (entities)."""
    low = svg.lower()
    if "<svg" not in low:
        return "that isn't SVG (no <svg> element)"
    if re.search(r"<!doctype|<!entity", low):
        return "no DOCTYPE or ENTITY declarations"
    if re.search(r"<script|<foreignobject|\bon[a-z]+\s*=", low):
        return "no scripts, event handlers or foreignObject"
    for m in re.finditer(r"""(?:xlink:)?href\s*=\s*["']\s*([^"']*)""", svg, re.I):
        target = m.group(1).strip()
        if not (target.startswith("#") or re.match(r"data:image/(png|jpeg|gif|webp);base64,", target, re.I)):
            return f"it may only refer to its own elements (#id) or embedded data: images, not {target[:60]!r}"
    for m in re.finditer(r"url\(\s*['\"]?\s*([^)'\"]*)", svg, re.I):
        if not m.group(1).strip().startswith("#"):
            return f"url() may only point at its own elements (#id), not {m.group(1)[:60]!r}"
    if re.search(r"@import", low):
        return "no @import in its styles"
    return ""


def svg_aspect(svg):
    """The root <svg>'s height over its width (viewBox, else width and
    height), or None when it doesn't say."""
    m = re.search(r"<svg\b[^>]*>", svg, re.I | re.S)
    if not m:
        return None
    tag = m.group(0)

    def attr(a):
        v = re.search(rf"""\b{a}\s*=\s*["']([^"']*)""", tag, re.I)
        return v.group(1) if v else None
    box = attr("viewBox")
    if box:
        parts = re.split(r"[\s,]+", box.strip())
        try:
            w, h = float(parts[2]), float(parts[3])
            return h / w if w > 0 and h > 0 else None
        except (IndexError, ValueError):
            pass
    try:
        w = float(re.match(r"[\d.]+", attr("width") or "").group())
        h = float(re.match(r"[\d.]+", attr("height") or "").group())
        return h / w if w > 0 and h > 0 else None
    except (AttributeError, ValueError):
        return None


def resvg_limits():
    import resource
    with contextlib.suppress(ValueError, OSError):
        resource.setrlimit(resource.RLIMIT_AS, (AI_IMAGE_MEMORY, AI_IMAGE_MEMORY))


def ai_image_slug(name):
    slug = re.sub(r"[^A-Za-z0-9]+", "-", unicodedata.normalize("NFKD", name or "").encode("ascii", "ignore").decode())
    return slug.strip("-").lower()[:40] or "picture"


def ai_images_tidy(folder):
    """The oldest pictures removed past AI_IMAGE_KEEP (an old chat then
    shows "not found" for them)."""
    try:
        pngs = sorted((e for e in os.scandir(folder) if e.name.endswith(".png")), key=lambda e: e.stat().st_mtime)
    except OSError:
        return
    for e in pngs[:max(0, len(pngs) - AI_IMAGE_KEEP)]:
        for path in (e.path, e.path[:-4] + ".svg"):
            with contextlib.suppress(OSError):
                os.unlink(path)


@tool(
    "make_image",
    "observe",
    "Draw a picture to show the user in the chat: write it as SVG (a diagram, a chart, a timeline, a map sketch, "
    "an illustration, a kanji or kana large with its parts labelled, a table as a picture…); it is rendered on "
    "this computer into a PNG and the reply gives its path. To show it, put the line ![alt text](PATH) on a line "
    "of its own in your answer: the chat draws it there. Use a viewBox and width/height; text in any language "
    "renders with the system's fonts (Noto Sans CJK JP for Japanese). The SVG may load nothing: no file or web "
    "address (embed a raster picture as a data:image/png;base64 URI if you need one), no script. A picture you "
    "already have on disk (a screenshot, a file of the user's) is shown the same way, with its path, without "
    "this tool. It can't make photos or realistic paintings: say so rather than pretend.",
    obj({"svg": {"type": "string", "description": f"The SVG document (at most {AI_IMAGE_SVG_MAX} characters)"},
         "name": {"type": "string", "description": "A few words naming it (for its file name)"},
         "width": {"type": "integer", "description": f"Width in pixels of the PNG (default {AI_IMAGE_WIDTH_DEFAULT}, at most {AI_IMAGE_WIDTH_MAX})"}},
        ["svg"]),
    read_only=True,
    brief="Draw a picture as SVG, rendered locally to a PNG; show it with ![alt](PATH) on its own line in your answer.",
    props={"svg": None, "name": None, "width": None},
)
def t_make_image(ctx, args):
    svg = args.get("svg")
    if not isinstance(svg, str) or not svg.strip():
        raise ToolError("`svg` is required: an SVG document")
    if len(svg) > AI_IMAGE_SVG_MAX:
        raise ToolError(f"the SVG is {len(svg)} characters; at most {AI_IMAGE_SVG_MAX}")
    why = svg_refusal(svg)
    if why:
        raise ToolError("refused: " + why)
    width = args.get("width", AI_IMAGE_WIDTH_DEFAULT)
    if not isinstance(width, int) or isinstance(width, bool) or not 16 <= width <= AI_IMAGE_WIDTH_MAX:
        raise ToolError(f"`width` must be an integer from 16 to {AI_IMAGE_WIDTH_MAX}")
    # A picture as tall as a scroll (viewBox 0 0 1 40 at 2400 wide: 96000
    # px, resvg at 1.8 GB) isn't drawn.
    aspect = svg_aspect(svg)
    if aspect and width * aspect > AI_IMAGE_HEIGHT_MAX:
        raise ToolError(f"it would be {round(width * aspect)} px tall; at most {AI_IMAGE_HEIGHT_MAX}: "
                        "a smaller width or a wider viewBox")
    name = as_str(args, "name", max_len=120) if args.get("name") is not None else ""
    folder = ai_images_dir()
    os.makedirs(folder, mode=0o700, exist_ok=True)
    digest = hashlib.sha256((svg + str(width)).encode()).hexdigest()[:10]
    # The file name without a person's name: `name` comes unmasked (the
    # call's arguments get the real values back), and the path goes back
    # to the model. The alt text keeps it: that is masked on its way back.
    named = name
    if named and privacy_on():
        for start, end, _ in sorted(privacy_spans(named, privacy_vocab(), typed=True), reverse=True):
            named = named[:start] + " " + named[end:]
    base = os.path.join(folder, time.strftime("%Y%m%d-%H%M%S") + "-" + ai_image_slug(named) + "-" + digest)
    svg_path, png_path = base + ".svg", base + ".png"
    with open(svg_path, "w", encoding="utf-8") as f:
        f.write(svg)
    cmd = ["resvg", "--width", str(width), "--font-family", "Noto Sans CJK JP", "--sans-serif-family", "Noto Sans CJK JP"]
    user = os.environ.get("USER", "")
    dirs = [d for d in os.environ.get("NIXBOOK_DESKTOP_MCP_FONT_DIRS", "").split(":") if d]
    dirs += [os.path.expanduser(d.format(user=user)) for d in AI_IMAGE_FONT_DIRS]
    for d in dirs:
        if os.path.isdir(d):
            cmd += ["--use-fonts-dir", d]
    with tempfile.TemporaryDirectory() as empty:
        # Relative paths resolve in an empty folder: nothing to load.
        r = run(cmd + ["--resources-dir", empty, svg_path, png_path], timeout=60, check=False,
                preexec_fn=resvg_limits)
    if r.returncode != 0 or not os.path.isfile(png_path):
        with contextlib.suppress(OSError):
            os.unlink(svg_path)
        raise ToolError("the SVG couldn't be drawn: " + ((r.stderr or r.stdout or "").strip()[:400] or f"resvg exited {r.returncode}"))
    ai_images_tidy(folder)
    alt = (name or "picture").replace("]", ")").replace("[", "(")
    # ~/…: the chat expands it (an absolute path carries the user's name,
    # which the privacy mask would replace).
    shown = home_short(png_path)
    return [text(f"Drawn: {shown}\nTo show it, put this line on its own in your answer:\n![{alt}]({shown})")]
