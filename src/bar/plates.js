// ─── plates.js ───────────────────────────────────────────────────────────────
// The geometry of the new top bar's plates: the black shapes in its middle that
// hold the clock, music on its left and one other activity on its right. Pure
// functions, so node checks them (tests/bar-plates-test.js); BarPlates.qml
// feeds them three spring values a frame and draws the path they return.
//
// One set of rules, three shapes:
//   drift  hangs from the screen's top edge and curves into it; a plate beside
//          the clock is parted from it by a cut at 30 degrees.
//   floe   separate rounded plates, floating just below the edge.
//   thaw   no plate at rest: the content stands on the wallpaper. What opens
//          is drift's plate.
//
// ── The whole group is centred ───────────────────────────────────────────────
// Not the clock: the group. Every edge below is worked out from the three
// widths and the output's middle in one go, so the group's middle IS the
// output's middle whatever the springs are doing, and a plate that arrives
// moves the clock aside by half its own width on the way.
//
// Sizes are at factor 1; callers scale them. No `.pragma library`: node reads
// this file too.
// ─────────────────────────────────────────────────────────────────────────────

var CUT = Math.tan(Math.PI / 6);

// h, y: the plates' height and distance from the edge. gap: between two plates.
// pad: beside an activity's content; clockPad: beside the clock. flare: the
// concave corner where a plate meets the screen's edge. r: its bottom corners.
var STYLES = {
    drift: { h: 36, y: 0, gap: 5, pad: 22, clockPad: 22, cut: CUT, flare: 10, r: 12, solid: true },
    floe:  { h: 30, y: 6, gap: 7, pad: 14, clockPad: 18, cut: 0, flare: 0, r: 15, solid: true },
    thaw:  { h: 36, y: 0, gap: 0, pad: 9, clockPad: 9, cut: 0, flare: 10, r: 12, solid: false }
};
function style(name) { return STYLES.hasOwnProperty(name) ? STYLES[name] : STYLES.drift; }

// The room a side plate takes from the group, its gap included: what its spring
// travels to. 0 when it holds nothing.
function room(s, content, k) { return content > 0 ? content + (2 * s.pad + s.gap) * k : 0; }

// Where every plate is. `mid` is the output's middle, `clock` the clock plate's
// width, `left` and `right` the room the side plates take right now (from 0 to
// room()), `k` the output's scale factor.
// Returns the plates that are there, in drawing order: {id, l, r, cutL, cutR, flareL, flareR}.
function layout(s, mid, clock, left, right, k) {
    var L = Math.max(0, left), R = Math.max(0, right);
    var x0 = mid - (L + clock + R) / 2, x1 = x0 + L, x2 = x1 + clock, x3 = x2 + R;
    // How far a side plate has come out: its gap and its cut open and the
    // clock's own shoulder folds away with it, so there is one movement and
    // not three, and no moment when room is taken that nothing is drawn in.
    function out(w) { return Math.min(1, w / ((2 * s.pad + s.gap) * k)); }
    var oL = out(L), oR = out(R), f = s.flare * k, plates = [];
    if (L > 0) plates.push({ id: "left", l: x0, r: x1 - s.gap * k * oL, cutL: 0, cutR: s.cut * oL, flareL: f, flareR: 0 });
    if (R > 0) plates.push({ id: "right", l: x2 + s.gap * k * oR, r: x3, cutL: s.cut * oR, cutR: 0, flareL: 0, flareR: f });
    plates.push({ id: "clock", l: x1, r: x2, cutL: s.cut * oL, cutR: s.cut * oR, flareL: f * (1 - oL), flareR: f * (1 - oR) });
    return { x0: x0, x1: x1, x2: x2, x3: x3, plates: plates };
}

// One plate as an SVG path. `h` its height, `y` its top, `bar` the bar's own
// height (a cut runs over that and is straight below it), `r` the bottom
// corners. A plate at y 0 hangs from the edge; any other is round all over.
function path(p, y, h, bar, r) {
    var l = p.l, rt = p.r, w = rt - l;
    if (h < 1 || w < 0.5) return "";
    var R = Math.min(r, h / 2, w / 2);
    function n(v) { return (Math.round(v * 100) / 100).toString(); }
    function pt(a, b) { return n(a) + " " + n(b); }
    if (y > 0)
        return "M" + pt(l + R, y) + "H" + n(rt - R) + "Q" + pt(rt, y) + " " + pt(rt, y + R)
             + "V" + n(y + h - R) + "Q" + pt(rt, y + h) + " " + pt(rt - R, y + h)
             + "H" + n(l + R) + "Q" + pt(l, y + h) + " " + pt(l, y + h - R)
             + "V" + n(y + R) + "Q" + pt(l, y) + " " + pt(l + R, y) + "Z";
    var m = Math.min(h, bar) / 2;
    function X(b, c, at) { return b + (m - Math.min(at, 2 * m)) * c; }
    // The corner at a cut is tighter: a wide one would leave a notch in the gap.
    function corner(c) { return c > 0 ? R + (R / 2 - R) * Math.min(1, c / CUT) : R; }
    var fl = Math.min(p.flareL, h / 2), fr = Math.min(p.flareR, h / 2), a = corner(p.cutL), b = corner(p.cutR);
    return "M" + pt(X(l, p.cutL, 0) - fl, 0) + "H" + n(X(rt, p.cutR, 0) + fr)
         + "Q" + pt(X(rt, p.cutR, 0), 0) + " " + pt(X(rt, p.cutR, fr), fr)
         + "L" + pt(X(rt, p.cutR, h - b), h - b)
         + "Q" + pt(X(rt, p.cutR, h), h) + " " + pt(X(rt, p.cutR, h) - b, h)
         + "H" + n(X(l, p.cutL, h) + a)
         + "Q" + pt(X(l, p.cutL, h), h) + " " + pt(X(l, p.cutL, h - a), h - a)
         + "L" + pt(X(l, p.cutL, fl), fl)
         + "Q" + pt(X(l, p.cutL, 0), 0) + " " + pt(X(l, p.cutL, 0) - fl, 0) + "Z";
}

// Every plate of a group as one path.
function group(s, g, k) {
    var d = "";
    for (var i = 0; i < g.plates.length; i++) d += path(g.plates[i], s.y * k, s.h * k, 36 * k, s.r * k);
    return d;
}

if (typeof module !== "undefined" && module.exports)
    module.exports = { CUT: CUT, STYLES: STYLES, style: style, room: room, layout: layout, path: path, group: group };
