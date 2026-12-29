#!/usr/bin/env node
// ─────────────────────────────────────────────────────────────────────────────
//  What the phone shell decides without a screen: what a lifted finger meant
//  (src/mobile/gestures.js) which key it hit (src/mobile/osklayout.js), and how lists
//  (lists.js) and the home screen (homelayout.js) are arranged.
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
const L = require(path.join(SRC, "mobile", "lists.js"));
const P = require(path.join(SRC, "mobile", "homelayout.js"));
const S = require(path.join(SRC, "mobile", "strips.js"));
const N = require(path.join(SRC, "mobile", "numerals.js"));

const R = require(path.join(SRC, "mobile", "radio.js"));

let passed = 0, failed = 0;
function is(name, got, want) {
    const a = JSON.stringify(got), b = JSON.stringify(want);
    if (a === b) { passed++; console.log("  PASS  " + name); }
    else { failed++; console.log("  FAIL  " + name + "  [got " + a + ", wanted " + b + "]"); }
}

console.log("── airplane mode ──");
is("Wi-Fi off, with no other radio up yet, is not it", R.airplane("wlan blocked\n"), false);
is("nor beside a radio that is on", R.airplane("wlan blocked\nbluetooth unblocked\n"), false);
is("every kind blocked is", R.airplane("wlan blocked\nbluetooth blocked\n"), true);
is("no radios at all is not", R.airplane(""), false);

console.log("── the big clock ──");
{
    const at = N.set("10:42", 77, 236, 19.5, 12);
    is("as wide as its numerals and the gaps between them", Math.round(at.width * 100) / 100, 352.92);
    is("the colon is two dots over each other", at.dots.map(d => [Math.round(d.x), Math.round(d.y)]), [[162, 85], [162, 151]]);
    const drawn = c => { const n = N.set(c, 77, 236, 19.5, 12).hours; return n.lines + n.solids; };
    is("every digit has a line of its own", new Set("0123456789".split("").map(drawn)).size, 10);
    is("of numbers", "0123456789".split("").filter(c => /NaN|undefined|^$/.test(drawn(c))), []);
    is("the minutes are what follows the colon", [N.set("20:35", 77, 236, 19.5, 12).hours.lines.match(/M/g).length, N.set("7:35", 77, 236, 19.5, 12).minutes.solids], [2, ""]);
    is("no time yet is nothing at all", N.set("", 77, 236, 19.5, 12), { width: 0, dots: [], hours: { lines: "", solids: "" }, minutes: { lines: "", solids: "" } });
}

console.log("── Shift with a key that is no character ──");
is("Shift and Tab, as Claude Code's modes want", K.mods("Tab", [], "once", true), ["shift"]);
is("an arrow selects", K.mods("Left", ["ctrl"], "lock", false), ["ctrl", "shift"]);
is("Enter in a terminal", K.mods("Return", [], "once", true), ["shift"]);
is("but sends a message elsewhere, capital up or not", K.mods("Return", [], "once", false), []);
is("backspace is itself", K.mods("BackSpace", [], "once", true), []);
is("and no Shift is none", K.mods("Tab", ["alt"], "", true), ["alt"]);

console.log("── the pill ──");
//                                                        up    side  upV  sideV view     older newer paused
is("a short flick up is home",          G.navRelease(0.02, 0,    2,   0, "app",      1, 0, false), "home");
is("still going up, it is home from a tenth on",
   [0.1, 0.2, 0.6].map(up =>           G.navRelease(up,   0,    0.2, 0, "app",      1, 0, false)), ["home", "home", "home"]);
is("up and stopped is the switcher from any height",
   [0.05, 0.2, 0.6].map(up =>           G.navRelease(up,   0,    0,   0, "app",      1, 0, true)), ["switcher", "switcher", "switcher"]);
is("brought back down after the stop, it stays",
   ["app", "home", "switcher"].map(v =>  G.navRelease(0,    0,    0,   0, v,          1, 0, true)), ["stay", "stay", "stay"]);
