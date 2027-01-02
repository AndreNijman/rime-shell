#!/usr/bin/env python3
"""photo-files.py <rime-photo> <empty folder>: is what a photo is kept as what it says it is?

A burst of a drawn picture is developed, and the files are read by nothing of
Rime's: a DNG has to give back the sensor's own numbers, and a JPEG its map of
how much brighter the lights were."""
import array, json, math, os, struct, subprocess, sys

photo, folder = sys.argv[1:3]
W, H, BLACK = 256, 192, 64
STRIDE = W // 4 * 5
failed = []


def check(good, what):
    print(("  PASS  " if good else "  FAIL  ") + what)
    if not good:
        failed.append(what)


# ── a burst: a slope of light with a lamp in it, seen three times ───────────
frame = array.array("H", bytes(W * H * 2))
for y in range(H):
    for x in range(W):
        c = "RGGB"[(y & 1) * 2 + (x & 1)]
        v = 900 * (x / W) ** 2 * (0.4 + 0.6 * y / H) * {"R": 0.6, "G": 1, "B": 0.5}[c]
        if (x - 200) ** 2 + (y - 60) ** 2 < 300:
            v = 5000
        frame[y * W + x] = min(1023, int(BLACK + v + (x * 7 + y * 13) % 5))
packed = bytearray(STRIDE * H)
for y in range(H):
    for i in range(W // 4):
        p = frame[y * W + i * 4: y * W + i * 4 + 4]
        packed[y * STRIDE + i * 5: y * STRIDE + i * 5 + 5] = bytes([v >> 2 for v in p] + [sum((v & 3) << 2 * k for k, v in enumerate(p))])
burst = os.path.join(folder, "burst")
os.mkdir(burst)
for i in range(3):
    with open(f"{burst}/{i}.raw", "wb") as f:
        f.write(packed)
about = {
    "version": 1, "width": W, "height": H, "stride": STRIDE, "format": "raw10", "cfa": "RGGB", "white": 1023, "black": [BLACK] * 4,
    "wb": [1.8, 1, 2], "ccm": [1.6, -0.4, -0.2, -0.3, 1.6, -0.3, 0, -0.6, 1.6], "rotate": 90, "crop": [0, 0.125, 1, 0.75],
    "shading": {"width": 3, "height": 3, "gains": [1.6 if n != 4 else 1 for n in range(9) for _ in range(4)]},
    "lens": {"make": "Test", "model": "Lens", "focal": 5.4, "focal35": 24, "fnumber": 1.9, "base_iso": 50},
    "taken_ms": 1767225600000, "zone_minutes": 480, "frames": [{"file": f"{i}.raw", "exposure_us": 10000, "gain": 2} for i in range(3)],
}
with open(f"{burst}/burst.json", "w") as f:
    json.dump(about, f)


def develop(ending, *more):
    out = os.path.join(folder, "photo." + ending)
    subprocess.run([photo, "develop", burst, "--photo", out, *more], check=True, stdout=subprocess.DEVNULL)
    return out


# ── reading a TIFF, and its lossless JPEG tiles ─────────────────────────────
SIZES = {1: ("B", 1), 2: ("c", 1), 3: ("H", 2), 4: ("I", 4), 5: ("II", 8), 7: ("B", 1), 10: ("ii", 8), 12: ("d", 8)}


def directory(d, at):
    tags = {}
    count = struct.unpack_from("<H", d, at)[0]
    for i in range(count):
        tag, kind, n = struct.unpack_from("<HHI", d, at + 2 + i * 12)
        form, size = SIZES[kind]
        place = at + 2 + i * 12 + 8
        if n * size > 4:
            place = struct.unpack_from("<I", d, place)[0]
        v = struct.unpack_from("<" + form * n, d, place)
        tags[tag] = [v[k] / v[k + 1] for k in range(0, len(v), 2)] if kind in (5, 10) else b"".join(v) if kind == 2 else list(v)
    return tags


def unpack(t):
    """A tile's numbers, row by row, its parts side by side."""
    at, codes = 2, {}
    while True:
        kind, size = t[at + 1], struct.unpack_from(">H", t, at + 2)[0]
        if kind == 0xC4:
            counts, k, code = t[at + 5:at + 21], at + 21, 0
            for bits, many in enumerate(counts, 1):
                for _ in range(many):
                    codes[bits, code] = t[k]
                    code, k = code + 1, k + 1
                code <<= 1
        elif kind == 0xC3:
            deep, h, w, parts = struct.unpack_from(">BHHB", t, at + 4)
        at += 2 + size
        if kind == 0xDA:
            break
    body = t[at:-2].replace(b"\xff\x00", b"\xff")
    bits, left, place = 0, 0, 0
    out = array.array("H", bytes(w * h * parts * 2))
    # The longest code is 16, and as many bits follow it.
    quick = {}
    for (n, code), size in codes.items():
        for low in range(1 << (16 - n)):
            quick[code << (16 - n) | low] = (n, size)
    row = w * parts
    for i in range(row * h):
        while left < 32:
            bits, left, place = (bits << 8 | (body[place] if place < len(body) else 0xFF)) & 0xFFFFFFFFFF, left + 8, place + 1
        n, size = quick[bits >> (left - 16) & 0xFFFF]
        left -= n
        d = 0
        if size:
            d = bits >> (left - size) & (1 << size) - 1
            left -= size
            if d < 1 << (size - 1):
                d -= (1 << size) - 1
        x = i % row
        out[i] = (out[i - parts] if x >= parts else out[i - row] if i >= row else 1 << (deep - 1)) + d & 0xFFFF
    return out, w, h, parts


def raw(path):
    with open(path, "rb") as f:
        d = f.read()
    first = directory(d, struct.unpack_from("<I", d, 4)[0])
    inner = directory(d, first[0x014A][0])
    preview = d[first[0x0111][0]:first[0x0111][0] + first[0x0117][0]]
    o = inner[0x0144][0]
    return first, inner, preview, unpack(d[o:o + inner[0x0145][0]])


jpeg = develop("jpg", "--dng", f"{folder}/merged.dng")
develop("jpg", "--raw", f"{folder}/sensor.dng")

first, inner, preview, (v, w, _, parts) = raw(f"{folder}/sensor.dng")
check(all(v[y * w * parts + x] == frame[y * W + x] for y in range(H) for x in range(W)), "a DNG of one frame holds the sensor's own numbers")
check(inner[0x828E] == [0, 1, 1, 2] and inner[0xC61A] == [BLACK] * 4 and inner[0xC61D] == [1023], "and says which colour is where, what is black and what is white")
check([inner[0x0100][0], inner[0x0101][0]] == [W, H] and all(abs(a - b) < 1e-6 for a, b in zip(inner[0xC7B5], [0.125, 0, 0.875, 1])), "all of the sensor is in it, and the shape is only noted")
high, wide = struct.unpack_from(">HH", preview, preview.find(b"\xff\xc0") + 5)
check((wide, high) == (256, 144) and first[0x0112] == [6], "a small picture is in front, lying as the raw one does")

first, inner, _, (v, w, _, parts) = raw(f"{folder}/merged.dng")
# In the middle, where the lens takes nothing away: what the sensor saw, less what is black.
table = inner[0xC618]
x, y = 130, 96
got = [table[v[(y * w + x) * 3 + c]] / 65535 for c in range(3)]
want = [900 * (x / W) ** 2 * (0.4 + 0.6 * y / H) * k / (1023 - BLACK) for k in (0.6, 1, 0.5)]
check(parts == 3 and all(abs(a / got[1] - b / want[1]) < 0.06 for a, b in zip(got, want)), "a DNG of the merged light keeps its colours")
lamp = [table[v[(60 * w + 200) * 3 + c]] / 65535 for c in range(3)]
balanced = [a * b for a, b in zip(lamp, (1.8, 1, 2))]
check(max(balanced) / min(balanced) < 1.1, "a lamp that filled the sensor is white in it, not pink")
check(inner[0x0100][0] / inner[0x0101][0] == W / H and abs(first[0xC628][0] - 1 / 1.8) < 1e-3 and len(first[0xC621]) == 9 and first[0xC761][0] > 0, "with its white, its colours and its noise")

with open(jpeg, "rb") as f:
    d = f.read()
at = d.find(b"MPF\0") + 4
# Its header, three entries and an end; then sixteen bytes about each picture: what it is, how long, and where.
long, second = struct.unpack_from(">II", d, at + 8 + 42 + 16 + 4) if at > 4 else (0, 0)
second += at
check(long and d[second:second + 2] == b"\xff\xd8" and second + long == len(d) and b"hdrgm:GainMapMax" in d[second:], "the JPEG has its brighter lights behind it, where it says")

kinds = json.loads(subprocess.run([photo, "formats"], check=True, capture_output=True).stdout)
if len(kinds) < 4:
    print("  SKIP  this rime-photo has no " + " or ".join({"heic", "avif", "jxl"} - set(kinds)))
for kind in kinds[1:]:
    out = develop(kind)
    subprocess.run([photo, "show", out, f"{folder}/{kind}.jpg", "96"], check=True)
    raws = [subprocess.run(["ffmpeg", "-v", "error", "-i", p, "-vf", "scale=8:8:flags=area", "-pix_fmt", "rgb24", "-f", "rawvideo", "-"], check=True, capture_output=True).stdout for p in (jpeg, f"{folder}/{kind}.jpg")]
    worst = max(abs(a - b) for a, b in zip(*raws))
    check(len(raws[0]) == 192 and worst < 12, f"{kind} shows the same picture")

# What looks are like, by what they do to greys and to colours. rime-photo also keeps and reads each one on the way.
def table(change):
    path = f"{folder}/table.cube"
    with open(path, "w") as f:
        f.write("LUT_3D_SIZE 9\n")
        for b in range(9):
            for g in range(9):
                for r in range(9): f.write("%.5f %.5f %.5f\n" % tuple(min(max(v, 0), 1) for v in change(r / 8, g / 8, b / 8)))
    return path
def kinds(look): return subprocess.run([photo, "kinds", look], check=True, capture_output=True, text=True).stdout.split("\n")[0].split(" ", 1)[1:]
grey = lambda r, g, b: 0.3 * r + 0.6 * g + 0.1 * b
for what, change, want in (
    ("nothing", lambda r, g, b: (r, g, b), []), ("grey", lambda r, g, b: (grey(r, g, b),) * 3, ["mono"]), ("sepia", lambda r, g, b: (grey(r, g, b) * 1.1, grey(r, g, b), grey(r, g, b) * 0.8), ["mono"]),
    ("warmer", lambda r, g, b: (r * 1.06, g, b * 0.85), ["warm"]), ("colder", lambda r, g, b: (r * 0.88, g, b * 1.08), ["cool"]), ("paler", lambda r, g, b: tuple(0.14 + 0.8 * v for v in (r, g, b)), ["faded"]),
    ("stronger", lambda r, g, b: tuple(grey(r, g, b) + 1.5 * (v - grey(r, g, b)) for v in (r, g, b)), ["vivid"]), ("weaker", lambda r, g, b: tuple(grey(r, g, b) + 0.4 * (v - grey(r, g, b)) for v in (r, g, b)), ["muted"]),
):
    said = kinds(table(change))
    check(said == want, f"a look that makes things {what} is {want or 'of no kind'}: {said}")
check(kinds("ink") == ["mono"] and kinds("fjord") == ["cool"], "and the built-in ones")

print(f"photo-files: failed={len(failed)}")
sys.exit(1 if failed else 0)
