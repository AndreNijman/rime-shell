#!/usr/bin/env node
// The new look of Settings, as far as a file reader can check it: that the
// search list and the pages agree, and where a display lands when it is moved.
//
//     node tests/settings-look-test.js
//
// tests/run-settings-look-test.sh opens the real window.

"use strict";

const fs = require("fs"), path = require("path"), assert = require("assert");
const SRC = process.env.RIME_SHELL_SRC || path.join(__dirname, "..", "src");
const index = require(path.join(SRC, "services/settings-index.js"));
const A = require(path.join(SRC, "services/config_tab/arrange.js"));

let failed = 0, ran = 0;
function test(name, f) {
    ran++;
    try { f(); console.log("ok   " + name); }
    catch (e) { failed++; console.log("FAIL " + name + "\n     " + e.message); }
}
const read = f => fs.readFileSync(path.join(SRC, f), "utf8");

// ── The list and the pages ──────────────────────────────────────────────────
const registry = read("nexus/PageRegistry.qml");
const list = registry.slice(registry.indexOf("_newList: ["), registry.indexOf("_newPages: {"));
const pages = [...list.matchAll(/\{ id: "([^"]+)",\s+group: "([^"]+)", title: "([^"]+)".*?art: "([^"]+)", subtitle: "([^"]+)"/g)]
    .map(m => ({ id: m[1], group: m[2], title: m[3], art: m[4], subtitle: m[5] }));
const FILES = { appearance: ["Appearance"], keybinds: ["Keybinds"], "remote-devices": ["RemoteDevices"], "remote-pair": ["RemotePair"] };
function source(id) {
    const n = (FILES[id] || [id[0].toUpperCase() + id.slice(1)])[0];
    return ["pages/" + n + "Look.qml", "pages/" + n + "Page.qml", n + "Page.qml"]
        .map(f => path.join(SRC, "services/config_tab", f)).filter(f => fs.existsSync(f))
        .map(f => fs.readFileSync(f, "utf8")).join("\n");
}

test("every page of the new look is a page of the Shell, once", () => {
    assert(pages.length >= 21, "only " + pages.length + " pages were read from PageRegistry");
    const all = registry.slice(registry.indexOf("allPages: ["));
    for (const p of pages) assert(all.includes('"id": "' + p.id + '"'), p.id + " is not in allPages");
    assert.strictEqual(new Set(pages.map(p => p.id)).size, pages.length);
});
test("no page of the Shell is missing from the new look", () => {
    const all = [...registry.slice(registry.indexOf("allPages: [")).matchAll(/"id": "([^"]+)"/g)].map(m => m[1]);
    for (const id of all) assert(pages.some(p => p.id === id), id + " has no place in the new list");
});
test("every page can be found, and the list names no other", () => {
    for (const p of pages) assert(index.PAGES[p.id], p.id + " has no rows in settings-index.js");
    for (const id in index.PAGES) assert(pages.some(p => p.id === id), id + " is not a page");
});
test("every row of the list is written on its page", () => {
    const missing = [];
    for (const r of index.ROWS) {
        const page = pages.find(p => p.id === r.page);
        if (r.name === page.title || r.section === "" && ["keybinds", "privacy", "firewall", "remote-devices", "remote-pair", "gaming", "desktops"].includes(r.page)) continue;
        if (!source(r.page).includes('"' + r.name + '"')) missing.push(r.page + ": " + r.name);
    }
    assert.deepStrictEqual(missing, []);
});
test("a row that only one bar has is found with that bar and no other", () => {
    const has = (bar, q) => index.find(q, pages, bar).some(r => r.title.toLowerCase() === q);
    assert(has("drift", "slant") && !has("floe", "slant") && !has("thaw", "slant"));
    assert(has("floe", "distance from the edge") && !has("drift", "distance from the edge"));
    for (const bar of ["drift", "floe", "thaw"]) assert(has(bar, "bar height"), bar);
    assert(has("drift", "bar corners") && has("floe", "bar corners") && !has("thaw", "bar corners"));
});
test("Shape has nothing of the classic bar's while a new bar is in use", () => {
    const look = read("services/config_tab/pages/AppearanceLook.qml");
    for (const key of ["borderWidth", "notchRadius", "notchHeight"]) assert(!look.includes(key), key);
    assert(!/classic bar only/i.test(look));
});
test("no property hides a function of the same name in SettingsService", () => {
    const text = read("services/SettingsService.qml");
    const own = re => [...text.matchAll(re)].map(m => m[1]);
    const functions = own(/^ {4}function (\w+)/gm);
    assert(functions.includes("isDefault"));
    assert.deepStrictEqual(own(/^ {4}(?:readonly )?property \w+\s+(\w+)/gm).filter(p => functions.includes(p)), []);
});
test("a search finds a row by its name, by its other words, and nothing for nonsense", () => {
    const top = q => index.find(q, pages)[0];
    assert.strictEqual(top("night").title, "Night light");
    assert.strictEqual(top("night").page, "display");
    assert.strictEqual(top("dnd").title, "Do not disturb");
    assert.strictEqual(top("firewall").jump, "", "a page comes before its own rows");
    assert.strictEqual(index.find("natural", pages).filter(r => r.page === "input").length, 2);
    assert.deepStrictEqual(index.find("zzz", pages), []);
    assert.deepStrictEqual(index.find("   ", pages), []);
    assert(index.find("a", pages).length <= 30);
});
test("a search shows nothing of a page that is not listed", () => {
    const some = pages.filter(p => p.id !== "agents");
    assert(index.find("sandbox", pages).some(r => r.page === "agents"));
    assert(!index.find("sandbox", some).some(r => r.page === "agents"));
});

// ── Displays ────────────────────────────────────────────────────────────────
const out = (name, x, y, w, h, more) => Object.assign({ name, x, y, scale: 1, transform: "normal", mode: { width: w, height: h } }, more);
const two = () => [out("A", 0, 0, 1920, 1080), out("B", 1920, 0, 1920, 1080)];
const rect = (o, at) => { const s = A.size(o); return { x: at[0], y: at[1], w: s[0], h: s[1] }; };

test("a display's size follows its scale and its turn", () => {
    assert.deepStrictEqual(A.size(out("A", 0, 0, 2880, 1800, { scale: 1.5 })), [1920, 1200]);
    assert.deepStrictEqual(A.size(out("A", 0, 0, 1920, 1080, { transform: "90" })), [1080, 1920]);
    assert.deepStrictEqual(A.size(out("A", 0, 0, 1920, 1080, { transform: "180" })), [1920, 1080]);
});
test("a dropped display touches a neighbour and covers none", () => {
    for (const [x, y] of [[100, 100], [1900, 40], [2500, 1000], [-3000, 5], [300, -900], [0, 0], [4000, 4000]]) {
        const l = two(), at = A.snap(l, "B", x, y), b = rect(l[1], at), a = A.box(l[0]);
        assert(!A.overlaps(a, b), "covers at " + x + "," + y);
        assert(b.x <= a.x + a.w && b.x + b.w >= a.x && b.y <= a.y + a.h && b.y + b.h >= a.y, "loose at " + x + "," + y);
    }
});
test("tops line up when they are close", () => assert.deepStrictEqual(A.snap(two(), "B", 1930, 40), [1920, 0]));
test("the top left of all displays is 0, 0", () => {
    assert.deepStrictEqual(A.place(two(), "B", -1920, 0), { A: [1920, 0], B: [0, 0] });
});
test("a display that is off takes no place", () => {
    const l = two(); l[1].enabled = false;
    assert.deepStrictEqual(A.place(l, "A", 50, 50), { A: [0, 0] });
});
test("an arrow key steps, and passes no neighbour", () => {
    assert.deepStrictEqual(A.step(two(), "B", 0, 1, 10), [1920, 10]);
    const at = A.step(two(), "B", -1, 0, 10), b = rect(two()[1], at);
    assert(!A.overlaps(A.box(two()[0]), b));
    assert.deepStrictEqual(A.step([], "B", 1, 0, 10), [0, 0]);
});
test("the drawing holds every display", () => {
    const f = A.fit(two(), 760, 250, 40, 40, 0.2);
    for (const o of two()) {
        const b = A.box(o);
        assert(b.x * f.z + f.ox >= 0 && (b.x + b.w) * f.z + f.ox <= 760 && b.y * f.z + f.oy >= 0 && (b.y + b.h) * f.z + f.oy <= 250);
    }
});

console.log((ran - failed) + " of " + ran + " passed");
process.exit(failed ? 1 : 0);
