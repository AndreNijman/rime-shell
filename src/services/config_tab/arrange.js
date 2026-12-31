// Where displays stand beside each other: the sums behind Settings' Displays
// page. An output is { name, enabled, x, y, scale, transform, mode }, in the
// combined desktop's logical pixels, as DisplayService drafts it.

function size(o) {
    var m = o.mode || {}, s = Number(o.scale || 1) || 1;
    var w = Math.round((m.width || 1920) / s), h = Math.round((m.height || 1080) / s);
    var t = String(o.transform || "normal");
    return t === "90" || t === "270" ? [h, w] : [w, h];
}
function box(o) { var s = size(o); return { x: Math.round(o.x || 0), y: Math.round(o.y || 0), w: s[0], h: s[1] }; }
function on(o) { return o.enabled !== false; }
function overlaps(a, b) { return a.x < b.x + b.w && a.x + a.w > b.x && a.y < b.y + b.h && a.y + a.h > b.y; }

// The nearest place beside another display: edges touch and never overlap, and
// tops, bottoms and middles line up when they are close.
var LINE = 70, HOLD = 80;
function near(v, stops) {
    var best = v, gap = LINE;
    stops.forEach(function (c) { if (Math.abs(c - v) < gap) { gap = Math.abs(c - v); best = c; } });
    return best;
}
function clamp(v, a, b) { return Math.max(a, Math.min(b, v)); }
function snap(list, name, x, y) {
    var me = list.filter(function (o) { return o.name === name; })[0];
    var others = list.filter(function (o) { return o.name !== name && on(o); }).map(box);
    if (!me || others.length === 0) return [Math.round(x), Math.round(y)];
    var s = size(me), w = s[0], h = s[1], spots = [];
    others.forEach(function (b) {
        var ya = clamp(near(y, [b.y, b.y + b.h - h, b.y + (b.h - h) / 2]), b.y - h + HOLD, b.y + b.h - HOLD);
        var xa = clamp(near(x, [b.x, b.x + b.w - w, b.x + (b.w - w) / 2]), b.x - w + HOLD, b.x + b.w - HOLD);
        spots.push([b.x - w, ya], [b.x + b.w, ya], [xa, b.y - h], [xa, b.y + b.h]);
    });
    spots = spots.map(function (p) { return [Math.round(p[0]), Math.round(p[1])]; });
    var free = spots.filter(function (p) {
        return !others.some(function (b) { return overlaps({ x: p[0], y: p[1], w: w, h: h }, b); });
    });
    var from = free.length > 0 ? free : spots;
    from.sort(function (p, q) { return Math.hypot(p[0] - x, p[1] - y) - Math.hypot(q[0] - x, q[1] - y); });
    return from[0];
}
// The places with `name` put at (x, y) and the whole moved so that the top left
// is 0, 0: { name: [x, y] } for every display in use.
function place(list, name, x, y) {
    var at = {}, mx = Infinity, my = Infinity;
    list.forEach(function (o) {
        if (!on(o)) return;
        at[o.name] = o.name === name ? [Math.round(x), Math.round(y)] : [Math.round(o.x || 0), Math.round(o.y || 0)];
        mx = Math.min(mx, at[o.name][0]); my = Math.min(my, at[o.name][1]);
    });
    for (var n in at) at[n] = [at[n][0] - mx, at[n][1] - my];
    return at;
}
// One arrow key: a step, but never through a neighbour and never away from all.
function step(list, name, dx, dy, by) {
    var me = list.filter(function (o) { return o.name === name; })[0];
    if (!me) return [0, 0];
    var b = box(me), next = { x: b.x + dx * by, y: b.y + dy * by, w: b.w, h: b.h };
    var others = list.filter(function (o) { return o.name !== name && on(o); }).map(box);
    others.forEach(function (o) {
        if (!overlaps(next, o)) return;
        if (dx) next.x = dx > 0 ? o.x + o.w : o.x - next.w;
        else next.y = dy > 0 ? o.y + o.h : o.y - next.h;
    });
    var touches = others.some(function (o) {
        return next.x <= o.x + o.w && next.x + next.w >= o.x && next.y <= o.y + o.h && next.y + next.h >= o.y;
    });
    return touches || others.length === 0 ? [next.x, next.y] : snap(list, name, next.x, next.y);
}
// How to draw them all in a W by H area: { z, ox, oy }.
function fit(list, W, H, mx, my, most) {
    var bs = list.map(box);
    if (bs.length === 0) return { z: most, ox: 0, oy: 0 };
    var x0 = Math.min.apply(null, bs.map(function (b) { return b.x; })), y0 = Math.min.apply(null, bs.map(function (b) { return b.y; }));
    var x1 = Math.max.apply(null, bs.map(function (b) { return b.x + b.w; })), y1 = Math.max.apply(null, bs.map(function (b) { return b.y + b.h; }));
    var z = Math.min((W - mx) / Math.max(1, x1 - x0), (H - my) / Math.max(1, y1 - y0), most);
    return { z: z, ox: (W - (x1 - x0) * z) / 2 - x0 * z, oy: (H - (y1 - y0) * z) / 2 - y0 * z };
}

if (typeof module !== "undefined")
    module.exports = { size: size, box: box, overlaps: overlaps, snap: snap, place: place, step: step, fit: fit };
