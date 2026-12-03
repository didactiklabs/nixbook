"""Flags as ASS drawings, for mpv/tracks.lua's track menu.

mpv draws its on-screen text with libass, which draws outlines only: a
colour emoji flag comes out as two grey boxed letters. libass does draw
coloured vector shapes, so each flag of flag-icons (its 4x3 SVGs, already
simplified by usvg: paths, groups, clip paths, gradients) is turned here into
a few filled polygons per colour, which libass can draw at any size.

What libass doesn't know is resolved here: transforms, clip paths, the
even-odd and non-zero fill rules (exactly: each face of the arrangement of
all rings is kept or not by its winding number), strokes (turned into
fills), group opacity, and gradients (one colour: the mean of their stops).
Every flag is clipped to its 640x480 box with rounded corners, simplified
below what can be seen at menu size, and written as `<code>.ass`: one layer
per line, "BBGGRR AA <drawing>", the drawing in whole units of the 640x480
box and starting with "m 0 0 m 640 480" so that every layer of a flag has
the same extents (libass places a drawing by its bounding box).

usage: flags-to-ass.py USVG_DIR OUT_DIR
"""

import math
import os
import re
import sys
import xml.etree.ElementTree as ET

import numpy as np
import shapely
from shapely.geometry import LineString, MultiPolygon, Polygon, box
from shapely.ops import polygonize, unary_union

NS = "{http://www.w3.org/2000/svg}"
W, H = 640.0, 480.0
CORNER = 36.0  # rounded corners, in units of the 640x480 box
TOLERANCE = 0.9  # simplification, ~1/12 px for a 40 px tall flag
MIN_AREA = 6.0  # shapes smaller than this (units^2) are dropped
FRAME = box(CORNER, 0, W - CORNER, H).union(box(0, CORNER, W, H - CORNER))
for cx, cy in ((CORNER, CORNER), (W - CORNER, CORNER), (CORNER, H - CORNER), (W - CORNER, H - CORNER)):
    FRAME = FRAME.union(shapely.Point(cx, cy).buffer(CORNER, quad_segs=8))

NAMED = {
    "black": "#000000", "white": "#ffffff", "red": "#ff0000", "green": "#008000",
    "blue": "#0000ff", "yellow": "#ffff00", "none": None,
}


# --- matrices: (a, b, c, d, e, f) as in SVG's matrix() ---

def mul(m, n):
    a, b, c, d, e, f = m
    a2, b2, c2, d2, e2, f2 = n
    return (a * a2 + c * b2, b * a2 + d * b2, a * c2 + c * d2, b * c2 + d * d2,
            a * e2 + c * f2 + e, b * e2 + d * f2 + f)


IDENTITY = (1.0, 0.0, 0.0, 1.0, 0.0, 0.0)


def parse_transform(text):
    if not text:
        return IDENTITY
    m = IDENTITY
    for name, args in re.findall(r"(\w+)\s*\(([^)]*)\)", text):
        v = [float(x) for x in re.split(r"[\s,]+", args.strip()) if x]
        if name == "matrix":
            n = tuple(v)
        elif name == "translate":
            n = (1, 0, 0, 1, v[0], v[1] if len(v) > 1 else 0)
        elif name == "scale":
            n = (v[0], 0, 0, v[1] if len(v) > 1 else v[0], 0, 0)
        elif name == "rotate":
            r = math.radians(v[0])
            n = (math.cos(r), math.sin(r), -math.sin(r), math.cos(r), 0, 0)
            if len(v) == 3:
                n = mul(mul((1, 0, 0, 1, v[1], v[2]), n), (1, 0, 0, 1, -v[1], -v[2]))
        else:
            raise ValueError("transform " + name)
        m = mul(m, n)
    return m


def apply(m, pts):
    a, b, c, d, e, f = m
    return [(a * x + c * y + e, b * x + d * y + f) for x, y in pts]


# --- paths: usvg writes absolute M L Q C Z only ---

