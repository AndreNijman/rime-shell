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

// ── The one outline ──────────────────────────────────────────────────────────
// Every black shape of the bar is drawn by this: four corners and four sides.
// A side is a single arc that swells by `bow` (its spring's speed, bulge()) and
// is straight at rest; a corner is fitted to the two arcs it joins, so there is
// no kink at any moment. Where the shape hangs from the screen's edge, `fl` and
// `fr` say how far its left and right side flow outwards into that edge; null
// is an ordinary round corner.
//   P    corners: top left, top right, bottom right, bottom left
//   bow  how far each side swells: top, right, bottom, left
//   rad  the corners' radii, in P's order
function shape(P, bow, rad, fl, fr) {
    function n(v) { return (Math.round(v * 100) / 100).toString(); }
    function pt(p) { return n(p[0]) + " " + n(p[1]); }
    var E = [];
    for (var i = 0; i < 4; i++) {
        var a = P[i], b = P[(i + 1) % 4], dx = b[0] - a[0], dy = b[1] - a[1], L = Math.hypot(dx, dy) || 1;
        E.push({ a: a, b: b, L: L, c: [(a[0] + b[0]) / 2 + dy / L * 2 * bow[i], (a[1] + b[1]) / 2 - dx / L * 2 * bow[i]] });
    }
    // On side `e`: the point at t, the control point of its piece s..t, its direction at t.
    function at(e, t) { return [0, 1].map(function (k) { return (1 - t) * (1 - t) * e.a[k] + 2 * t * (1 - t) * e.c[k] + t * t * e.b[k]; }); }
    function sub(e, s, t) { return [0, 1].map(function (k) { return (1 - s) * (1 - t) * e.a[k] + ((1 - s) * t + s * (1 - t)) * e.c[k] + s * t * e.b[k]; }); }
    function tan(e, t) { return [0, 1].map(function (k) { return 2 * (1 - t) * (e.c[k] - e.a[k]) + 2 * t * (e.b[k] - e.c[k]); }); }
    // Where the line through p along u crosses the one through q along v.
    function meet(p, u, q, v) {
        var d = u[0] * v[1] - u[1] * v[0];
        if (Math.abs(d) < 1e-6) return [(p[0] + q[0]) / 2, (p[1] + q[1]) / 2];
        var k = ((q[0] - p[0]) * v[1] - (q[1] - p[1]) * v[0]) / d;
        return [p[0] + u[0] * k, p[1] + u[1] * k];
    }
    function R(i, e) { return Math.min(0.499, rad[i] / e.L); }
    function corner(e, t, f, s) { return "Q" + pt(meet(at(e, t), tan(e, t), at(f, s), tan(f, s))) + " " + pt(at(f, s)); }
    var T = E[0], Ri = E[1], Bo = E[2], Le = E[3], hangsL = fl !== null, hangsR = fr !== null;
    var s1 = hangsR ? Math.min(0.6, fr / Ri.L) : R(1, Ri), e1 = 1 - R(2, Ri), s2 = R(2, Bo), e2 = 1 - R(3, Bo), s3 = R(3, Le);
    var e3 = 1 - (hangsL ? Math.min(0.6, fl / Le.L) : R(0, Le)), d, x;
    if (hangsR) {
        x = meet(at(Ri, s1), tan(Ri, s1), [0, P[1][1]], [1, 0]);
        d = pt([x[0] + fr, P[1][1]]) + "Q" + pt(x) + " " + pt(at(Ri, s1));
    } else d = pt(at(T, 1 - R(1, T))) + corner(T, 1 - R(1, T), Ri, s1);
    d += "Q" + pt(sub(Ri, s1, e1)) + " " + pt(at(Ri, e1)) + corner(Ri, e1, Bo, s2)
       + "Q" + pt(sub(Bo, s2, e2)) + " " + pt(at(Bo, e2)) + corner(Bo, e2, Le, s3)
       + "Q" + pt(sub(Le, s3, e3)) + " " + pt(at(Le, e3));
    if (hangsL) {
        x = meet(at(Le, e3), tan(Le, e3), [0, P[0][1]], [1, 0]);
        return "M" + pt([x[0] - fl, P[0][1]]) + "L" + d + "Q" + pt(x) + " " + pt([x[0] - fl, P[0][1]]) + "Z";
    }
    var t0 = R(0, T), t1 = 1 - R(1, T);
    if (hangsR) return "M" + pt(at(T, t0)) + "L" + d + corner(Le, e3, T, t0) + "Z";
    return "M" + pt(at(T, t0)) + "Q" + pt(sub(T, t0, t1)) + " " + d + corner(Le, e3, T, t0) + "Z";
}

// How far a side swells at speed `v`: `k` px per px/s at first, never past
// `lo` (inwards, negative) or `hi`.
function bulge(v, k, lo, hi) {
    var x = v * k;
    return x > 0 ? hi * (1 - Math.exp(-x / Math.max(0.01, hi))) : lo * (1 - Math.exp(-x / Math.min(-0.01, lo)));
}

// One plate as an SVG path. `h` its height, `y` its top, `bar` the bar's own
// height, `r` the bottom corners, `vh` how fast its height is changing.
function path(p, y, h, bar, r, vh) {
    var w = p.r - p.l, k = bar / 36;
    if (h < 1 || w < 0.5) return "";
    // The slanted cut belongs to the low bar; it straightens as a plate grows.
    var low = Math.max(0, Math.min(1, (62 * k - h) / (22 * k)));
    var a = p.cutL * low, b = p.cutR * low, m = Math.min(h, bar) / 2, speed = Math.abs(vh || 0);
    var R = Math.min(r + (h > 40 * k ? 20 * k * Math.min(1, speed / (2400 * k)) : 0), h / 2, w / 2);
    // The corner at a cut is tighter: a wide one would leave a notch in the gap.
    function corner(c) { return R + (Math.min(R, 6 * k) - R) * Math.min(1, c / CUT); }
    var B = bulge(vh || 0, 0.024, -7 * k, Math.min(34 * k, w * 0.1)), hangs = y <= 0;
    return shape([[p.l + m * a, y], [p.r + m * b, y], [p.r - m * b, y + h], [p.l - m * a, y + h]],
                 [0, 0, B, 0], [R, R, corner(b), corner(a)],
                 hangs ? Math.min(p.flareL, h / 2) + 0.01 : null, hangs ? Math.min(p.flareR, h / 2) + 0.01 : null);
}

// Every plate of a group as one path.
function group(s, g, k) {
    var d = "";
    for (var i = 0; i < g.plates.length; i++) d += path(g.plates[i], s.y * k, s.h * k, 36 * k, s.r * k);
    return d;
}

if (typeof module !== "undefined" && module.exports)
    module.exports = { CUT: CUT, STYLES: STYLES, style: style, room: room, layout: layout, path: path, shape: shape, bulge: bulge, group: group };
