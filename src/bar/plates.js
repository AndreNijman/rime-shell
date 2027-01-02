// ─── plates.js ───────────────────────────────────────────────────────────────
// The geometry of the new top bar's black shapes: the plates in its middle, which
// hold the clock, music on its left and one other activity on its right, and
// the bodies of the panels that open from it. Pure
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
// bar: the whole bar, from the screen's edge to the plates' lower side.
var STYLES = {
    drift: { bar: 36, h: 36, y: 0, gap: 5, pad: 22, clockPad: 22, cut: CUT, flare: 10, r: 12, solid: true },
    floe:  { bar: 36, h: 30, y: 6, gap: 7, pad: 14, clockPad: 18, cut: 0, flare: 0, r: 15, solid: true },
    thaw:  { bar: 36, h: 36, y: 0, gap: 0, pad: 9, clockPad: 9, cut: 0, flare: 10, r: 12, solid: false }
};
// A style as it ships, or, given `own` (SettingsService.barShape), as the person
// has shaped it. Each style takes only what it has: Drift its curve and its
// slant, Floe its distance from the edge, Thaw no more than the height.
function style(name, own) {
    var known = STYLES.hasOwnProperty(name) ? name : "drift", s = STYLES[known];
    if (!own) return s;
    var o = {};
    for (var key in s) o[key] = s[key];
    o.h = s.h + own.height - s.bar;
    if (known === "drift") {
        o.r = own.driftRadius; o.flare = own.driftCurve; o.gap = own.driftGap;
        o.cut = Math.tan(own.driftSlant * Math.PI / 180);
    } else if (known === "floe") {
        o.r = own.floeRadius; o.gap = own.floeGap; o.y = own.floeDrop;
    }
    o.r = Math.min(o.r, o.h / 2);
    o.bar = o.y + o.h;
    return o;
}

// The room a side plate takes from the group, its gap included: what its spring
// travels to. 0 when it holds nothing.
function room(s, content, k) { return content > 0 ? content + (2 * s.pad + s.gap) * k : 0; }

