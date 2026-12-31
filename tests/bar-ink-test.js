#!/usr/bin/env node
// ─────────────────────────────────────────────────────────────────────────────
//  bar-ink-test.js: black or white on a wallpaper (src/bar/ink.js), judged on
//  the seven wallpapers Rime ships. What must hold: on each side of each one,
//  the ink the design chose, and a readable worst tenth once the shade is
//  down, measured half way down the bar, where the text stands.
// ─────────────────────────────────────────────────────────────────────────────
"use strict";
const fs = require("fs"), path = require("path");
const I = require(path.join(__dirname, "..", "src", "bar", "ink.js"));
const C = require(path.join(__dirname, "..", "src", "bar", "icons.js"));
const FIX = require(path.join(__dirname, "fixtures", "bar-strips.json"));
let passed = 0, failed = 0;
function check(name, cond, detail) {
    if (cond) { passed++; console.log("  PASS  " + name); }
    else { failed++; console.log("  FAIL  " + name + (detail ? "  [" + detail + "]" : "")); }
}
const { w, h } = FIX;
function rgba(b64, over) {      // over: {v: 0 or 255, a} lays the shade on
    const s = Buffer.from(b64, "base64"), out = new Uint8Array(w * h * 4);
    for (let i = 0; i < w * h; i++) {
        for (let c = 0; c < 3; c++) out[i * 4 + c] = over ? Math.round(s[i * 3 + c] * (1 - over.a) + over.v * over.a) : s[i * 3 + c];
        out[i * 4 + 3] = 255;
    }
    return out;
}
// Of 1920: the 330 px at each end, and the middle the thaw bar writes on.
const px = v => Math.round(v * w / 1920);
const PARTS = { left: [0, px(330)], right: [w - px(330), w], middle: [px(730), px(1190)] };
// The design's own table (D = black ink, L = white; ! = the strong shade).
const WANT = {
    "rime-wallpaper-default.jpg": ["D", "D!", "L!"], "rime-shell-default-0.png": ["D", "D", "D"],
    "rime-shell-default-1.png": ["D", "D", "D"],     "rime-shell-default-2.jpg": ["D", "D", "D"],
    "rime-shell-default-3.jpg": ["L!", "D!", "D!"],  "rime-shell-default-4.jpg": ["L", "D!", "L"],
    "rime-shell-default-5.jpg": ["L", "L", "L"]
};
let low = [99, ""];
for (const [file, b64] of Object.entries(FIX.strips)) {
    const got = [];
    Object.entries(PARTS).forEach(([part, [a, b]]) => {
        const j = I.judge(rgba(b64), w, h, a, b), s = I.shade(j);
        got.push((j.dark ? "D" : "L") + (j.busy ? "!" : ""));
        // What an icon reads at, wherever it stands on that side: 18 px square, in
        // the bar's middle, on the picture with the shade as BarShade paints it
        // (56 px down, fading out sideways). Its worst tenth, not its mean.
        const S = Buffer.from(b64, "base64"), px4 = 1920 / w, v = j.dark ? 255 : 0;
        // Thaw's group: the clock alone, with music, and with all it can hold.
        for (const [from, to, wide] of part === "middle" ? [110, 300, 600].map(g => [960 - g / 2, 960 + g / 2, I.middle(g, 1)]) : [[part === "left" ? 0 : 1590, part === "left" ? 330 : 1920, 806]]) {
        const across = x => {
            if (part === "middle") { const t = (x - 960) / wide + 0.5; return Math.min(1, t / 0.2, (1 - t) / 0.2); }
            const t = (part === "left" ? x : 1920 - x) / wide; return t < 0.4 ? 1 : 1 - (t - 0.4) / 0.6;
        };
        for (let x0 = from / px4; x0 + 18 / px4 <= to / px4; x0++) {
            const reads = [];
            for (let y = 2; y < 7; y++) for (let x = x0; x < x0 + 18 / px4; x++) {
                const at = (y + 0.5) * px4, al = (s[0] + (s[1] - s[0]) * at / 28) * across((x + 0.5) * px4), o = (y * w + x) * 3;
                const l = 0.05 + [0.2126, 0.7152, 0.0722].reduce((sum, f, c) => sum + f * I.channel((S[o + c] * (1 - al) + v * al) / 255), 0);
                reads.push(j.dark ? l / 0.0524 : 1.05 / l);
            }
            reads.sort((p, q) => p - q);
            const c = reads[Math.floor(reads.length / 10)];
            if (c < low[0]) low = [c, `${file} ${part}, ${Math.round(x0 * px4)} px`];
        } }
    });
    check(file + ": " + got.join(" "), JSON.stringify(got) === JSON.stringify(WANT[file]), "want " + WANT[file].join(" "));
}
check(`every icon and every letter, on every side of the seven, reads at 4.5 : 1 or better (lowest ${low[0].toFixed(1)}, ${low[1]})`, low[0] >= 4.5);

