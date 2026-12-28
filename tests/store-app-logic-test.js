#!/usr/bin/env node
// ─────────────────────────────────────────────────────────────────────────────
//  What Rime Apps says about an app (src/apps/store/words.js), without a
//  screen.
//
//      node tests/store-app-logic-test.js
//
//  Wanted answers are literals. The app itself, driven by touch, is
//  tests/run-store-app-test.sh.
// ─────────────────────────────────────────────────────────────────────────────
"use strict";

const fs = require("fs");
const path = require("path");
const SRC = process.env.RIME_SHELL_SRC || path.join(__dirname, "..", "src");
// `.pragma library` is QML's, not JavaScript's.
const text = fs.readFileSync(path.join(SRC, "apps", "store", "words.js"), "utf8").replace(/^\.pragma library$/m, "");
const W = new Function(text + "; return { size, fit, step, standing, mark, updates, date, warnings, host, removable, small, pick, without, waits, repo, sources, signed }")();

let passed = 0, failed = 0;
function is(name, got, want) {
    const a = JSON.stringify(got), b = JSON.stringify(want);
    if (a === b) { passed++; console.log("  PASS  " + name); }
    else { failed++; console.log("  FAIL  " + name + "  [got " + a + ", wanted " + b + "]"); }
}

is("sizes", [0, undefined, 5000, 4.2e6, 182e6, 1.16e9, 48e9].map(W.size), ["", "", "under 1 MB", "4 MB", "182 MB", "1.2 GB", "48 GB"]);
is("what fits", ["phone", "unknown", "wide", ""].map(W.fit), ["", "May not fit a phone’s screen", "Made for a bigger screen", ""]);

const job = (step, done, act) => ({ id: "a.b.C", kind: "flathub", act: act || "install", step: step, done: done || 0 });
is("how far a download is", W.step(job("downloading", 0.629)), "Downloading, 62%");
is("never past the end", W.step(job("downloading", 1.4)), "Downloading, 100%");
is("a failure is of what was asked", ["install", "update", "remove"].map(a => W.step(job("failed", 0, a))), ["Not installed", "Not updated", "Not removed"]);

const c = { kind: "flathub", id: "a.b.C", "with": "" }, droid = { kind: "android", id: "a.b.C", "with": "" };
const none = { installed: {}, updates: [], jobs: [], android: { there: "absent" } };
const has = { installed: { "a.b.C": {} }, updates: [{ id: "a.b.C" }], jobs: [], android: { there: "ready", installed: {}, updates: [] } };
is("not here", W.standing(c, none), "");
is("here and old", W.standing(c, has), "update");
const week = 7 * 86400, A = { kind: "flathub", id: "a" }, B = { kind: "flathub", id: "b" }, shelves = [{ title: "One", apps: [c, A] }, { title: "Two", apps: [B] }];
is("another on the cover each week", [0, 1, 2, 3].map(n => W.pick(shelves, none, n * week).id), ["a.b.C", "a", "b", "a.b.C"]);
// Day 0 was a Thursday, so the fourth day after it is the first Monday.
is("from Monday to Sunday", [3.99, 4, 10.99, 11].map(d => W.pick(shelves, none, d * 86400).id), ["a.b.C", "a", "a", "b"]);
is("never one that is on the phone", [0, 1, 2].map(n => W.pick(shelves, has, n * week).id), ["a", "b", "a"]);
is("nor one of nothing", [W.pick([], none, 0), W.pick(undefined, none, 0)], [null, null]);
is("a shelf left empty goes", W.without(shelves, B), [{ title: "One", apps: [c, A] }]);
is("small enough to get from a list", [[1e8, 5e8], [1.1e8, 5e8], [1e6, 5e9]].map(v => W.small({ download: v[0], space: v[1] }, { free: 1e9 })), [true, false, false]);
is("waiting for an update, or getting one", [W.waits(c, has), W.waits(c, none), W.waits(c, { ...none, jobs: [job("downloading", 0, "update")] }), W.waits(c, { ...none, jobs: [job("downloading", 0, "install")] })], [true, false, true, false]);
is("an Android app of the same name is another app", W.standing(droid, has), "");
is("one that came with Rime", W.standing(Object.assign({}, c, { "with": "c" }), none), "own");
is("a job is said before all else", W.standing(c, Object.assign({}, has, { jobs: [job("downloading", 0.5)] })), "job");
is("the end of its row", [none, has, Object.assign({}, has, { updates: [] }), Object.assign({}, has, { jobs: [job("downloading", 0.5)] })].map(s => W.mark(c, s)), ["", "Update", "On this phone", "50%"]);
is("updates of both kinds", W.updates({ updates: [{ id: "a" }], android: { updates: [{ id: "b" }] } }).length, 2);
is("no Android, no trouble", W.updates(none), []);

is("a date", [W.date(1788220800), W.date(0)], ["1 September 2026", ""]);
is("F-Droid’s warnings in words", W.warnings(["Ads", "SomethingNew"]), ["Shows ads", "SomethingNew"]);
const R = o => Object.assign({ name: "F-Droid", on: true, own: false, about: "Free apps", why: "", list: "ready", count: 5129, size: 26e6 }, o);
is("a repository, however it stands", [R(), R({ on: false }), R({ list: "loading" }), R({ list: "ask" }), R({ why: "Can’t reach F-Droid." })].map(W.repo),
    ["5,129 apps", "Free apps", "Getting its list", "Its list isn’t here yet. It is about 26 MB", "Can’t reach F-Droid."]);
is("what Android apps come from", [[], [R()], [R(), R({ name: "IzzyOnDroid" })], [R(), R(), R()], [R({ on: false })]].map(r => W.sources({ repos: r, count: 6053 })),
    ["", "6,053 from F-Droid", "6,053 from F-Droid and IzzyOnDroid", "6,053 from 3 repositories", ""]);
is("who vouches for a file", [{ listed: "F-Droid" }, { here: {} }, {}].map(a => W.signed(a).slice(0, 34)), ["The same signature as in F-Droid", "The same signature as the one on t", "Rime doesn’t know who this is. Tru"]);
is("where a link goes", ["https://www.example.org/a?b", "http://example.org:80", "file:///etc", "", undefined].map(W.host), ["example.org", "example.org", "", "", ""]);

is("a Flatpak’s launcher", W.removable("a.b.C", ["/usr/bin/flatpak", "run", "--branch=stable", "--command=c", "a.b.C", "@@u", "@@"]), { kind: "flathub", id: "a.b.C" });
is("an Android app’s", W.removable("waydroid.org.example.notes", ["waydroid", "app", "launch", "org.example.notes"]), { kind: "android", id: "org.example.notes" });
is("one that came with Rime cannot be removed", [["fractal"], ["flatpak", "list"], ["notflatpak", "run", "a.b.C"], []].map(a => W.removable("x", a)), [null, null, null, null]);

console.log("\nstore-app-logic-test: passed=" + passed + " failed=" + failed);
process.exit(failed ? 1 : 0);
