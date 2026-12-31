// The bodies of the new top bar's panels (src/bar/plates.js): node, no Qt.
// Every shape is stepped through its real springs at 60 Hz, open, shut and
// turned round half way, and looked at on every frame.
const path = require("path");
const P = require(path.join(__dirname, "..", "src", "bar", "plates.js"));
const M = require(path.join(__dirname, "..", "src", "theme", "motion.js"));
const S = require(path.join(__dirname, "..", "src", "theme", "spring.js"));
let passed = 0, failed = 0;
function check(name, ok, got) { ok ? passed++ : failed++; console.log((ok ? "  PASS  " : "  FAIL  ") + name + (ok ? "" : "  " + got)); }

const W = 1920, H = 1080;
// The body's outline and the piece added to it are two paths, drawn one after
// the other: overlapping inside one path they would cancel out to a hole.
let holes = 0;
function whole(parts) {
    if (parts.length !== 2 || parts.some(d => (d.match(/M/g) || []).length > 1)) holes++;
    return parts.join("");
}
// Points along a path, sampled finely: M, L, H, V, Q, C, Z.
function points(d) {
    const out = [], t = d.match(/[MLHVQCZ]|-?\d+(?:\.\d+)?/g) || [];
    let i = 0, x = 0, y = 0, c = "", sub = null, x0 = 0, y0 = 0;
    const num = () => +t[i++];
    while (i < t.length) {
        if (/[A-Z]/.test(t[i])) c = t[i++];
        const from = [x, y]; let ctl = null;
        if (c === "M") { x = num(); y = num(); x0 = x; y0 = y; sub = []; out.push(sub); sub.push([x, y]); c = "L"; continue; }
        if (c === "Z") { x = x0; y = y0; }
        else if (c === "L") { x = num(); y = num(); }
        else if (c === "H") x = num();
        else if (c === "V") y = num();
        else if (c === "Q") { ctl = [[num(), num()]]; x = num(); y = num(); }
        else if (c === "C") { ctl = [[num(), num()], [num(), num()]]; x = num(); y = num(); }
        for (let s = 1; s <= 12; s++) {
            const u = s / 12, v = 1 - u, at = k => !ctl ? from[k] * v + [x, y][k] * u
                : ctl.length === 1 ? v * v * from[k] + 2 * u * v * ctl[0][k] + u * u * [x, y][k]
                : v * v * v * from[k] + 3 * v * v * u * ctl[0][k] + 3 * v * u * u * ctl[1][k] + u * u * u * [x, y][k];
            sub.push([at(0), at(1)]);
        }
    }
    return out;
}
const box = d => { const p = points(d).flat(); return { l: Math.min(...p.map(q => q[0])), r: Math.max(...p.map(q => q[0])), t: Math.min(...p.map(q => q[1])), b: Math.max(...p.map(q => q[1])) }; };
// Is x, y inside the filled path? (Non-zero winding, all subpaths.)
function inside(d, x, y) {
    let w = 0;
    for (const s of points(d)) for (let i = 0; i < s.length; i++) {
        const a = s[i], b = s[(i + 1) % s.length];
        if ((a[1] <= y) !== (b[1] <= y)) { const at = a[0] + (y - a[1]) / (b[1] - a[1]) * (b[0] - a[0]); if (at > x) w += b[1] > a[1] ? 1 : -1; }
    }
    return w !== 0;
}