is("a drift after the stop is still the switcher", G.navRelease(0.3, 0, 0.3, 0, "app", 1, 0, true), "switcher");
is("a flick after the stop is home",    G.navRelease(0.3,  0,    2,   0, "app",      1, 0, true), "home");
is("thrown back down stays",            G.navRelease(0.3,  0,   -2,   0, "app",      1, 0, true), "stay");
is("a nudge stays",                     G.navRelease(0.02, 0,    0.2, 0, "app",      1, 0, false), "stay");
is("and one that goes back down",       G.navRelease(0.4,  0,   -0.3, 0, "app",      1, 0, false), "stay");
is("let go high up it is home, moving or not", G.navRelease(0.3, 0, 0, 0, "app",     1, 0, false), "home");
is("right is the app before",           G.navRelease(0.01, 0.4,  0,   0, "app",      1, 0, false), "older");
is("a flick right too",                 G.navRelease(0,    0.1,  0,   3, "app",      1, 0, false), "older");
is("left comes back",                   G.navRelease(0.01, -0.4, 0,   0, "app",      1, 1, false), "newer");
is("a flick left too",                  G.navRelease(0,   -0.1,  0,  -3, "app",      1, 1, false), "newer");
is("with no app on that side, nothing",
   [G.navRelease(0.01, 0.5, 0, 0, "app", 0, 1, false), G.navRelease(0.01, -0.5, 0, 0, "app", 1, 0, false)], ["stay", "stay"]);
is("turned back before letting go, nothing",
   [G.navRelease(0.01, 0.5, 0, -2, "app", 1, 1, false), G.navRelease(0.01, -0.5, 0, 2, "app", 1, 1, false)], ["stay", "stay"]);
is("up from home is the drawer",        G.navRelease(0.2,  0,    1,   0, "home",     2, 0, false), "drawer");
is("up and stopped there, the switcher", G.navRelease(0.2, 0,    0,   0, "home",     0, 0, true), "switcher");
is("or the drawer, with no app open",   G.navRelease(0.2,  0,    0,   0, "home",    -1, 0, true), "drawer");
is("up from the switcher is home",      G.navRelease(0.2,  0,    1,   0, "switcher", 2, 0, false), "home");
is("sideways on home is nothing",       G.navRelease(0.01, 0.4,  0,   2, "home",     2, 0, false), "stay");

console.log("── back ──");
is("56 dp in is back, 55 is not", [G.backRelease(56, 0), G.backRelease(55, 0)], [true, false]);
is("a flick is back sooner, but not a touch", [G.backRelease(20, 2), G.backRelease(8, 2)], [true, false]);
is("thrown back out, it is not", G.backRelease(80, -2), false);
is("the key: Alt+Left, and an Android app's own",
   ["org.gnome.Nautilus", "firefox", "", "waydroid.com.example"].map(a => G.backKey(a)),
   [["Left", "alt"], ["Left", "alt"], ["Left", "alt"], ["XF86Back"]]);
const listed = G.readBackKeys({ "org.gnome.Calendar": "Escape", "waydroid.*": "Escape", "waydroid.com.*": "Ctrl+Shift+w", "waydroid.com.a": "XF86Back", "x": "Rubbish", "y": 3 });
is("a listed app has its own; its name goes before a beginning, the longest first",
   ["org.gnome.Calendar", "org.gnome.Maps", "waydroid.org.b", "waydroid.com.b", "waydroid.com.a", "x", "y", "constructor"].map(a => G.backKey(a, listed)),
   [["Escape"], ["Left", "alt"], ["Escape"], ["w", "ctrl", "shift"], ["XF86Back"], ["Left", "alt"], ["Left", "alt"], ["Left", "alt"]]);
is("a list that is none is refused", [null, [], "x"].map(o => { try { G.readBackKeys(o); return false } catch (e) { return true } }), [true, true, true]);

console.log("── a panel that follows the finger ──");
is("let go past the middle it opens, before it it goes back", [G.panelRelease(0.51, 0), G.panelRelease(0.49, 0)], [true, false]);
is("it is where it was on its way to that counts", [G.panelRelease(0.2, 3), G.panelRelease(0.8, -3)], [true, false]);
const near = (a, b) => Math.abs(a - b) < 0.01;
is("Controls start as the camera's notch", G.shadeDepth(0, 913), 34);
is("and end at the other edge", near(G.shadeDepth(1, 913), 913), true);
is("on its side too, where that is nearer", near(G.shadeDepth(1, 411), 411), true);
is("pushed back, the edge is where the finger is", [100, 300, 456, 800].every(d => near(G.shadeDepth(G.shadeAt(d, 913), 913), d)), true);
is("it only ever gets deeper", [0.1, 0.3, 0.5, 0.9].every(p => G.shadeSlope(p, 913) > 0 && G.shadeSlope(p, 380) > 0), true);
is("the notch widens first", G.notchWidth(1 / 1.8, 411, 1.8), 411);
is("from the camera's own width", G.notchWidth(0, 411, 1.8), 118);