// The bar looks at the same pieces as this test does.
const win = fs.readFileSync(path.join(__dirname, "..", "src", "bar", "BarWindow.qml"), "utf8");
check("the bar judges the same 330 px at each side and 460 px in the middle", /sideW: root\.theme\.px\(330\); midW: root\.theme\.px\(460\)/.test(win));

// Not the mean: half black, half white has a grey mean and no good ink; it must say busy.
const checker = new Uint8Array(w * h * 4).map((_, i) => (Math.floor(i / 4) % 2 ? 255 : 0));
check("a checker is busy", I.judge(checker, w, h, 0, w).busy);
check("nothing to judge is the safe answer, not a crash", I.judge(new Uint8Array(0), 0, 0, 0, 0) === I.UNKNOWN);

// The piece of the picture: filled and cropped evenly, on any shape of output.
const near = (a, b) => Math.abs(a - b) < 0.01;
let s = I.strip(3840, 2160, 1920, 1080, 36);
check("a picture of the output's shape: its top edge, whole width", near(s.x, 0) && near(s.y, 0) && near(s.w, 3840) && near(s.h, 72));
s = I.strip(1600, 1600, 1920, 1080, 36);
check("a square picture on a wide output loses its top", near(s.y, (1600 - 1080 * 1600 / 1920) / 2) && near(s.w, 1600));
s = I.strip(1920, 1080, 1080, 1920, 36);
check("a wide picture on an upright output loses its sides", near(s.x, (1920 - 1080 * 1080 / 1920) / 2) && near(s.y, 0));

// On a light wallpaper a status colour is the light scheme's, to the digit.
const colors = fs.readFileSync(path.join(__dirname, "..", "src", "theme", "Colors.qml"), "utf8").replace(/\/\/.*$/gm, "");
const light = k => new RegExp(`property color ${k}:\\s*darkSurface \\? "#\\w+" : "(#\\w+)"`).exec(colors)[1];
const table = /_onLight:\s*\(\{([^}]*)\}/.exec(colors)[1];
check("status colours on a light wallpaper are the light scheme's",
      ["danger", "warning", "success", "attention"].every(k => new RegExp(k + `:\\s*"${light(k)}"`).test(table)), table);

// Under a lone clock a shade on a flat picture shows as a pale patch.
const flat = I.judge(Uint8Array.from({ length: 400 }, (_, i) => i % 4 === 3 ? 255 : 225), 100, 1, 0, 100);
check("a flat, readable picture gets hardly any shade", !flat.busy && I.shade(flat)[0] <= 0.1 && I.shade(I.UNKNOWN)[0] > 0.5, JSON.stringify(flat));

// Every icon is a path and nothing else.
const all = Object.values(C.ICONS).concat([0, 1, 2, 3].map(n => C.wifi(n, false)), [C.wifi(0, true), C.volume(0, false), C.volume(1, false), C.volume(2, false), C.volume(0, true)]);
check(`${all.length} icon drawings are well-formed paths`, all.every(i => (i.s || i.f) && [i.s, i.f, i.d].every(p => !p || /^[Mm][\dMmLlHhVvCcSsAaZz .,-]+$/.test(p))));
check("the network icon lights as many arcs as it is told", [0, 1, 2, 3].every(n => (C.wifi(n, false).s.match(/M/g) || []).length === n));
console.log("\nbar-ink: passed=" + passed + " failed=" + failed);
process.exit(failed ? 1 : 0);