// Where every plate is. `mid` is the output's middle, `clock` the clock plate's
// width, `left` and `right` the room the side plates take right now (from 0 to
// room()), `k` the output's scale factor.
// Returns the plates that are there, in drawing order: {id, l, r, cutL, cutR,
// flareL, flareR, joinL, joinR}; join is how round its corners are on that side.
var PART = 20;
function layout(s, mid, clock, left, right, k) {
    var L = Math.max(0, left), R = Math.max(0, right);
    var x0 = mid - (L + clock + R) / 2, x1 = x0 + L, x2 = x1 + clock, x3 = x2 + R;
    // How far a side plate has parted from the clock's. Until it is as wide as
    // its own round ends it is one piece with it: the black only gets wider,
    // and no plate is ever a stub or a line. Then the gap, the cut and the two
    // corners at it open together.
    function out(w) { return Math.max(0, Math.min(1, (w - 2 * s.r * k) / (PART * k))); }
    var oL = out(L), oR = out(R), f = s.flare * k, plates = [];
    if (oL > 0) plates.push({ id: "left", l: x0, r: x1 - s.gap * k * oL, cutL: 0, cutR: s.cut * oL, flareL: f, flareR: 0, joinL: 1, joinR: oL });
    if (oR > 0) plates.push({ id: "right", l: x2 + s.gap * k * oR, r: x3, cutL: s.cut * oR, cutR: 0, flareL: 0, flareR: f, joinL: oR, joinR: 1 });
    plates.push({ id: "clock", l: oL > 0 ? x1 : x0, r: oR > 0 ? x2 : x3, cutL: s.cut * oL, cutR: s.cut * oR,
                  flareL: oL > 0 ? 0 : f, flareR: oR > 0 ? 0 : f, joinL: oL || 1, joinR: oR || 1 });
    return { x0: x0, x1: x1, x2: x2, x3: x3, gapL: s.gap * k * oL, gapR: s.gap * k * oR, plates: plates };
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
// height, `r` the bottom corners, `vh` how fast its height is changing, `scale`
// the output's factor (without it, the one that makes `bar` 36).
function path(p, y, h, bar, r, vh, scale) {
    var w = p.r - p.l, k = scale || bar / 36;
    if (h < 1 || w < 0.5) return "";
    // The slanted cut belongs to the low bar; it straightens as a plate grows.
    var low = Math.max(0, Math.min(1, (bar + 26 * k - h) / (22 * k)));
    var a = p.cutL * low, b = p.cutR * low, m = Math.min(h, bar) / 2, speed = Math.abs(vh || 0);
    var R = Math.min(r + (h > bar + 4 * k ? 20 * k * Math.min(1, speed / (2400 * k)) : 0), h / 2, w / 2);
    // The corner at a cut is tighter: a wide one would leave a notch in the gap.
    function corner(c) { return R + (Math.min(R, 6 * k) - R) * Math.min(1, c / CUT); }
    var jl = p.joinL === undefined ? 1 : p.joinL, jr = p.joinR === undefined ? 1 : p.joinR;
    var B = bulge(vh || 0, 0.024, -7 * k, Math.min(34 * k, w * 0.1)), hangs = y <= 0;
    return shape([[p.l + m * a, y], [p.r + m * b, y], [p.r - m * b, y + h], [p.l - m * a, y + h]],
                 [0, 0, B, 0], [R * jl, R * jr, corner(b) * jr, corner(a) * jl],
                 hangs ? Math.min(p.flareL, h / 2) + 0.01 : null, hangs ? Math.min(p.flareR, h / 2) + 0.01 : null);
}

// Every plate of a group as one path.
function group(s, g, k) {
    var d = "";
    for (var i = 0; i < g.plates.length; i++) d += path(g.plates[i], s.y * k, s.h * k, s.bar * k, s.r * k, 0, k);
    return d;
}

// ── A panel's body ───────────────────────────────────────────────────────────
// The black body of a panel that opens from the bar (BarBody.qml steps its four
// springs and draws the path):
//   right, left   pours out of the pressed icon: a drop under it, wide first,
//                 then down. Hangs from the screen's edge and curves into the
//                 top and the side of it. In Floe it floats, round all over.
//   card          falls out of the clock's plate on a neck that thins and snaps.
//   point         grows where the pointer is (the desktop's menu).
//   sheet         the clock's plates themselves, grown (the dashboard).

// Where a body starts and where it goes back to. `o` is the icon's middle (or
// the plate's, or the pointer), `plate` {l, r, y, h} the clock's plates.
function start(kind, edge, o, plate, k, py) {
    if (kind === "sheet") return { l: plate.l, r: plate.r, y: plate.y, h: plate.h, dy: 0 };
    if (kind === "card") {
        var q = Math.min(70 * k, (plate.r - plate.l) / 2 - 6 * k);
        return { l: o - q, r: o + q, y: plate.y + 2 * k, h: 24 * k, dy: 520 * k };
    }
    if (kind === "point") return { l: o - 4 * k, r: o + 4 * k, y: py, h: 0, dy: 0 };
    return { l: o - 19 * k, r: o + 19 * k, y: edge ? 0 : plate.y + plate.h + 2 * k, h: 0, dy: 0 };
}
function home(kind, edge, o, plate, k, py) {
    var s = start(kind, edge, o, plate, k, py);
    if (kind === "card") {
        var q = Math.max(14 * k, Math.min(52 * k, (plate.r - plate.l) / 2 - 14 * k));
        return { l: o - q, r: o + q, y: plate.y + 2 * k, h: 26 * k };
    }
    if (kind === "right" || kind === "left") return { l: o - 17 * k, r: o + 17 * k, y: s.y, h: 0 };
    return s;
}
// Where it rests. `W` × `H` is the output, `w` × `h` the panel.
function rest(kind, edge, w, h, W, H, plate, k, px, py) {
    var l, y;
    if (kind === "right")      { l = (edge ? W : W - 8 * k) - w; y = edge ? 0 : plate.y + plate.h + 8 * k; }
    else if (kind === "left")  { l = edge ? 0 : 8 * k; y = edge ? 0 : plate.y + plate.h + 8 * k; }
    else if (kind === "point") { l = Math.max(12 * k, Math.min(px, W - 12 * k - w)); y = Math.max(12 * k, Math.min(py, H - 12 * k - h)); }
    else if (kind === "sheet") { l = (W - w) / 2; y = plate.y; }
    else                       { l = (W - w) / 2; y = (H - h) / 2; }
    l = Math.round(l); y = Math.round(y);
    // `x`: where the panel's content starts. A body at the screen's side runs
    // a little past it, so its closed corner never shows a gap.
    var past = edge ? 10 * k : 0;
    return { x: l, l: kind === "left" ? l - past : l, r: l + w + (kind === "right" ? past : 0), y: y, h: h };
}
// The springs' roles (theme/motion.js) for l, r, y and h.
function roles(kind, edge, on) {
    if (kind === "card") return on ? ["dropSide", "dropSide", "dropFall", "dropDown"] : ["foldSide", "foldSide", "dropBack", "foldUp"];
    if (on) return ["pourSide", "pourSide", "dropFall", "pourDown"];
    return [edge && kind === "left" ? "foldEdge" : "foldSide", edge && kind === "right" ? "foldEdge" : "foldSide", "dropBack", "foldUp"];
}
function gone(kind, b, plate, k) {
    if (kind === "card")  return b.y < plate.y + 4 * k && b.h < 40 * k;
    if (kind === "sheet") return b.h < plate.h + 0.8
        && Math.abs(b.l - plate.l) < 1.2 && Math.abs(b.r - plate.r) < 1.2
        && Math.abs(b.y - plate.y) < 1.2;
    return b.h < 0.8;
}

function clamp(v, a, b) { return Math.max(a, Math.min(b, v)); }

// A sheet near the bar's own height is the clock's plates themselves: `g` is
// their group, stretched to the body, its gaps and cuts closing as it grows. At
// the plates' height this is exactly what BarPlates draws; 12 px on, one piece.
var PARTS = 12;
function parted(b, s, g, plate, k) {
    var t = clamp(1 - (b.h - plate.h) / (PARTS * k), 0, 1), big = clamp((b.h - plate.h) / (40 * k), 0, 1);
    var q = (b.r - b.l) / Math.max(1, g.x3 - g.x0), d = "";
    function x(v) { return b.l + (v - g.x0) * q; }
    for (var i = 0; i < g.plates.length; i++) {
        var p = g.plates[i], left = p.id === "left", right = p.id === "right";
        d += path({ l: right ? x(g.x2) + (p.l - g.x2) * t : x(p.l), r: left ? x(g.x1) - (g.x1 - p.r) * t : x(p.r),
                    cutL: p.cutL * t, cutR: p.cutR * t,
                    joinL: p.l > g.x0 ? p.joinL * t : 1, joinR: p.r < g.x3 ? p.joinR * t : 1,
                    flareL: p.flareL * (1 + 0.4 * big), flareR: p.flareR * (1 + 0.4 * big) },
                  b.y, b.h, s.bar * k, (s.r + (s.y > 0 ? 9 : 12) * big) * k, b.dh, k);
    }
    return d;
}

// The body as one SVG path. `b`: {l, r, y, h, dl, dr, dy, dh}, the d's px/s.
// `s`, `g`: the style and the plates' group, for a sheet.
// `far`: the height a card comes to rest at.
function outline(b, kind, edge, W, plate, k, s, g, far) {
    var l = b.l, r = b.r, y = b.y, h = b.h, w = r - l;
    if (h < 0.6 * k || w < 3 * k) return ["", ""];
    if (kind === "card" || kind === "point") edge = false;      // never hung from the screen
    var n = function (v) { return v.toFixed(2); };
    if (kind === "sheet") {
        if (g && s.solid && g.plates.length > 1 && b.h < plate.h + PARTS * k) return [parted(b, s, g, plate, k), ""];
        // The plates' own shape, taller: hung (or floating) as they are.
        var f0 = s ? s.flare : 10, r0 = s ? s.r : edge ? 12 : 15;
        var big = clamp((h - plate.h) / (40 * k), 0, 1);
        return [path({ l: l, r: r, cutL: 0, cutR: 0, flareL: edge ? (f0 + (14 - f0) * big) * k : 0, flareR: edge ? (f0 + (14 - f0) * big) * k : 0 },
                           y, h, (s ? s.bar : 36) * k, (r0 + (24 - r0) * big) * k, b.dh, k), ""];
    }
    var speed = Math.min(1, (Math.abs(b.dh) + Math.abs(b.dy) * 0.6) / (2400 * k));
    var R = Math.min((24 + 26 * speed) * k, h / 2, w / 2), mb = w * 0.12, ms = h * 0.09;
    var B = bulge(b.dh + (edge ? 0 : b.dy), 0.024, -Math.min(7 * k, mb * 0.4), Math.min(38 * k, mb));
    var T = edge ? 0 : -bulge(b.dy, 0.012, -Math.min(10 * k, mb * 0.4), Math.min(8 * k, mb * 0.3));
    var Bl = Math.max(0, bulge(-b.dl, 0.011, 0, Math.min(15 * k, ms))), Br = Math.max(0, bulge(b.dr, 0.011, 0, Math.min(15 * k, ms)));
    // At the screen's side the corner opens and the body runs off it.
    var kr = edge && kind === "right" ? clamp((r - W + 12 * k) / (11 * k), 0, 1) : 0;
    var kl = edge && kind === "left" ? clamp((12 * k - l) / (11 * k), 0, 1) : 0;
    var F = Math.min(14 * k + Math.min(16 * k, Math.abs(b.dh) * 0.01), h * 0.5);
    var more = "";
    var d = shape([[l, y], [r, y], [r, y + h], [l, y + h]], [-T, kr ? 0 : Br, B, kl ? 0 : Bl],
                         [R, R, R * (1 - kr) + 0.01, R * (1 - kl) + 0.01],
                         edge ? (kl ? 0.01 : F) : null, edge ? (kr ? 0.01 : F) : null);
    if (edge) {
        // The fillet under it, where it meets the screen's side.
        var f = clamp(kind === "right" ? (r - W + 0.5 * k) / (9 * k) : (0.5 * k - l) / (9 * k), 0, 1) * Math.min(14 * k, h / 3);
        if (f > 0.5) {
            var Y = function (x) { var t = clamp((x - l) / w, 0, 1); return y + h + 4 * B * t * (1 - t); };
            more = kind === "right"
                ? "M" + n(W + 1) + " " + n(Y(W) - 3 * k) + "V" + n(Y(W) + f) + "H" + n(W) + "Q" + n(W) + " " + n(Y(W)) + " " + n(W - f) + " " + n(Y(W - f)) + "V" + n(Y(W - f) - 3 * k) + "Z"
                : "M" + n(f) + " " + n(Y(f) - 3 * k) + "V" + n(Y(f)) + "Q0 " + n(Y(0)) + " 0 " + n(Y(0) + f) + "H-1V" + n(Y(0) - 3 * k) + "Z";
        }
    } else if (kind === "card") {
        // The neck: it thins as the card falls, and snaps before the card rests,
        // however short the way is.
        var a = plate.y + plate.h - 4 * k, g = y - a, G = Math.min(300 * k, (far === undefined ? Infinity : far - a) * 0.85);
        if (g > -6 * k && G > 0 && g < G) {
            var q = 1 - Math.max(0, g) / G, half = Math.min(w / 2 - R, (plate.r - plate.l) / 2 - 8 * k) * q * q * q * q;
            var c = (l + r) / 2, t = (26 * q + 4) * k, e = y + 6 * k, m = (a + e) / 2, i = (e - a) * 0.3;
            if (half > 1.2 * k && w / 2 > half + t) {
                var side = function (s, down) {
                    var x = n(c + s * half), o = n(c + s * (half + t));
                    return down ? "C" + x + " " + n(a) + " " + x + " " + n(a + i) + " " + x + " " + n(m) + "C" + x + " " + n(e - i) + " " + x + " " + n(e) + " " + o + " " + n(e)
                                : "C" + x + " " + n(e) + " " + x + " " + n(e - i) + " " + x + " " + n(m) + "C" + x + " " + n(a + i) + " " + x + " " + n(a) + " " + o + " " + n(a);
                };
                more = "M" + n(c - half - t) + " " + n(a) + "H" + n(c + half + t) + side(1, true) + "H" + n(c - half - t) + side(-1, false) + "Z";
            }
        }
    }
    return [d, more];
}

if (typeof module !== "undefined" && module.exports)
    module.exports = { CUT: CUT, STYLES: STYLES, style: style, room: room, layout: layout, path: path, shape: shape, bulge: bulge, group: group,
                       start: start, home: home, rest: rest, roles: roles, gone: gone, outline: outline };
