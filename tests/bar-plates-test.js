#!/usr/bin/env node
// ─────────────────────────────────────────────────────────────────────────────
//  bar-plates-test.js: the new top bar's plates (src/bar/plates.js).
//
//  The promise that matters most: the whole group is centred on the output,
//  within a pixel, in every state AND on every frame between two states. So
//  the group is driven through the shell's own springs here, at three refresh
//  rates and at the output sizes and factors the bar has to work at.
// ─────────────────────────────────────────────────────────────────────────────
"use strict";
const fs = require("fs");
const path = require("path");
const src = p => require(path.join(__dirname, "..", "src", p));
const P = src("bar/plates.js"), S = src("theme/spring.js"), M = src("theme/motion.js");
let passed = 0, failed = 0;
function check(name, cond, detail) {
    if (cond) { passed++; console.log("  PASS  " + name); }
    else { failed++; console.log("  FAIL  " + name + (detail ? "  [" + detail + "]" : "")); }
}

// What is painted, from the path itself: every x in it.
function extent(d) {
    const xs = [];
    for (const m of d.matchAll(/([MLHQVZ])([^MLHQVZ]*)/g)) {
        const v = m[2].trim().split(/\s+/).filter(Boolean).map(Number);
        if (m[1] === "H") xs.push(v[0]);
        else if (m[1] !== "V") for (let i = 0; i < v.length; i += 2) xs.push(v[i]);
    }
    return xs.length ? [Math.min(...xs), Math.max(...xs)] : null;
}

const ys = d => d.match(/-?[\d.]+ -?[\d.]+/g).map(q => +q.split(" ")[1]);

// The sharpest turn where one piece of an outline meets the next, in degrees.
function kink(d, hangs) {
    let worst = 0;
    for (const sub of d.split("Z").filter(Boolean)) {
        const seg = [];
        let at = null, start = null;
        for (const m of sub.matchAll(/([MLQ])([^MLQ]*)/g)) {
            const v = m[2].trim().split(/\s+/).map(Number);
            if (m[1] === "M") { at = start = v; continue; }
            const pts = m[1] === "L" ? [at, v] : [at, v.slice(0, 2), v.slice(2)];
            at = pts[pts.length - 1];
            const far = pts.filter(p => Math.hypot(p[0] - pts[0][0], p[1] - pts[0][1]) > 0.3);
            if (!far.length) continue;
            const back = pts.filter(p => Math.hypot(p[0] - at[0], p[1] - at[1]) > 0.3).pop() || pts[0];
            seg.push({ edge: at[1] === 0 && hangs, in: Math.atan2(far[0][1] - pts[0][1], far[0][0] - pts[0][0]), out: Math.atan2(at[1] - back[1], at[0] - back[0]) });
        }
        seg.forEach((s, i) => {
            if (s.edge) return;     // the tip of a fillet lies along the screen's edge: a point by design
            let a = Math.abs(seg[(i + 1) % seg.length].in - s.out) * 180 / Math.PI;
            worst = Math.max(worst, Math.min(a, 360 - a));
        });
    }
    return worst;
}

