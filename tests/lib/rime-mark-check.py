#!/usr/bin/env python3
"""rime-mark-check.py ROOT < MARK records — judge tests/rime-mark-test.qml's pictures.

  geometry   RimeMark.qml's plate corners equal the brand masters in
             src/assets/brand/rime-drift-symbol{,-small}.svg, corner for
             corner (drift = FAIL).
  colours    for every drawn mark: the middle of each plate is the mark's
             colour and the middle of the gap across the cut is the surface,
             within a small tolerance, where the gap is at least 3 px wide; a
             thinner gap must still show the surface through it, and the box's
             empty corners are the surface.
  live       after the accent changed, the mark shows the NEW accent.
  binding    the bar's and the About page's mark: accent == Theme.active,
             surface == Theme.background, ink == Theme.text, read back from the
             drawn items, and the picture shows the colour the rule picks.
  fallback   an accent within CIE76 dE 15 of its surface is drawn in the ink.
Prints "  ok   ..." / "  FAIL ..." lines and a summary; exit 1 on any FAIL.
"""
import json
import re
import sys
import xml.etree.ElementTree as ET

from PIL import Image

root = sys.argv[1]
recs = []
for line in sys.stdin:
    line = line.strip()
    if line:
        recs.append(json.loads(line))

passed = failed = 0


def ok(msg):
    global passed
    passed += 1
    print("  ok   " + msg)


def bad(msg):
    global failed
    failed += 1
    print("  FAIL " + msg)


VB_W, VB_H = 44.0, 36.194
NS = {"s": "http://www.w3.org/2000/svg"}


def svg_plates(path):
    ps = ET.parse(path).getroot().findall(".//s:polygon", NS)
    return [(p.get("id"), [tuple(float(v) for v in pt.split(",")) for pt in p.get("points").split()]) for p in ps]


qml = open(root + "/src/components/RimeMark.qml", encoding="utf-8").read()


def qplates(name):
    m = re.search(r"readonly property var " + name + r":\s*\[(.*?)\n\s*\]", qml, re.S)
    if not m:
        return None
    rows = re.findall(r"\[(\[[^\n]*\])\]", m.group(1))
    return [[(float(x), float(y)) for x, y in re.findall(r"\[([-\d.]+),\s*([-\d.]+)\]", row)] for row in rows]


PLATES = {}
for name, svg in (("masterPlates", "rime-drift-symbol.svg"), ("smallPlates", "rime-drift-symbol-small.svg")):
    ps = svg_plates(root + "/src/assets/brand/" + svg)
    q = qplates(name)
    PLATES[name] = q
    errs = []
    if [i for i, _ in ps] != ["top", "bottom"]:
        errs.append("the master is not two plates, top then bottom: %r" % [i for i, _ in ps])
    elif q is None or len(q) != 2:
        errs.append("RimeMark has no %s" % name)
    else:
        for (pid, pts), qpts in zip(ps, q):
            if len(pts) != len(qpts) or any(abs(a - c) > 0.002 or abs(b - d) > 0.002
                                            for (a, b), (c, d) in zip(pts, qpts)):
                errs.append("%s: master %s, RimeMark %s" % (pid, pts, qpts))
    if errs:
        for e in errs:
            bad("RimeMark %s vs src/assets/brand/%s: %s" % (name, svg, e))
    else:
        ok("RimeMark %s matches src/assets/brand/%s corner for corner" % (name, svg))


def centroid(pts):
    return (sum(x for x, _ in pts) / len(pts), sum(y for _, y in pts) / len(pts))


def gap_point(plates):
    """The middle of the gap across the cut: halfway between the midpoints of the two cut edges
    (the top plate's corners 1-2, the bottom plate's corners 3-0)."""
    t, b = plates
    m1 = ((t[1][0] + t[2][0]) / 2, (t[1][1] + t[2][1]) / 2)
    m2 = ((b[3][0] + b[0][0]) / 2, (b[3][1] + b[0][1]) / 2)
    width = abs((t[2][1] - t[1][1]) * m2[0] - (t[2][0] - t[1][0]) * m2[1] + t[2][0] * t[1][1] - t[2][1] * t[1][0]) \
        / ((t[2][0] - t[1][0]) ** 2 + (t[2][1] - t[1][1]) ** 2) ** 0.5
    return ((m1[0] + m2[0]) / 2, (m1[1] + m2[1]) / 2), width


