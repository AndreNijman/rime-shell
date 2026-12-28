#!/usr/bin/env node
// ─────────────────────────────────────────────────────────────────────────────
//  The phone's own app icons (src/theme/appicons.js): each app's sign has its
//  picture and its colour, and none is there that nothing shows.
//
//      node tests/app-icons-test.js
// ─────────────────────────────────────────────────────────────────────────────
"use strict";
const fs = require("fs"), path = require("path");
const SRC = process.env.RIME_SHELL_SRC || path.join(__dirname, "..", "src");
const I = require(path.join(SRC, "theme", "appicons.js"));

let passed = 0, failed = 0;
function is(name, got, want) {
    const good = JSON.stringify(got) === JSON.stringify(want);
    good ? passed++ : failed++;
    console.log(good ? "  PASS  " + name : "  FAIL  " + name + "\n        got  " + JSON.stringify(got) + "\n        want " + JSON.stringify(want));
}

const signs = [...new Set(Object.values(I.SIGNS))].sort();
const drawn = ["cal", "clock"];
const files = fs.readdirSync(path.join(SRC, "mobile", "icons")).sort();
is("a picture for every sign that isn't drawn, and no other", files, signs.filter(s => !drawn.includes(s)).map(s => s + ".png"));
is("each is a PNG of 256 by 256", files.filter(f => {
    const b = fs.readFileSync(path.join(SRC, "mobile", "icons", f));
    return b.toString("latin1", 1, 4) !== "PNG" || b.readUInt32BE(16) !== 256 || b.readUInt32BE(20) !== 256;
}), []);
is("and a colour", signs.filter(s => !/^#[0-9a-f]{6}$/.test(I.groundOf(s))), []);
is("ids are kept in small letters, as they are looked up", Object.keys(I.SIGNS).filter(k => k !== k.toLowerCase()), []);
is("an app by its id, however it is written", ["org.gnome.Calls", "org.rimeos.Clock.desktop", "firefox", "", null].map(I.signOf), ["phone", "clock", "", "", ""]);

const points = d => d.slice(1, -1).split("L").map(p => p.split(" ").map(Number));
const all = points(I.tile(64, 0)), top = points(I.tile(64, 0, 17)), inner = points(I.tile(64, 0.5)).flat();
is("the tile touches all four sides", [Math.min, Math.max].map(f => [f(...all.map(p => p[0])), f(...all.map(p => p[1]))]), [[0, 0], [64, 64]]);
is("the calendar's head ends at its line", Math.max(...top.map(p => p[1])), 17);
is("a line inside it stays inside", [Math.min(...inner), Math.max(...inner)], [0.5, 63.5]);

console.log(`\napp-icons-test: passed=${passed} failed=${failed}`);
process.exit(failed ? 1 : 0);