// One body's life: `turn` frames open, then shut. Calls look(frame) on each.
function live(kind, edge, k, o, w, h, openFrames, look) {
    const plate = { l: W / 2 - 64 * k, r: W / 2 + 64 * k, y: edge ? 0 : 6 * k, h: (edge ? 36 : 30) * k };
    const st = P.start(kind, edge, o, plate, k, 400), to = P.rest(kind, edge, w, h, W, H, plate, k, o, 400), back = P.home(kind, edge, o, plate, k, 400);
    const v = { l: st.l, r: st.r, y: st.y, h: st.h }, s = { l: 0, r: 0, y: st.dy, h: 0 }, keys = ["l", "r", "y", "h"];
    let on = true, n = 0, over = 0;
    for (; n < 600; n++) {
        if (n === openFrames) on = false;
        const goal = on ? to : back, roles = P.roles(kind, edge, on);
        keys.forEach((q, i) => { const p = M.spring(roles[i], 1, false), z = S.step(v[q], s[q], goal[q], p.response, p.damping, 1 / 60); v[q] = z[0]; s[q] = z[1]; });
        const b = { l: v.l, r: v.r, y: v.y, h: v.h, dl: s.l, dr: s.r, dy: s.y, dh: s.h };
        if (!on && P.gone(kind, b, plate, k)) return n;
        if (look) look({ b, on, n, plate, to, d: whole(P.outline(b, kind, edge, W, plate, k, undefined, undefined, to.y)) });
    }
    return -1;
}

const kinds = [["right", true, 1700], ["right", false, 1700], ["left", true, 32], ["left", false, 120], ["card", true, W / 2], ["card", false, W / 2], ["point", false, 900], ["sheet", true, W / 2], ["sheet", false, W / 2]];
for (const k of [1, 1.5]) for (const [kind, edge, o] of kinds) {
    const tag = `${kind}${edge ? "" : ", floating"}, scale ${k}`;
    let bad = "", rest = null, first = null, holes = "";
    const closed = live(kind, edge, k, o, 388 * k, 420 * k, 150, f => {
        if (/NaN|undefined|Infinity/.test(f.d)) bad = f.d;
        if (!first && f.d) first = f;
        if (f.on) rest = f;
        // What stands in it is never on the wallpaper: a point well inside is black.
        if (f.d && f.b.h > 60 * k && f.b.r - f.b.l > 60 * k && !inside(f.d, (f.b.l + f.b.r) / 2, f.b.y + f.b.h / 2)) holes = "frame " + f.n;
    });
    check(`${tag}: opens and is gone again in under a second`, closed > 150 && closed < 210 && bad === "" && holes === "", closed + " " + bad + " " + holes);
    const b = rest.b, off = Math.max(Math.abs(b.l - rest.to.l), Math.abs(b.r - rest.to.r), Math.abs(b.y - rest.to.y), Math.abs(b.h - rest.to.h));
    check(`${tag}: comes to rest exactly where it belongs`, off < 0.5, off);
    const q = box(rest.d);
    check(`${tag}: at rest its sides are straight`, Math.abs(q.b - (rest.to.y + rest.to.h)) < (edge && (kind === "right" || kind === "left") ? 14 * k + 0.5 : 0.6), q.b);
}