def subpaths(d):
    """The path's subpaths as point lists (curves flattened) and closed flags."""
    tokens = re.findall(r"[MLQCZ]|-?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?", d)
    out, cur, closed = [], [], False
    i = 0
    cmd = None
    pos = (0.0, 0.0)
    start = pos

    def num():
        nonlocal i
        v = float(tokens[i])
        i += 1
        return v

    while i < len(tokens):
        t = tokens[i]
        if t in "MLQCZ":
            cmd = t
            i += 1
            if cmd == "Z":
                if cur:
                    out.append((cur, True))
                cur = []
                pos = start
                continue
        if cmd == "M":
            if len(cur) > 1:
                out.append((cur, False))
            pos = (num(), num())
            start = pos
            cur = [pos]
            cmd = "L"  # further pairs are lines
        elif cmd == "L":
            pos = (num(), num())
            cur.append(pos)
        elif cmd in ("Q", "C"):
            n = 2 if cmd == "Q" else 3
            ctrl = [pos] + [(num(), num()) for _ in range(n)]
            length = sum(math.dist(ctrl[k], ctrl[k + 1]) for k in range(n))
            steps = max(2, min(24, int(length / 4)))
            for s in range(1, steps + 1):
                u = s / steps
                if n == 2:
                    p0, p1, p2 = ctrl
                    x = (1 - u) ** 2 * p0[0] + 2 * (1 - u) * u * p1[0] + u * u * p2[0]
                    y = (1 - u) ** 2 * p0[1] + 2 * (1 - u) * u * p1[1] + u * u * p2[1]
                else:
                    p0, p1, p2, p3 = ctrl
                    x = ((1 - u) ** 3 * p0[0] + 3 * (1 - u) ** 2 * u * p1[0]
                         + 3 * (1 - u) * u * u * p2[0] + u ** 3 * p3[0])
                    y = ((1 - u) ** 3 * p0[1] + 3 * (1 - u) ** 2 * u * p1[1]
                         + 3 * (1 - u) * u * u * p2[1] + u ** 3 * p3[1])
                cur.append((x, y))
            pos = ctrl[-1]
        else:
            raise ValueError("path data " + t)
    if len(cur) > 1:
        out.append((cur, False))
    return out


def winding(rings, x, y):
    """Winding number of the rings (closed point lists) around (x, y)."""
    total = 0
    for r in rings:
        a = np.asarray(r)
        b = np.roll(a, -1, axis=0)
        up = (a[:, 1] <= y) & (b[:, 1] > y)
        down = (a[:, 1] > y) & (b[:, 1] <= y)
        cross = (b[:, 0] - a[:, 0]) * (y - a[:, 1]) - (x - a[:, 0]) * (b[:, 1] - a[:, 1])
        total += int(np.sum(up & (cross > 0))) - int(np.sum(down & (cross < 0)))
    return total


def fill_area(rings, evenodd):
    """The area SVG fills for these rings under its fill rule."""
    rings = [r for r in rings if len(r) >= 3]
    if not rings:
        return Polygon()
    polys = []
    simple = True
    for r in rings:
        p = Polygon(r)
        if not p.is_valid:
            simple = False
            break
        polys.append(p)
    if simple and len(polys) == 1:
        return polys[0]
    if simple:
        # Rings touching or crossing each other.
        edges = [p.exterior for p in polys]
        left, right = shapely.STRtree(edges).query(edges, predicate="intersects")
        simple = not bool(np.any(left < right))
    if simple:
        # Rings that don't cross: each one adds or removes by nesting depth
        # (even-odd) or by direction against its container (non-zero).
        order = sorted(range(len(polys)), key=lambda k: -polys[k].area)
        geom = Polygon()
        for k in order:
            p = polys[k]
            # A point of this ring that no ring inside it covers.
            inner = [polys[j] for j in order if j != k and p.contains(polys[j])]
            region = p.difference(unary_union(inner)) if inner else p
            pt = (region if not region.is_empty else p).representative_point()
            w = winding([rings[j] for j in order if j != k], pt.x, pt.y)
            w_in = w + (1 if Polygon(rings[k]).exterior.is_ccw else -1)
            inside = (w_in % 2 == 1) if evenodd else (w_in != 0)
            geom = geom.union(p) if inside else geom.difference(p)
        return geom
    # Rings that cross: split the plane into faces and keep each face by
    # the winding number of a point inside it.
    lines = unary_union([LineString(list(r) + [r[0]]) for r in rings])
    keep = []
    for face in polygonize(lines):
        pt = face.representative_point()
        w = winding(rings, pt.x, pt.y)
        if (w % 2 == 1) if evenodd else (w != 0):
            keep.append(face)
    return unary_union(keep) if keep else Polygon()