console.log("── an app under the finger ──");
is("not moved, it is the screen", G.cardUnder(0, 0, true), { x: 0, y: 0, size: 1 });
is("it gets smaller all the way up", [50, 200, 400, 900].map(a => G.cardUnder(a, 0, true).size).every((v, i, l) => v < (l[i - 1] ?? 1) && v > 0.4), true);
is("sideways it goes with the finger, with an app there", G.cardUnder(0, 100, true).x, 100);
is("and only a little without", G.cardUnder(0, 100, false).x, 20);
is("there is no step between sideways and up", [true, false].every(b => near(G.cardUnder(59.999, 100, b).x, G.cardUnder(60.001, 100, b).x)), true);
is("past an end it gives less and less, and never more than its most", [G.give(10, 90) < 10, G.give(1000, 90) < 90, G.give(-1000, 90) > -90, G.give(0, 90)], [true, true, true, 0]);

console.log("── the wait after wrong PINs ──");
is("seconds after 0 to 9 wrong ones", [0, 1, 2, 3, 4, 5, 6, 7, 8, 9].map(G.lockoutSeconds),
   [0, 0, 0, 0, 0, 30, 30, 60, 60, 120]);
is("never more than an hour", [30, 1000, 5000].map(G.lockoutSeconds), [3600, 3600, 3600]);

console.log("── how fast the finger was ──");
is("one wild reading of three does not count", [[1046, 6144, 990], [-526, -500, -2393], [7]].map(G.middle), [1046, -526, 7]);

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
is("the top row holds the digits", letters.filter(k => k.digit).map(k => k.label + k.alts[0]).join(" "), "q1 w2 e3 r4 t5 y6 u7 i8 o9 p0");
for (const k of letters.filter(k => k.alts)) {
    const f = K.fan(k.alts, k.x + k.width / 2, 110, W, 16);
    is("held, " + k.label + " offers its first choice under the finger", f.chars[f.at], k.alts[0]);
    is("and all of " + k.label + "'s choices are on the screen", f.x >= 16 && f.x + 110 * f.chars.length <= W - 16 && f.chars.length === k.alts.length, true);
}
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
is("purposes", [0, 2, 3, 4, 5, 6, 8, 9, 13].map(n => K.purposeName(n, 0)),
   ["text", "digits", "digits", "phone", "url", "email", "password", "digits", "terminal"]);
is("latin and multi-line together are a terminal; either alone is text",
   [0x300, 0x3c1, 0x100, 0x200].map(h => K.purposeName(0, h)), ["terminal", "terminal", "text", "text"]);
is("digits and phone numbers open on the number pad",
   ["digits", "phone", "text", "password", "terminal"].map(K.startPage), ["pad", "pad", "letters", "letters", "letters"]);
is("a password, a PIN, hidden or sensitive text is secret; other text is not",
   [[0, 8], [0, 9], [0x40, 0], [0x80, 0], [0, 0], [0x3, 6]].map(a => K.isSecret(a[0], a[1])),
   [true, true, true, true, false, false]);

console.log("── long lists ──");
is("one group an app, the newest first, the quiet ones apart",
   L.byApp([{ app: "b", name: "B" }, { app: "a", name: "A" }, { app: "B", name: "B" }, { app: "c", name: "C", quiet: true }]),
   { groups: [{ key: "app:b", name: "B", at: [0, 2] }, { key: "app:a", name: "A", at: [1] }], quiet: [3] });
is("what waits for an answer is first, with its app",
   L.byApp([{ app: "a", name: "A" }, { app: "b", name: "B" }, { app: "b", name: "B", asks: true }]).groups.map(g => [g.name, g.at]), [["B", [2, 1]], ["A", [0]]]);
is("many titles as one", [["Mum", "Mum"], ["Run 6 failed", "Run 5 failed", "Run #4 failed"], ["Run 2 failed", "Run 1 passed"], ["Hello", "Bye"], ["Track 1 is on", "Track 2 is on"]].map(L.sumUp),
   ["Mum", "3 runs failed", "2 updates", "2 updates", "2 updates"]);
