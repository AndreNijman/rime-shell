// ─── dimming.js ──────────────────────────────────────────────────────────────
// How dark somebody's own wallpaper has to be made, and where. White words stand
// on it at the top (the date, the clock) and at the bottom (the icons' names, the
// home bar): there the brightest twentieth of each band goes down to a luminance
// of 0.30, on which white stands out 3 to 1. A part that is dark enough is left
// alone, and so is the middle. Asked by node too (tests/mobile-logic-test.js).
// ─────────────────────────────────────────────────────────────────────────────
var BANDS = 15, BRIGHT = 0.30;
function worded(band) { return band < 6 || band > 8; }

function luminance(r, g, b) {
    function lin(v) { v /= 255; return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4); }
    return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b);
}
// The black, 0 to 1, that brings a luminance down to that. It is laid over the
// colour as it is stored, not as light, hence the root.
function black(l) { return l <= BRIGHT ? 0 : 1 - (1.055 * Math.pow(BRIGHT, 1 / 2.4) - 0.055) / (1.055 * Math.pow(l, 1 / 2.4) - 0.055); }

// data: RGBA bytes of a small copy, w by h. Out: the black at each edge between
// the bands, the top and the bottom included; between them it runs evenly.
function edges(data, w, h) {
    var need = [], out = [];
    for (var b = 0; b < BANDS; b++) {
        var all = [];
        for (var y = Math.floor(b * h / BANDS); y < Math.floor((b + 1) * h / BANDS); y++)
            for (var x = 0; x < w; x++) { var i = 4 * (y * w + x); all.push(luminance(data[i], data[i + 1], data[i + 2])); }
        all.sort(function (p, q) { return q - p; });
        need.push(worded(b) ? black(all[Math.floor(all.length / 20)] || 0) : 0);
    }
    for (b = 0; b <= BANDS; b++) out.push(Math.round(1000 * Math.max(need[b - 1] || 0, need[b] || 0)) / 1000);
    return out;
}

if (typeof module !== "undefined") module.exports = { BANDS: BANDS, edges: edges, luminance: luminance };