const sp = M.spring("plate", 1, false);
const STATES = [[70, 0, 0], [36, 118, 0], [36, 118, 88], [36, 0, 88], [70, 0, 0], [36, 118, 60], [330, 118, 60], [440, 0, 0], [70, 0, 0]];
for (const name of ["drift", "floe", "thaw"]) {
    const s = P.style(name);
    let thin = "";
    let worst = 0, where = "", still = 0, cuts = true, order = true, frames = 0;
    for (const [w, k] of [[1366, 1], [1920, 1], [1536, 1.25], [2560, 1.3], [3840, 1.8], [1080, 1]])
        for (const hz of [60, 144, 240]) {
            const mid = w / 2, v = [0, 1, 2].map(() => [0, 0]);
            const goal = st => [st[0] * k + 2 * s.clockPad * k, P.room(s, st[1] * k, k), P.room(s, st[2] * k, k)];
            goal(STATES[0]).forEach((t, i) => { v[i][0] = t; });
            for (const st of STATES) {
                const t = goal(st);
                // Cut short, so the next state starts from a moving group.
                for (let f = 0; f < hz * 0.31; f++) {
                    for (let i = 0; i < 3; i++) v[i] = S.step(v[i][0], v[i][1], t[i], sp.response, sp.damping, 1 / hz);
                    const g = P.layout(s, mid, v[0][0], v[1][0], v[2][0], k);
                    frames++;
                    const offs = [Math.abs((g.x0 + g.x3) / 2 - mid)];
                    const e = extent(P.group(s, g, k));
                    if (e) offs.push(Math.abs((e[0] + e[1]) / 2 - mid));
                    const o = Math.max(...offs);
                    if (o > worst) { worst = o; where = `${w}x${k} ${hz}Hz ${st}`; }
                    if (g.x1 < g.x0 - 0.01 || g.x2 < g.x1 || g.x3 < g.x2 - 0.01) order = false;
                    if (s.solid) for (const p of g.plates) if (p.r - p.l < 2 * s.r * k - 0.01) thin = `${p.id} ${(p.r - p.l).toFixed(1)}`;
                    if (/NaN|undefined|Infinity/.test(P.group(s, g, k))) cuts = false;
                }
            }
            // Settled in each state, painted extent and all.
            for (const st of STATES) {
                const t = goal(st), g = P.layout(s, mid, t[0], t[1], t[2], k), e = extent(P.group(s, g, k));
                still = Math.max(still, Math.abs((e[0] + e[1]) / 2 - mid));
            }
        }
    check(`${name}: the group's middle stays on the output's, moving (${frames} frames, worst ${worst.toFixed(3)} px)`, worst <= 1, where);
    check(`${name}: and settled, measured on the painted shape (worst ${still.toFixed(3)} px)`, still <= 1);
    check(`${name}: no plate is ever narrower than its own round ends`, thin === "", thin);
    check(`${name}: the plates never cross and the path is always a path`, order && cuts);
}

