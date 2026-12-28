#!/usr/bin/env node
// ─────────────────────────────────────────────────────────────────────────────
//  The phone's own app icons (src/theme/appicons.js): each app's sign has its
//  picture in white and in ink, each ground its own, and none
//  is there that nothing shows.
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
const wanted = signs.filter(s => s !== "cal").flatMap(s => [s + ".png", s + "-day.png"]).concat(I.GROUNDS.map(g => "on-" + g.slice(1) + ".png")).sort();
const files = fs.readdirSync(path.join(SRC, "mobile", "icons")).sort();
is("a picture for every sign, white and ink, and every ground, and no other", files, wanted);
is("each is a PNG of 256 by 256", files.filter(f => {
    const b = fs.readFileSync(path.join(SRC, "mobile", "icons", f));
    return b.toString("latin1", 1, 4) !== "PNG" || b.readUInt32BE(16) !== 256 || b.readUInt32BE(20) !== 256;
}), []);
is("ids are kept in small letters, as they are looked up", Object.keys(I.SIGNS).filter(k => k !== k.toLowerCase()), []);
is("an app by its id, however it is written", ["org.gnome.Calls", "org.rimeos.Clock.desktop", "firefox", "org.example.App", "", null].map(I.signOf), ["phone", "clock", "web", "", "", ""]);

console.log(`\napp-icons-test: passed=${passed} failed=${failed}`);
process.exit(failed ? 1 : 0);