def lab(h):
    c = [int(h.lstrip("#")[k:k + 2], 16) / 255 for k in (0, 2, 4)]
    c = [v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in c]

    def f(t):
        return t ** (1 / 3) if t > 0.008856 else 7.787 * t + 16 / 116
    x = f((0.4124 * c[0] + 0.3576 * c[1] + 0.1805 * c[2]) / 0.95047)
    y = f(0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2])
    z = f((0.0193 * c[0] + 0.1192 * c[1] + 0.9505 * c[2]) / 1.08883)
    return (116 * y - 16, 500 * (x - y), 200 * (y - z))


def delta_e(a, b):
    p, q = lab(a), lab(b)
    return sum((p[k] - q[k]) ** 2 for k in range(3)) ** 0.5


def expected_colour(accent, surface, ink):
    """The rule, restated: the accent, unless it is within CIE76 dE 15 of the surface; then the ink."""
    return accent if delta_e(accent, surface) >= 15 else ink


def rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[k:k + 2], 16) for k in (0, 2, 4))


def dist(a, b):
    return max(abs(a[k] - b[k]) for k in range(3))


def check_mark(r, label, mark_hex, surface_hex):
    """Pixel colours of one drawn mark. Returns the findings (list of str)."""
    plates = PLATES["smallPlates" if r["small"] else "masterPlates"]
    if not plates:
        return ["%s: no geometry to check against" % label]
    img = Image.open(r["file"]).convert("RGB")
    dpr = r.get("dpr", 1) or 1
    s = min(r["w"] / VB_W, r["h"] / VB_H)
    ox = r["x"] + (r["w"] - VB_W * s) / 2
    oy = r["y"] + (r["h"] - VB_H * s) / 2

    def px(u, v):  # master units -> image pixels
        return ((ox + u * s) * dpr, (oy + v * s) * dpr)

    def near(x, y, want):  # the closest any pixel of the 3x3 around (x, y) comes to `want`
        best = 999
        for X in (int(x) - 1, int(x), int(x) + 1):
            for Y in (int(y) - 1, int(y), int(y) + 1):
                if 0 <= X < img.width and 0 <= Y < img.height:
                    best = min(best, dist(img.getpixel((X, Y)), want))
        return best

    mark, surf = rgb(mark_hex), rgb(surface_hex)
    errs = []
    for name, pts in zip(("top plate", "bottom plate"), plates):
        x, y = px(*centroid(pts))
        got = img.getpixel((int(x), int(y)))
        if dist(got, mark) > 6 and near(x, y, mark) > 6:
            errs.append("%s %s at (%d,%d) is %s, want %s" % (label, name, x, y, "#%02x%02x%02x" % got, mark_hex))
    (gu, gv), gw = gap_point(plates)
    x, y = px(gu, gv)
    if gw * s * dpr >= 3:
        got = img.getpixel((int(x), int(y)))
        if dist(got, surf) > 6:
            errs.append("%s the gap at (%d,%d) is %s, want the surface %s (closed?)" % (
                label, x, y, "#%02x%02x%02x" % got, surface_hex))
    elif near(x, y, surf) > 0.6 * dist(mark, surf):
        errs.append("%s the thin gap never shows the surface (closest %d off)" % (label, near(x, y, surf)))
    for u, v in ((1.5, 1.5), (VB_W - 1.5, VB_H - 1.5)):  # outside both plates
        x, y = px(u, v)
        if dist(img.getpixel((int(x), int(y))), surf) > 24:
            errs.append("%s the empty corner at (%d,%d) is not the surface" % (label, x, y))
    return errs


plain = [r for r in recs if r["kind"] == "plain"]
if not plain:
    bad("no plain marks were drawn")