// It starts under the icon, no wider than a drop, and grows wide before deep.
{
    let first = null, half = null;
    live("right", true, 1, 1700, 388, 520, 150, f => { if (!first && f.d) first = f; if (!half && f.b.h > 260) half = f; });
    check("a corner panel starts as a drop under the pressed icon", first.b.l > 1630 && first.b.l < 1700 && first.b.h < 60, JSON.stringify(first.b));
    const wide = (half.b.r - half.b.l) / 388;
    check("it is wide before it is deep", wide > 260 / 520 + 0.2, wide);
}
// At the edge: the black reaches the screen's side and curves into it.
{
    let f = null; live("right", true, 1, 1700, 388, 520, 150, x => { if (x.on) f = x; });
    check("the closed corner has no gap at the screen's side", inside(f.d, 1919.5, 1) && inside(f.d, 1919.5, 300) && inside(f.d, 1919.5, 519), "");
    check("under it a fillet runs into the side", inside(f.d, 1919.6, 527) && !inside(f.d, 1909, 531) && !inside(f.d, 1919, 536), "");
    check("at the top it flows out into the edge", inside(f.d, 1920 - 388 - 9, 0.3) && !inside(f.d, 1920 - 388 - 9, 10), "");
    let g = null; live("right", false, 1, 1700, 388, 520, 150, x => { if (x.on) g = x; });
    const b = g.to; check("floating, all four corners are round", [[b.l, b.y], [b.r, b.y], [b.r, b.y + b.h], [b.l, b.y + b.h]].every(([x, y]) =>
        !inside(g.d, x + (x < b.l + 9 ? 3 : -3), y + (y < b.y + 9 ? 3 : -3)) && inside(g.d, x + (x < b.l + 9 ? 12 : -12), y + (y < b.y + 9 ? 12 : -12))), JSON.stringify(b));
}
// The neck: there while the card leaves the plate, thinner each frame, then gone.
{
    const widths = [];
    live("card", true, 1, W / 2, 460, 300, 150, f => {
        if (!f.on) return;
        const a = f.plate.h, mid = (a + f.b.y) / 2; if (f.b.y < a + 6) return;
        let n = 0; for (let x = -80; x <= 80; x += 0.5) if (inside(f.d, W / 2 + x, mid)) n += 0.5;
        widths.push(n);
    });
    check("a card hangs from the clock by a neck that thins and snaps", widths[0] > 20 && widths.slice(1).every((w, i) => w <= widths[i] + 0.5) && widths[widths.length - 1] === 0, widths.slice(0, 12).join());
}
// ...also when the card is so tall that it comes to rest just under the bar.
for (const h of [700, 792, 960]) {
    let left = -1, seen = 0;
    live("card", true, 1, W / 2, 640, h, 150, f => {
        if (!f.on || f.b.y < f.plate.h + 6) return;
        const neck = inside(f.d, W / 2, (f.plate.h + f.b.y) / 2);
        if (neck) seen++;
        if (f.n === 149) left = neck;
    });
    check(`a card ${h} high, ${(H - h) / 2} from the top: the neck is gone when it rests`, seen > 0 && left === false, seen + " " + left);
}
// Turned round at any moment, it goes on from where it is, at the speed it has.
{
    let worst = 0;
    for (const at of [4, 8, 12, 18, 30]) { let last = null;
        live("right", true, 1, 1700, 388, 520, at, f => { if (last) worst = Math.max(worst, Math.abs(f.b.h - last.b.h) - Math.max(Math.abs(last.b.dh), Math.abs(f.b.dh)) / 60); last = f; }); }
    check("closed half way, it never jumps", worst < 6, worst);
}
// A sheet near the bar's height is the clock's own plates, and one piece above.
for (const name of ["drift", "floe"]) for (const k of [1, 1.5]) {
    const s = P.style(name), g = P.layout(s, 960, 90 * k, P.room(s, 150 * k, k), P.room(s, 60 * k, k), k);
    const plate = { l: g.x0, r: g.x3, y: s.y * k, h: s.h * k };
    const at = (up, wide) => P.outline({ l: g.x0 - wide, r: g.x3 + wide, y: plate.y, h: plate.h + up * k, dl: 0, dr: 0, dy: 0, dh: 0 }, "sheet", s.y === 0, 1920, plate, k, s, g)[0];
    check(name + " x" + k + ": down at the bar a sheet is exactly the clock's plates", at(0, 0) === P.group(s, g, k), at(0, 0));
    const gap = (up, wide) => { let n = 0; for (let x = g.x0 - wide + 20 * k; x < g.x3 + wide - 20 * k; x += 0.25) if (!inside(at(up, wide), x, plate.y + plate.h / 2)) n += 0.25; return n; };
    const n = [0, 3, 6, 9, 12, 40].map(u => gap(u, u));
    check(name + " x" + k + ": it parts little by little, and higher up it is whole", n[0] > 6 && n.every((v, i) => !i || v <= n[i - 1]) && n[2] > 0.5 && n[2] < n[0] && n[4] === 0 && n[5] === 0, n.join());
}
check("on every frame of all of these, a path has one piece", holes === 0, holes);
console.log(`\nbar-body: passed=${passed} failed=${failed}`);
process.exit(failed ? 1 : 0);
