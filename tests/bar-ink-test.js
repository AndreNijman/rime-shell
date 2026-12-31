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
        // The shade runs 56 px down; the text's middle is 18 px down.
        const alpha = s[0] + (s[1] - s[0]) * 18 / 28;
        const after = I.judge(rgba(b64, { v: j.dark ? 255 : 0, a: alpha }), w, h, a, b);
        if (after.dark === j.dark && after.worst < low[0]) low = [after.worst, file + " " + part];
        if (after.dark !== j.dark) low = [0, file + " " + part + " flipped"];
    });
    check(file + ": " + got.join(" "), JSON.stringify(got) === JSON.stringify(WANT[file]), "want " + WANT[file].join(" "));
}
check(`the worst tenth of every side reads at 4.5 : 1 or better (lowest ${low[0].toFixed(1)}, ${low[1]})`, low[0] >= 4.5);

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
