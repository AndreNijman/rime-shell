#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-lockscreen-edges-test.sh — the lock screen's edges, read off the pixels.
#
#  The defect: a light frame round the lock screen on every output, about
#  48 px wide, brightest at the bottom, white with a #ffffff accent. The lock's
#  backdrop is a fallback gradient (dark at the top, Theme.active at the bottom)
#  under the blurred wallpaper. MultiEffect's default autoPaddingEnabled blurred
#  the wallpaper against transparent pixels outside the screen, so its outer
#  band faded out and the gradient showed through.
#
#  This starts the whole shell (shell.qml) on a private headless compositor,
#  with colors.json's active #ffffff and a current wallpaper of one flat
#  colour, locks it over IPC as hypridle and the keybind do, takes the
#  compositor's frame with grim and asserts that every pixel of the
#  outermost rows and columns is the blurred wallpaper's colour, read 80 px in
#  from each corner. A flat wallpaper blurs to itself, so anything else at an
#  edge is something showing through it.
#
#  The desktop's wallpaper is swww's (a stub here), so the only thing that can
#  paint the whole output in the wallpaper's dimmed colour is the lock: the
#  interior checks below are also the proof that the lock is up.
#
#  The backdrop itself must be the wallpaper as the lock dims it, (0,8,38):
#  clean edges round some other uniform fill prove nothing about the wallpaper.
#
#  Needs quickshell, grim, python3 and labwc. Without them it does not run and
#  says NOT RUN (status 0); under GitHub Actions it also raises a warning
#  annotation, because the CI runner has no quickshell and a green tick there
#  measures nothing. What CI here proves instead is
#  tests/check-lockscreen-blur-padding.sh; rime-os's NixOS VM check
#  greet-lock-edges measures the shipped lock's pixels.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"

pass=0; fail=0
ok()  { echo "  ok   $1"; pass=$((pass + 1)); }
bad() { echo "  FAIL $1${2:+  — $2}"; fail=$((fail + 1)); }
totals() { printf '\nlockscreen-edges: passed=%d failed=%d\n' "$pass" "$fail"; }

for tool in quickshell grim python3 labwc; do
    command -v "$tool" >/dev/null 2>&1 && continue
    echo "NOT RUN: $tool is not installed; nothing was measured (this is not a pass)"
    if [ -n "${GITHUB_ACTIONS:-}" ]; then
        echo "::warning title=Lock screen edges NOT RUN::$tool is not installed, so no pixel was measured. tests/check-lockscreen-blur-padding.sh is the check that ran."
    fi
    exit 0
done
for f in "$root/src/windows/Lockscreen.qml" "$root/shell.qml"; do
    [ -f "$f" ] || { echo "FATAL: this tree has no ${f#"$root/"}" >&2; exit 2; }
done

. "$here/lib/headless.sh"

qs_pid=""
cleanup() {
    [ -n "$qs_pid" ] && { kill "$qs_pid" 2>/dev/null; sleep 0.3; kill -9 "$qs_pid" 2>/dev/null; }
    headless_cleanup
    return 0
}
trap cleanup EXIT INT TERM

headless_begin
# LockedHintService tells logind; here it tells nobody.
printf '#!/usr/bin/env bash\nexit 1\n' > "$HEADLESS_W/bin/busctl"
chmod +x "$HEADLESS_W/bin/busctl"

# The GPU when there is one (as tests/visual/capture-lockscreen.sh does), so
# the shell renders the way it does on a laptop; llvmpipe otherwise.
gl_env="LIBGL_ALWAYS_SOFTWARE=1"
if [ -e /dev/dri/renderD128 ]; then export HEADLESS_WLR_RENDERER=gles2; gl_env="RIME_GL=hw"; fi
headless_start labwc 1920x1080 || { echo "SKIP: no compositor; nothing was measured"; exit 0; }

# The palette: what the shell reads at start. active #ffffff is the gradient's
# bottom colour, the one that showed as a white frame.
mkdir -p "$HOME/.cache/rime-shell"
cat > "$HOME/.cache/rime-shell/colors.json" <<'JSON'
{
    "background": "#131313",
    "active":     "#ffffff",
    "text":       "#e2e2e2",
    "subtext":    "#c6c6c6",
    "border":     "#474747",
    "iconFont":   "#d4d4d4"
}
JSON
# The wallpaper: a PNG, 1920x1080 of one colour, (40, 90, 140).
wall="$HEADLESS_W/wall.png"
python3 - "$wall" <<'PY' || exit 2
import struct, sys, zlib
w, h = 1920, 1080
def chunk(t, d):
    return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
raw = (b"\x00" + bytes((40, 90, 140)) * w) * h
with open(sys.argv[1], "wb") as f:
    f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b""))
PY

# The current wallpaper, as WallpaperService records it.
printf '{"currentWall":"%s","wallpaperDir":"~/Pictures/Wallpapers","scheme":"content"}' "$wall" \
    > "$HOME/.config/rime-shell/src/user_data/wallpaper.json"

log="$HEADLESS_W/shell.log"
( cd "$root" && exec env "$gl_env" quickshell -p "$root/shell.qml" ) > "$log" 2>&1 &
qs_pid=$!
for _ in $(seq 1 120); do grep -q "Configuration Loaded" "$log" && break; sleep 0.25; done
grep -q "Configuration Loaded" "$log" || { bad "the shell started" "$(tail -3 "$log")"; totals; exit 1; }
sleep 2
quickshell -p "$root/shell.qml" ipc call lockscreen lock >/dev/null 2>&1 \
    || { bad "the lock was asked for over IPC"; totals; exit 1; }