for r in plain:
    if r.get("missing"):
        bad("%s: no mark found" % r["name"])
        continue
    dark = "-dark-" in r["name"]
    bg = "#212224" if dark else "#fafafa"
    acc = "#91c2dc" if r["pass"] == 0 else "#e0457b"
    if r["accent"] != acc:
        bad("%s pass %d: the mark's accent is %s, the test set %s" % (r["name"], r["pass"], r["accent"], acc))
        continue
    want_small = min(r["w"], r["h"]) <= 24
    if r["small"] != want_small:
        bad("%s: small master %s at %d px" % (r["name"], "used" if r["small"] else "not used", r["w"]))
    if r["plates"] != [acc, acc]:
        bad("%s pass %d: plateColor() = %s, want the accent %s for both" % (r["name"], r["pass"], r["plates"], acc))
        continue
    errs = check_mark(r, "%s pass %d" % (r["name"], r["pass"]), acc, bg)
    if errs:
        for e in errs:
            bad(e)
    else:
        ok("%s%s: both plates %s, the cut open (%s master)" % (
            r["name"], " after the accent changed" if r["pass"] else "", acc, "small" if r["small"] else "full"))

for kind, what in (("bar", "the bar's mark (Left/ControlPanel)"), ("about", "the About mark (Settings → Misc)")):
    rs = [r for r in recs if r["kind"] == kind]
    if not rs:
        bad("%s was not drawn" % what)
        continue
    for r in rs:
        if r.get("missing"):
            bad("%s: no RimeMark found in %s" % (what, r["name"]))
            continue
        if not r.get("visible"):
            bad("%s (%s): the mark is not shown" % (what, r["scheme"]))
            continue
        if (r["accent"], r["surface"], r["foreground"]) != (r["themeActive"], r["themeBackground"], r["themeText"]):
            bad("%s (%s): accent %s / surface %s / ink %s, but Theme.active %s / background %s / text %s" % (
                what, r["scheme"], r["accent"], r["surface"], r["foreground"],
                r["themeActive"], r["themeBackground"], r["themeText"]))
            continue
        if r.get("accessibleName") != "Rime":
            bad("%s: accessible name %r" % (what, r.get("accessibleName")))
            continue
        want = expected_colour(r["accent"], r["surface"], r["foreground"])
        if r["plates"] != [want] * 2:
            bad("%s (%s): the plates are %s, the rule says %s (accent %s on %s, dE %.1f)" % (
                what, r["scheme"], r["plates"], want, r["accent"], r["surface"], delta_e(r["accent"], r["surface"])))
            continue
        errs = check_mark(r, "%s (%s)" % (what, r["scheme"]), want, r["surface"])
        if errs:
            for e in errs:
                bad(e)
        else:
            ok("%s (%s palette): accent = Theme.active %s on Theme.background %s (dE %.1f), drawn %s" % (
                what, r["scheme"], r["accent"], r["surface"], delta_e(r["accent"], r["surface"]), want))

# The separation rule on its own: an accent its surface swallows.
coll = [x for x in recs if x["kind"] == "collapse"]
if not coll:
    bad("the collapse case was not drawn")
for r in coll:
    if r.get("missing"):
        bad("collapse cell: no mark")
        continue
    if r["plates"] != [r["foreground"]] * 2:
        bad("an accent within dE 15 of its surface (%s on %s) is drawn as %s, not in the ink %s" % (
            r["accent"], r["surface"], r["plates"], r["foreground"]))
        continue
    errs = check_mark(r, "collapse (pass %d)" % r["pass"], r["foreground"], r["surface"])
    if errs:
        for e in errs:
            bad(e)
    else:
        ok("an accent its surface would swallow (%s on %s, dE %.1f) is drawn in the ink %s" % (
            r["accent"], r["surface"], delta_e(r["accent"], r["surface"]), r["foreground"]))

print("\nrime-mark: passed=%d failed=%d" % (passed, failed))
sys.exit(1 if failed else 0)