// The three shapes are what the design says.
{
    const d = P.style("drift"), g = P.layout(d, 960, 80, P.room(d, 118, 1), P.room(d, 88, 1), 1);
    const [L, R, C] = g.plates;
    check("drift: 5 px between two plates", Math.abs(C.l - L.r - 5) < 1e-9 && Math.abs(R.l - C.r - 5) < 1e-9);
    check("drift: both edges of a cut lean the same 30 degrees", [L.cutR, C.cutL, C.cutR, R.cutL].every(c => Math.abs(Math.atan(c) * 180 / Math.PI - 30) < 1e-9));
    check("drift: the outer ends curve into the screen's edge by 10 px, the cuts do not",
          L.flareL === 10 && R.flareR === 10 && L.flareR + C.flareL + C.flareR + R.flareL === 0);
    // Coming out: one piece until there is a whole plate, then they part, and
    // neither the outline nor its ends jump at that moment.
    const at = w => P.layout(d, 960, 80, w, 0, 1), e = w => extent(P.group(d, at(w), 1));
    check("drift: a plate that starts to come out is one piece with the clock's", at(23).plates.length === 1 && at(23).plates[0].l === at(23).x0);
    const [B0, C0] = at(24.01).plates;
    check("drift: they part from nothing: no gap, no cut and no corners there yet", at(24.01).plates.length === 2 && C0.l - B0.r < 0.01 && B0.cutR < 0.001 && C0.cutL < 0.001 && B0.joinR < 0.001 && C0.joinL < 0.001);
    check("drift: the ends stay where they are as they part", e(24).every((v, i) => Math.abs(v - e(24.01)[i]) < 0.05), e(24) + " " + e(24.01));
    const one = P.layout(d, 960, 130, 0, 0, 1);
    check("drift: the clock alone curves in on both sides", one.plates.length === 1 && one.plates[0].flareL === 10 && one.plates[0].flareR === 10);
    check("drift: it meets the screen's edge outside its own sides", /^M884\.99 0L1035\.01 0Q/.test(P.group(d, one, 1)), P.group(d, one, 1).slice(0, 40));
    const f = P.style("floe"), fg = P.layout(f, 960, 80, P.room(f, 118, 1), 0, 1);
    check("floe: floats 6 px below the edge, 30 high, round all over", Math.min(...ys(P.group(f, fg, 1))) === 6 && Math.max(...ys(P.group(f, fg, 1))) === 36);
    check("a plate with nothing in it takes no room and is not drawn", P.room(d, 0, 1) === 0 && P.layout(d, 960, 80, 0, 0, 1).plates.length === 1);
    check("an unknown style is drift", P.style("nope") === P.STYLES.drift);
}
// Shaped by the person (Settings → Appearance → Shape).
{
    const text = fs.readFileSync(path.join(__dirname, "..", "src", "services", "SettingsService.qml"), "utf8");
    const KEYS = ["barHeight", "driftRadius", "driftCurve", "driftSlant", "driftGap", "floeRadius", "floeGap", "floeDrop"];
    const dflt = k => +new RegExp("\\b" + k + ": (\\d+)[,\\s]").exec(text.slice(text.indexOf("_defaults: ({")))[1];
    const ends = k => new RegExp("\\b" + k + ": \\[(\\d+), (\\d+)\\]").exec(text).slice(1).map(Number);
    const own = f => Object.assign({}, ...KEYS.map(k => ({ [k === "barHeight" ? "height" : k]: f(k) })));
    const same = (a, b) => Object.keys(a).every(k => typeof a[k] === "number" ? Math.abs(a[k] - b[k]) < 1e-9 : a[k] === b[k]);
    for (const n of ["drift", "floe", "thaw"]) check(`${n}: the settings' defaults are the style as it ships`, same(P.style(n), P.style(n, own(dflt))), JSON.stringify(P.style(n, own(dflt))));
    check("a shape leaves the shipped style alone", P.STYLES.drift.h === 36 && P.STYLES.floe.y === 6);
    // Every corner of what the sliders reach.
    let n = 0, bad = "";
    for (let m = 0; m < 1 << KEYS.length; m++) {
        const o = own(k => ends(k)[m >> KEYS.indexOf(k) & 1]);
        for (const name of ["drift", "floe", "thaw"]) for (const k of [1, 1.8]) {
            const s = P.style(name, o), g = P.layout(s, 960, (34 + 2 * s.clockPad) * k, P.room(s, 90 * k, k), P.room(s, 20 * k, k), k), d = P.group(s, g, k), e = extent(d);
            n++;
            if (/NaN|undefined|Infinity/.test(d) || Math.abs((e[0] + e[1]) / 2 - (g.x0 + g.x3) / 2) > 0.5
                || Math.abs(Math.max(...ys(d)) - s.bar * k) > 0.02 || Math.abs(Math.min(...ys(d)) - s.y * k) > 0.02
                || s.r > s.h / 2 || g.plates.some(p => p.r - p.l < 2 * s.r * k - 0.01)) bad = bad || name + " " + k + " " + JSON.stringify(o);
        }
    }
    check(`every end of every slider draws whole plates, as tall as the bar (${n} shapes)`, bad === "", bad);
    // A panel that floats hangs 8 px under the bar, however tall that is.
    const tall = P.style("floe", Object.assign(own(dflt), { height: 50, floeDrop: 12 }));
    check("floe: a panel stays under a taller bar", P.rest("right", false, 300, 300, 1920, 1080, { l: 900, r: 1000, y: tall.y, h: tall.h }, 1, 0, 0).y === tall.bar + 8);
}
// The outline itself, at rest and swollen by speed, small and large.
{
    let worst = 0, where = "", bad = 0, still = 0;
    for (const hang of [[14, 14], [10, 0.01], [null, null]])
        for (const [w, h] of [[80, 36], [372, 420], [900, 520]])
            for (const v of [-2400, -600, 0, 600, 2400]) {
                const b = P.bulge(v, 0.024, -7, Math.min(34, w * 0.1));
                const d = P.shape([[500, 0], [500 + w, 0], [500 + w, h], [500, h]], [0, 0, b, 0], [12, 12, 12, 12], hang[0], hang[1]);
                if (!/^M[-\d. MLQZ]+Z$/.test(d)) bad++;
                const k = hang[1] === 0.01 ? 0 : kink(d, hang[0] !== null);
                if (k > worst) { worst = k; where = [w, h, v, hang].join(); }
                if (v === 0) still = Math.max(still, Math.abs(Math.max(...ys(d)) - h));
            }
    check(`the outline has no kink at any speed (sharpest ${worst.toFixed(2)} degrees)`, worst < 3 && bad === 0, where);
    check("a side is straight at rest", still < 0.01);
    check("swelling has a limit both ways", P.bulge(1e9, 0.024, -7, 34) <= 34 && P.bulge(-1e9, 0.024, -7, 34) >= -7 && P.bulge(0, 0.024, -7, 34) === 0);
}
// A second shape in one icon starts where it says, not where the first ended:
// after Z a small m counts from there (three icons were drawn outside their frame).
{
    const src = fs.readFileSync(path.join(__dirname, "..", "src", "bar", "icons.js"), "utf8");
    const bad = src.split("\n").filter(l => /[Zz]\s*m/.test(l)).map(l => l.trim().split(":")[0]);
    check("no icon starts a second shape with a relative move", src.length > 1000 && bad.length === 0, bad.join());
}
console.log("\nbar-plates: passed=" + passed + " failed=" + failed);
process.exit(failed ? 1 : 0);