# The pour that brings the lock in is under a second (Motion.hero, 640 ms).
sleep 3

frame="$HEADLESS_W/frame.ppm"
grim -t ppm "$frame" 2>"$HEADLESS_W/grim.log" || {
    bad "grim read the locked output" "$(head -c 300 "$HEADLESS_W/grim.log")"; totals; exit 1; }
# RIME_LOCK_EDGES_FRAME=<path>: keep the measured frame (PPM) for a person to look at.
if [ -n "${RIME_LOCK_EDGES_FRAME:-}" ]; then
    cp "$frame" "$RIME_LOCK_EDGES_FRAME" || {
        bad "the frame was saved to $RIME_LOCK_EDGES_FRAME"; totals; exit 1; }
fi

M="$(python3 - "$frame" <<'PY'
import re, sys
data = open(sys.argv[1], "rb").read()
# The header ends at the ONE whitespace byte after maxval; the pixels may start
# with bytes that are themselves whitespace (10 is a newline), so no split().
m = re.match(rb"P6\s+(\d+)\s+(\d+)\s+255\s", data)
assert m, data[:20]
w, h = int(m.group(1)), int(m.group(2))
px = data[m.end():]
assert len(px) == 3 * w * h, (len(px), w, h)
def at(x, y):
    i = 3 * (y * w + x)
    return tuple(px[i:i + 3])
inner = [at(80, 80), at(w - 81, 80), at(80, h - 81), at(w - 81, h - 81)]
ref = inner[0]
spread = max(abs(a - b) for p in inner for a, b in zip(p, ref))
def worst(points):
    d, where = -1, None
    for (x, y) in points:
        p = at(x, y)
        e = max(abs(a - b) for a, b in zip(p, ref))
        if e > d:
            d, where = e, (x, y, p)
    return d, where
print(f"size {w}x{h} ref {ref[0]} {ref[1]} {ref[2]} spread {spread}")
# Not where Drift's two black plates meet the edge (Lockscreen.qml: 190 px at
# the top, 404 at the bottom, a 10 px curve either side). Those are black.
def beside(y, half):
    return [(x, y) for x in range(w) if abs(x - w / 2) > half]
plates = all(at(w // 2 + dx, y) == (0, 0, 0) for y, half in ((0, 90), (h - 1, 195)) for dx in (-half, 0, half))
print(f"plates {'black' if plates else 'missing'}")
for k, pts in (("top",    beside(0, 107)),
               ("bottom", beside(h - 1, 214)),
               ("left",   [(0, y) for y in range(h)]),
               ("right",  [(w - 1, y) for y in range(h)])):
    d, (x, y, p) = worst(pts)
    print(f"edge {k} {d} {x},{y} {p[0]},{p[1]},{p[2]}")
PY
)" || { bad "the frame could be read"; totals; exit 1; }
printf '%s\n' "$M" | sed 's/^/      /'

# "size WxH ref R G B spread S": line() drops the leading "size ", so the
# fields are the size, the label ref, three numbers, the label spread, a number.
line() { printf '%s\n' "$M" | sed -n "s/^$1 //p" | head -1; }
read -r _ l_ref r g b l_spread spread <<<"$(line size)"
# Labels where they belong and numbers where numbers belong, or nothing below
# is judged: a changed summary line must fail here, not compare a label.
parsed=1
[ "$l_ref $l_spread" = "ref spread" ] || parsed=0
for v in "$r" "$g" "$b" "$spread"; do case "$v" in ''|*[!0-9]*) parsed=0 ;; esac; done
[ "$parsed" = 1 ] || { bad "the measurement's summary line parses" "$(line size)"; totals; exit 1; }

# The fallback gradient runs from near-black at the top to #ffffff at the
# bottom: had it painted these points, the top and bottom pairs would differ by
# far more than 3, and the colour would not be the wallpaper's blue.
[ "$spread" -le 3 ] && ok "the blurred wallpaper painted the backdrop ($r,$g,$b, spread $spread)" \
    || bad "the blurred wallpaper painted the backdrop" "interior points differ by $spread"
[ "$b" -gt "$r" ] && ok "the backdrop is the wallpaper's hue (blue $b > red $r)" \
    || bad "the backdrop is the wallpaper's hue" "($r,$g,$b)"
# And it is THIS wallpaper as the lock dims it: (40,90,140) through brightness
# -0.30, saturation -0.10 and the 0.35 black scrim reads (0,8,38), on a GPU and
# on llvmpipe. Any other uniform fill would have clean edges too.
near() { local d=$(( $1 - $2 )); [ "${d#-}" -le 6 ]; }
if near "$r" 0 && near "$g" 8 && near "$b" 38; then
    ok "the backdrop is the wallpaper as the lock dims it (($r,$g,$b) within 6 of (0,8,38))"
else
    bad "the backdrop is the wallpaper as the lock dims it" "($r,$g,$b), want (0,8,38) within 6"
fi

[ "$(line plates)" = black ] && ok "Drift's two plates meet the top and bottom edges in black" \
    || bad "Drift's two plates meet the top and bottom edges in black" "$(line plates)"

for e in top bottom left right; do
    read -r d xy p <<<"$(line "edge $e")"
    case "$d" in ''|*[!0-9]*) bad "the $e edge's measurement parses" "$(line "edge $e")"; continue ;; esac
    if [ "$d" -le 4 ]; then
        ok "$e edge: every pixel within 4 levels of the backdrop (worst $d)"
    else
        bad "$e edge: every pixel within 4 levels of the backdrop" "worst $d at $xy, ($p)"
    fi
done

totals
[ "$fail" -eq 0 ]
