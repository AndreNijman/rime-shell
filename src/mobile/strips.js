// ─── strips.js ───────────────────────────────────────────────────────────────
// The colour an app has along an edge, for the shell's strip beside it. Plain
// functions, so node can ask them too (tests/mobile-logic-test.js).
// ─────────────────────────────────────────────────────────────────────────────

var NEAR = 24;      // this far off per channel is still the same colour

var SIDE = 8;       // pixels at each end of a row: a card on a page stands further in than that

// A row of pixels, "r g b r g b ...": "#rrggbb", the colour at both its ends, where
// a page shows beside its cards, or else what most of it is. "" for a picture or
// anything else that has none.
function edge(text) {
    var v = String(text).trim().split(/\s+/).map(Number), n = Math.floor(v.length / 3);
    if (n < 8 || v.some(function (x) { return !(x >= 0 && x <= 255); })) return "";
    var all = [];
    for (var i = 0; i < n; i++) all.push(v.slice(i * 3, i * 3 + 3));
    return colour(all.slice(0, SIDE).concat(all.slice(-SIDE)), 1) || colour(all, 2 / 3);
}
// The middle one of some pixels, if `part` of them are near it.
function colour(all, part) {
    var mid = [0, 1, 2].map(function (c) { return all.map(function (p) { return p[c]; }).sort(function (a, b) { return a - b; })[all.length >> 1]; });
    var same = all.filter(function (p) { return mid.every(function (m, c) { return Math.abs(p[c] - m) <= NEAR; }); }).length;
    return same < all.length * part ? "" : "#" + mid.map(function (m) { return (m < 16 ? "0" : "") + m.toString(16); }).join("");
}

// Whether what is written on it (r, g, b from 0 to 1) has to be dark: where black
// and white stand out from it equally.
function light(r, g, b) {
    function f(x) { return x <= 0.04045 ? x / 12.92 : Math.pow((x + 0.055) / 1.055, 2.4); }
    return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b) > 0.179;
}

if (typeof module !== "undefined") module.exports = { edge: edge, light: light };
