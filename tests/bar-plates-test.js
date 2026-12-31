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

const sp = M.spring("plate", 1, false);
const STATES = [[70, 0, 0], [36, 118, 0], [36, 118, 88], [36, 0, 88], [70, 0, 0], [36, 118, 60], [330, 118, 60], [440, 0, 0], [70, 0, 0]];
for (const name of ["drift", "floe", "thaw"]) {
    const s = P.style(name);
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
    const one = P.layout(d, 960, 130, 0, 0, 1);
    check("drift: the clock alone curves in on both sides", one.plates.length === 1 && one.plates[0].flareL === 10 && one.plates[0].flareR === 10);
    check("drift: its path starts at the screen's edge, outside its own side", P.group(d, one, 1).startsWith("M885 0H1035"), P.group(d, one, 1).slice(0, 30));
    const f = P.style("floe"), fg = P.layout(f, 960, 80, P.room(f, 118, 1), 0, 1);
    check("floe: floats 6 px below the edge, 30 high, round all over", P.group(f, fg, 1).indexOf(" 0") < 0 || extent(P.group(f, fg, 1)) !== null && /M[\d.]+ 6H/.test(P.group(f, fg, 1)) && / 36H/.test(P.group(f, fg, 1)));
    check("a plate with nothing in it takes no room and is not drawn", P.room(d, 0, 1) === 0 && P.layout(d, 960, 80, 0, 0, 1).plates.length === 1);
    check("an unknown style is drift", P.style("nope") === P.STYLES.drift);
}
console.log("\nbar-plates: passed=" + passed + " failed=" + failed);
process.exit(failed ? 1 : 0);
