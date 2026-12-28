#!/usr/bin/env node
// ─────────────────────────────────────────────────────────────────────────────
//  What the phone shell decides without a screen: what a lifted finger meant
//  (src/mobile/gestures.js) and which key it hit (src/mobile/osklayout.js).
//
//      node tests/mobile-logic-test.js
//
//  Wanted answers are literals. The shell itself, driven by touch, is
//  tests/run-mobile-shell-test.sh.
// ─────────────────────────────────────────────────────────────────────────────
"use strict";

const path = require("path");
const SRC = process.env.RIME_SHELL_SRC || path.join(__dirname, "..", "src");
const G = require(path.join(SRC, "mobile", "gestures.js"));
const K = require(path.join(SRC, "mobile", "osklayout.js"));

let passed = 0, failed = 0;
function is(name, got, want) {
    const a = JSON.stringify(got), b = JSON.stringify(want);
    if (a === b) { passed++; console.log("  PASS  " + name); }
    else { failed++; console.log("  FAIL  " + name + "  [got " + a + ", wanted " + b + "]"); }
}

console.log("── the pill ──");
//                                  up    side  upV  sideV view       others
is("a short flick up is home", G.navRelease(0.05, 0, 2, 0, "app", 2), "home");
is("a slow drag most of the way is home", G.navRelease(0.5, 0, 0, 0, "app", 2), "home");
is("a slow drag part way is the switcher", G.navRelease(0.25, 0, 0, 0, "app", 2), "switcher");
is("a drag that is thrown back down stays", G.navRelease(0.3, 0, -2, 0, "app", 2), "stay");
is("a nudge stays", G.navRelease(0.03, 0, 0, 0, "app", 2), "stay");
is("a drag to the right is the app before", G.navRelease(0.01, 0.3, 0, 0, "app", 1), "previous");
is("a flick to the right is the app before", G.navRelease(0, 0.05, 0, 2, "app", 1), "previous");
is("with no app before it, nothing", G.navRelease(0.01, 0.3, 0, 0, "app", 0), "stay");
is("turned back before letting go, nothing", G.navRelease(0.01, 0.3, 0, -2, "app", 1), "stay");
is("to the left, nothing", G.navRelease(0.01, -0.3, 0, -2, "app", 1), "stay");
is("up from home is the drawer", G.navRelease(0.2, 0, 1, 0, "home", 3), "drawer");
is("up from the switcher is home", G.navRelease(0.2, 0, 1, 0, "switcher", 3), "home");
is("sideways on home is nothing", G.navRelease(0.01, 0.4, 0, 2, "home", 3), "stay");

console.log("── a panel that follows the finger ──");
is("a flick opens it, however short", G.panelRelease(0.05, 1, false), true);
is("a flick closes it, however far open", G.panelRelease(0.95, -1, true), false);
is("a third of the way opens it", G.panelRelease(0.35, 0, false), true);
is("less does not", G.panelRelease(0.25, 0, false), false);
is("open, a small push springs back", G.panelRelease(0.8, 0, true), true);
is("open, a third of the way closes it", G.panelRelease(0.65, 0, true), false);

console.log("── the wait after wrong PINs ──");
is("seconds after 0 to 9 wrong ones", [0, 1, 2, 3, 4, 5, 6, 7, 8, 9].map(G.lockoutSeconds),
   [0, 0, 0, 0, 0, 30, 30, 60, 60, 120]);
is("never more than an hour", [30, 1000, 5000].map(G.lockoutSeconds), [3600, 3600, 3600]);

console.log("── the keys ──");
const W = 1080, H = 720;
for (const page of ["letters", "symbols", "more", "pad"]) for (const control of [false, true]) {
    const name = page + (control ? " with the control row" : "");
    const keys = K.place(page, "text", control, W, H);
    is(name + ": every key is inside, 72 px wide or more",
       keys.filter(k => k.x < -0.01 || k.y < -0.01 || k.x + k.width > W + 0.01 || k.y + k.height > H + 0.01
                        || k.width < 72).map(k => k.label), []);
    is(name + ": the middle of a key is that key",
       keys.filter((k, i) => K.keyAt(keys, k.x + k.width / 2, k.y + k.height / 2) !== i).map(k => k.label), []);
    is(name + ": there is a way back, an Enter and a backspace",
       ["page", "enter", "backspace"].map(n => keys.filter(k => k.kind === n).length), [1, 1, 1]);
}
const letters = K.place("letters", "text", false, W, H);
const hit = (x, y) => { const k = letters[K.keyAt(letters, x, y)]; return k.label || k.kind; };
is("all 26 letters are there", letters.filter(k => /^[a-z]$/.test(k.label)).map(k => k.label).sort().join(""),
   "abcdefghijklmnopqrstuvwxyz");
is("the gaps beside a and l type them", [hit(2, 270), hit(W - 2, 270)], ["a", "l"]);
is("just outside the keyboard is its nearest key", [hit(-20, 90), hit(W + 20, 90)], ["q", "p"]);
is("no keys, no key", K.keyAt([], 1, 1), -1);
const beside = p => K.place("letters", p, false, W, H).filter(k => k.y > 500 && k.kind === "char").map(k => k.label);
is("beside space: text, an address, a link", ["text", "email", "url"].map(beside),
   [[",", "."], ["@", "."], ["/", "."]]);

console.log("── what the field asked for ──");
// text-input-unstable-v3's content_purpose, by number.
is("purposes", [0, 2, 3, 4, 5, 6, 8, 9, 13].map(K.purposeName),
   ["text", "digits", "digits", "phone", "url", "email", "password", "digits", "terminal"]);
is("digits and phone numbers open on the number pad",
   ["digits", "phone", "text", "password", "terminal"].map(K.startPage), ["pad", "pad", "letters", "letters", "letters"]);
is("a password, a PIN, hidden or sensitive text is secret; other text is not",
   [[0, 8], [0, 9], [0x40, 0], [0x80, 0], [0, 0], [0x3, 6]].map(a => K.isSecret(a[0], a[1])),
   [true, true, true, true, false, false]);

console.log("mobile-logic-test: passed=" + passed + " failed=" + failed);
process.exit(failed ? 1 : 0);
