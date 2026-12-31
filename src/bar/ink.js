// ─── ink.js ──────────────────────────────────────────────────────────────────
// Black or white: what the new top bar writes with on a piece of wallpaper.
// Pure, so node checks it on the shipped wallpapers (tests/bar-ink-test.js).
//
// The bar's sides have no background, so their ink is chosen from the picture
// behind them. Not from its average: a mean says a black-and-white checker is
// grey. Each ink is judged by its worst tenth, the places it reads least
// well, and the better of the two wins. A soft shade of the opposite kind
// lies under it, and a stronger one where the picture is busy.
// ─────────────────────────────────────────────────────────────────────────────

var DARK = "#080808", LIGHT = "#FFFFFF";
var DARK_L = 0.0024;    // DARK's luminance

function channel(v) { return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4); }

// `rgba`: bytes, four a pixel (CanvasImageData.data). `w`, `h`: its size.
// from, to: the columns to judge. Returns {dark, busy, worst}: `worst` is the
// chosen ink's contrast in its worst tenth, before any shade.
function judge(rgba, w, h, from, to) {
    var L = [];
    for (var y = 0; y < h; y++)
        for (var x = Math.max(0, from); x < Math.min(w, to); x++) {
            var o = (y * w + x) * 4;
            L.push(0.2126 * channel(rgba[o] / 255) + 0.7152 * channel(rgba[o + 1] / 255) + 0.0722 * channel(rgba[o + 2] / 255));
        }
    if (L.length === 0) return UNKNOWN;
    L.sort(function (a, b) { return a - b; });
    var q = Math.floor(L.length / 10), lo = L[q], hi = L[L.length - 1 - q];
    var dark = (lo + 0.05) / (DARK_L + 0.05), light = 1.05 / (hi + 0.05), worst = Math.max(dark, light);
    var span = (hi + 0.05) / (lo + 0.05);
    return { dark: dark > light, busy: worst < 4.5 || span > 1.8 && worst < 7, worst: worst };
}
// A picture that could not be read: white on a strong shade is right most often.
var UNKNOWN = { dark: false, busy: true, worst: 1 };

// How wide the shade behind a group `g` wide in the middle is: whole under all of it
// (it fades over a fifth at each end, BarShade.qml), `k` the output's scale.
function middle(g, k) { return Math.max(g + 220 * k, (g + 24 * k) / 0.6); }

// The shade's strength: at the screen's edge, half way down, and at its end.
function shade(j) {
    if (!j.busy && j.worst >= 7) return [0.08, 0.04, 0];    // it reads as it is: more would show as a patch
    if (j.dark) return j.busy ? [0.65, 0.45, 0] : [0.24, 0.12, 0];
    return j.busy ? [0.74, 0.54, 0] : [0.30, 0.14, 0];
}

// The part of a picture `iw` × `ih` that ends up behind a strip `sh` tall at
// the top of an output `w` × `h`, with the picture filling the output and
// cropped evenly, as the wallpaper is.
function strip(iw, ih, w, h, sh) {
    var k = Math.max(w / iw, h / ih);
    return { x: (iw - w / k) / 2, y: (ih - h / k) / 2, w: w / k, h: sh / k };
}

if (typeof module !== "undefined" && module.exports)
    module.exports = { DARK: DARK, LIGHT: LIGHT, UNKNOWN: UNKNOWN, channel: channel, judge: judge, shade: shade, middle: middle, strip: strip };