def color_of(value, gradients):
    if value is None or value == "none":
        return None
    value = value.strip()
    if value.startswith("url("):
        return gradients.get(value[5:-1])
    value = NAMED.get(value, value)
    if value is None:
        return None
    if re.fullmatch(r"#[0-9a-fA-F]{3}", value):
        value = "#" + "".join(ch * 2 for ch in value[1:])
    if not re.fullmatch(r"#[0-9a-fA-F]{6}", value):
        raise ValueError("colour " + value)
    return tuple(int(value[k:k + 2], 16) for k in (1, 3, 5))


def gradient_colors(root):
    """Each gradient's one colour: the mean of its stops, weighted by the
    stretch of the gradient each stands for."""
    out = {}
    for g in root.iter():
        if g.tag not in (NS + "linearGradient", NS + "radialGradient"):
            continue
        stops = [(float(s.get("offset", "0")), color_of(s.get("stop-color", "#000000"), {}))
                 for s in g.findall(NS + "stop")]
        if not stops:
            continue
        if len(stops) == 1:
            out[g.get("id")] = stops[0][1]
            continue
        acc, total = [0.0, 0.0, 0.0], 0.0
        for k, (off, col) in enumerate(stops):
            lo = (off + stops[k - 1][0]) / 2 if k > 0 else 0.0
            hi = (off + stops[k + 1][0]) / 2 if k + 1 < len(stops) else 1.0
            span = max(hi - lo, 1e-6)
            for c in range(3):
                acc[c] += col[c] * span
            total += span
        out[g.get("id")] = tuple(round(v / total) for v in acc)
    return out


def stroke_area(parts, m, el):
    width = float(el.get("stroke-width", "1"))
    scale = math.sqrt(abs(m[0] * m[3] - m[1] * m[2]))
    width *= scale
    if width <= 0:
        return Polygon()
    cap = {"round": "round", "square": "square"}.get(el.get("stroke-linecap"), "flat")
    join = {"round": "round", "bevel": "bevel"}.get(el.get("stroke-linejoin"), "mitre")
    limit = float(el.get("stroke-miterlimit", "4"))
    shapes = []
    for pts, closed in parts:
        pts = apply(m, pts)
        if closed and len(pts) >= 3:
            line = LineString(pts + [pts[0]])
        elif len(pts) >= 2:
            line = LineString(pts)
        else:
            continue
        shapes.append(line.buffer(width / 2, cap_style=cap, join_style=join, mitre_limit=limit))
    return unary_union(shapes) if shapes else Polygon()