is("the button that says yes", [["Not now", "Allow once"], ["Reply", "Mark as read"], ["Allow once", "Allow always"], ["Okra"], ["OK"]].map(L.mainOf), [1, -1, -1, -1, 0]);
is("an app called like a property of every object is an app", L.byApp([{ app: "constructor", name: "x" }]).groups.length, 1);
is("letters", ["Élan", "alpha", "2048", "", "Ωmega"].map(L.letterOf), ["E", "A", "#", "#", "Ω"]);
is("apps for a phone, not for a desk", [{ id: "a", name: "A" }, { id: "b", name: "B", noDisplay: true }, { id: "nvim", name: "Neovim wrapper", runInTerminal: true },
    { id: "gammastep-indicator", name: "Gammastep" }, { id: "c", name: "" }].filter(L.onPhone).map(e => e.id), ["a"]);
is("what is typed is in a word, in a row", [["WhatsApp", "ta"], ["Calculator", "cat"], ["Wi-Fi", "wifi"], ["Rime Clock", "clo ri"], ["Notes", ""]].map(p => L.holds([p[0], undefined], p[1])), [false, false, true, true, true]);
{
    const was = ["a", "b", "c", "d"];
    is("the four used most, made up from the dock", [L.likely(["a", null, "b"], ["b", null, "c", "d", "e"], []), L.likely(["a", "b", "c", "d", "e"], ["f"], [])], [was, was]);
    is("the same four are not laid out again", [L.likely(["a", "b"], ["c", "d"], was) === was, L.likely(["b", "a"], ["c", "d"], was) === was, L.likely([], [], was)], [true, false, []]);
}
is("each letter once, where it starts", L.letters(["2048", "Alpha", "Amp", "Beta"]),
   [{ letter: "#", at: 0 }, { letter: "A", at: 1 }, { letter: "B", at: 3 }]);
is("past the strip's ends is its ends", [-0.2, 0, 0.5, 1, 1.4].map(d => L.under(d, 4)), [0, 0, 2, 3, 3]);

console.log("── the home screen ──");
const some = n => ({ id: n }), home = { dock: [some("p"), null, null, null], cells: [{ c: 3, r: 0, item: some("a") }, { c: 2, r: 0, item: some("b") }] };
const d = P.defaults(["Zed", "Firefox", "Camera", "Phone", "Chatty", "WhatsApp"].map(n => ({ id: n, name: n })));
is("a new phone's dock", d.dock.map(x => x.id), ["Phone", "Chatty", "Firefox", "Camera"]);
is("and the lowest row fills first, from the thumb's side", d.cells, [{ c: 3, r: 0, item: some("WhatsApp") }, { c: 2, r: 0, item: some("Zed") }]);
const old = P.fromFile({ dock: ["gone.a", null, "gone.b"], items: [{ row: 5, col: 4, app: "Settings" }] }), known = id => id === "Settings";
is("a layout kept from when hardly anything was installed gives way", P.bare(old, known, 40), true);
is("but not on a phone that still has hardly anything", P.bare(old, known, 3), false);
is("nor one with an app in the dock", P.bare(old, id => known(id) || id === "gone.a", 40), false);
is("a tool and what runs in a terminal are not put there", P.defaults([{ id: "gammastep-indicator", name: "Gammastep Indicator" }, { id: "nvim", name: "Neovim", terminal: true }, { id: "org.rimeos.Settings", name: "Rime Settings" }]),
   { dock: [some("org.rimeos.Settings"), null, null, null], cells: [] });
is("moved to a free place", P.move(home, { c: 3, r: 0 }, { c: 0, r: 4 }).cells, [{ c: 2, r: 0, item: some("b") }, { c: 0, r: 4, item: some("a") }]);
is("on another app: a folder", P.move(home, { c: 3, r: 0 }, { c: 2, r: 0 }).cells, [{ c: 2, r: 0, item: { name: "", apps: ["b", "a"] } }]);
is("on one in the dock: they change places", P.move(home, { c: 3, r: 0 }, { dock: 0 }), { dock: [some("a"), null, null, null], cells: [{ c: 2, r: 0, item: some("b") }, { c: 3, r: 0, item: some("p") }] });
is("back on itself, nothing", P.move(home, { dock: 0 }, { dock: 0 }), home);
const fold = P.move(home, { c: 3, r: 0 }, { c: 2, r: 0 });
is("a folder with one app left is that app", P.remove(fold, "a").cells, [{ c: 2, r: 0, item: some("b") }]);
is("a folder is not put in a folder", P.move(P.add(fold, "x"), { c: 2, r: 0 }, { c: 3, r: 0 }).cells.map(x => [x.c, x.item.apps || x.item.id]), [[3, ["b", "a"]], [2, "x"]]);
is("added nearest the thumb, once", [P.add(home, "n").cells[2], P.add(home, "a") === home], [{ c: 1, r: 0, item: some("n") }, true]);
is("the file and back", P.fromFile(P.toFile(fold)), fold);
is("rows count from the top in the file", P.toFile(home).items[0], { row: 5, col: 3, app: "b" });
is("what is not a layout is left out", P.fromFile({ dock: "x", items: [null, 3, { row: 9, col: 1, app: "a" }, { row: 1, col: 1 }, { row: 1.5, col: 1, app: "a" }, { row: 1, col: 1, app: "a" }, { row: 1, col: 1, app: "b" }] }),
   { dock: [null, null, null, null], cells: [{ c: 0, r: 4, item: some("a") }] });