class Flag:
    def __init__(self, root):
        self.root = root
        self.gradients = gradient_colors(root)
        self.clips = {c.get("id"): c for c in root.iter(NS + "clipPath")}
        self.layers = []  # (colour, alpha 0..1, geometry), bottom first

    def clip_geom(self, ref, m):
        node = self.clips.get(ref)
        if node is None:
            return None
        shapes = []
        for p in node.iter(NS + "path"):
            pm = mul(m, parse_transform(p.get("transform")))
            parts = subpaths(p.get("d", ""))
            rings = [apply(pm, pts) for pts, _ in parts]
            shapes.append(fill_area(rings, p.get("clip-rule", p.get("fill-rule")) == "evenodd"))
        geom = unary_union(shapes) if shapes else Polygon()
        inner = node.get("clip-path")
        if inner:
            other = self.clip_geom(inner[5:-1], m)
            if other is not None:
                geom = geom.intersection(other)
        return geom

    def walk(self, node, m, opacity, clip):
        if node.get("visibility") == "hidden":
            return
        m = mul(m, parse_transform(node.get("transform")))
        opacity *= float(node.get("opacity", "1"))
        ref = node.get("clip-path")
        if ref:
            c = self.clip_geom(ref[5:-1], m)
            if c is not None:
                clip = c if clip is None else clip.intersection(c)
        for child in node:
            tag = child.tag
            if tag in (NS + "defs", NS + "clipPath", NS + "linearGradient", NS + "radialGradient"):
                continue
            if tag == NS + "g":
                self.walk(child, m, opacity, clip)
            elif tag == NS + "path":
                self.path(child, m, opacity, clip)

    def path(self, el, m, opacity, clip):
        if el.get("visibility") == "hidden":
            return
        m = mul(m, parse_transform(el.get("transform")))
        opacity *= float(el.get("opacity", "1"))
        ref = el.get("clip-path")
        if ref:
            c = self.clip_geom(ref[5:-1], m)
            if c is not None:
                clip = c if clip is None else clip.intersection(c)
        parts = subpaths(el.get("d", ""))
        fill = color_of(el.get("fill", "#000000"), self.gradients)
        if fill is not None:
            rings = [apply(m, pts) for pts, _ in parts]
            geom = fill_area(rings, el.get("fill-rule") == "evenodd")
            self.add(fill, opacity * float(el.get("fill-opacity", "1")), geom, clip)
        stroke = color_of(el.get("stroke", "none"), self.gradients)
        if stroke is not None:
            geom = stroke_area(parts, m, el)
            self.add(stroke, opacity * float(el.get("stroke-opacity", "1")), geom, clip)

    def add(self, color, alpha, geom, clip):
        if alpha <= 0.01 or geom.is_empty:
            return
        if not geom.is_valid:
            geom = shapely.make_valid(geom)
        if clip is not None:
            geom = geom.intersection(clip)
        geom = geom.intersection(FRAME)
        if geom.is_empty or geom.area < MIN_AREA / 4:
            return
        alpha = round(alpha, 2)
        if self.layers and self.layers[-1][0] == color and self.layers[-1][1] == alpha:
            self.layers[-1] = (color, alpha, self.layers[-1][2].union(geom))
        else:
            self.layers.append((color, alpha, geom))

    def cull(self):
        """Drops what opaque layers above cover, and layers left empty."""
        out = []
        covered = Polygon()
        for color, alpha, geom in reversed(self.layers):
            visible = geom.difference(covered) if not covered.is_empty else geom
            if visible.area >= MIN_AREA:
                # Cut to what shows, with a margin under the layers above:
                # cut at their very edge, the background would show through
                # the antialiasing there.
                out.append((color, alpha, geom.intersection(visible.buffer(TOLERANCE * 2))))
            if alpha >= 1:
                covered = covered.union(geom)
        return list(reversed(out))


def polygons(geom):
    if isinstance(geom, Polygon):
        return [geom]
    if isinstance(geom, MultiPolygon):
        return list(geom.geoms)
    if hasattr(geom, "geoms"):
        return [p for g in geom.geoms for p in polygons(g)]
    return []


def ring_text(coords):
    pts = []
    for x, y in coords[:-1]:
        p = (round(x), round(y))
        if not pts or p != pts[-1]:
            pts.append(p)
    if len(pts) > 1 and pts[0] == pts[-1]:
        pts.pop()
    if len(pts) < 3:
        return ""
    head = "m %d %d l " % pts[0]
    return head + " ".join("%d %d" % p for p in pts[1:])


def drawing(geom):
    parts = ["m 0 0 m 640 480"]
    for p in polygons(geom.simplify(TOLERANCE)):
        if p.area < MIN_AREA:
            continue
        p = shapely.geometry.polygon.orient(p, 1.0)
        rings = [ring_text(list(p.exterior.coords))]
        rings += [ring_text(list(r.coords)) for r in p.interiors if Polygon(r).area >= MIN_AREA]
        parts += [r for r in rings if r]
    return " ".join(parts) if len(parts) > 1 else ""


def convert(path):
    root = ET.parse(path).getroot()
    flag = Flag(root)
    flag.walk(root, IDENTITY, 1.0, None)
    lines = []
    for (r, g, b), alpha, geom in flag.cull():
        text = drawing(geom)
        if text:
            lines.append("%02X%02X%02X %02X %s" % (b, g, r, round((1 - alpha) * 255), text))
    return lines


def main():
    src, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    failed = []
    for name in sorted(os.listdir(src)):
        if not name.endswith(".svg"):
            continue
        try:
            lines = convert(os.path.join(src, name))
        except Exception as error:  # a flag that can't be read gets a badge
            failed.append("%s: %s" % (name, error))
            continue
        if lines:
            with open(os.path.join(out, name[:-4] + ".ass"), "w") as f:
                f.write("\n".join(lines) + "\n")
    for line in failed:
        print("flags-to-ass: skipped " + line, file=sys.stderr)
    if len(failed) > 5:
        sys.exit("flags-to-ass: too many flags failed")


if __name__ == "__main__":
    main()