const taken = (...at) => at.map(([c, r]) => ({ c: c, r: r }));
is("the stack: over the icons, across", P.stackAt(taken([3, 0], [2, 0], [3, 1])), { c: 0, r: 2, wide: 4 });
is("with the top row and one side full, beside them", P.stackAt(taken([0, 4], [1, 4], [2, 4], [3, 4], [3, 3], [3, 2], [3, 1], [3, 0])), { c: 0, r: 2, wide: 3 });
is("on the other side as well", P.stackAt(taken([0, 0], [0, 1], [0, 2], [0, 3], [0, 4])), { c: 1, r: 3, wide: 3 });
is("and nowhere on a full screen", P.stackAt(taken([1, 0], [1, 1], [1, 2], [1, 3], [1, 4])), null);
is("and what is not a file at all is none", [null, 3, {}, []].map(P.fromFile), [null, null, null, null]);
is("names become ids where they are known", P.resolve(home, n => n === "a" ? "org.a" : null).cells[0].item, some("org.a"));
const here = ["org.gnome.clocks", "sm.puri.Chatty", "firefox", "rime-web-some-bank", "org.example.Notes"];
is("an app asked for by its job is the one that does it", ["Clock", "Messages", "Browser", "Phone"].map(x => P.known(x, here)), ["org.gnome.clocks", "sm.puri.Chatty", "firefox", null]);
is("Rime's own comes first, and takes the place of one that is gone", [P.known("Clock", here.concat("org.rimeos.Clock")), P.known("org.gnome.clocks", ["org.rimeos.Clock"])], ["org.rimeos.Clock", "org.rimeos.Clock"]);
is("or by the last part of its id, if one alone fits", [P.known("Some Bank", here), P.known("notes", here), P.known("notes", here.concat("net.other.notes")), P.known("Bank", here)], ["rime-web-some-bank", "org.example.Notes", null, null]);

console.log("── the strips ──");
const px = (n, c) => Array(n).fill(c).join(" ");
is("an edge in one colour", S.edge(px(20, "32 80 128") + "\n"), "#205080");
is("with a button on it, still", S.edge(px(14, "255 255 255") + " " + px(6, "0 0 0")), "#ffffff");
is("a card nearly as wide as the page is not the page", S.edge(px(12, "21 21 21") + " " + px(400, "34 34 34") + " " + px(12, "21 21 21")), "#151515");
is("a picture has none", S.edge(px(10, "255 0 0") + " " + px(10, "0 0 255")), "");
is("nor has half an answer", ["", "1 2 3", px(20, "1 2 x")].map(S.edge), ["", "", ""]);
is("dark writing on white and yellow, light on black and blue", [[1, 1, 1], [1, 0.9, 0.2], [0, 0, 0], [0.12, 0.3, 0.5]].map(c => S.light(...c)), [true, true, false, false]);

// ── Somebody's own wallpaper (dimming.js) ────────────────────────────────────
const D = require(path.join(SRC, "mobile", "dimming.js"));
const flat = (v, w, h) => { const d = []; for (let i = 0; i < w * h; i++) d.push(v, v, v, 255); return d; };
const lit = D.edges(flat(255, 6, 30), 6, 30), left = 255 * (1 - lit[0]);
is("white is brought down to where white words stand out 3 to 1", 1.05 / (D.luminance(left, left, left) + 0.05) >= 2.99 && lit[0] < 0.45, true);
is("behind the words, and not in the middle", [lit.length, lit[6] > 0, lit[7], lit[8], lit[9] > 0], [D.BANDS + 1, true, 0, 0, true]);
is("what is dark enough is left as it is", D.edges(flat(120, 6, 30), 6, 30).every(e => e === 0), true);

console.log("mobile-logic-test: passed=" + passed + " failed=" + failed);
process.exit(failed ? 1 : 0);
