#!/usr/bin/env node
// ─────────────────────────────────────────────────────────────────────────────
//  What Rime Computers says and which key it names
//  (src/apps/computers/format.js), without a screen.
//
//      node tests/computers-app-logic-test.js
//
//  Wanted answers are literals. The app itself, driven by touch, is
//  tests/run-computers-app-test.sh.
// ─────────────────────────────────────────────────────────────────────────────
"use strict";

const fs = require("fs");
const path = require("path");
const SRC = process.env.RIME_SHELL_SRC || path.join(__dirname, "..", "src");
// `.pragma library` is QML's, not JavaScript's.
const text = fs.readFileSync(path.join(SRC, "apps", "computers", "format.js"), "utf8").replace(/^\.pragma library$/m, "");
const mod = { exports: {} };
new Function("module", text)(mod);
const F = mod.exports;

let passed = 0, failed = 0;
function is(name, got, want) {
    const a = JSON.stringify(got), b = JSON.stringify(want);
    if (a === b) { passed++; console.log("  PASS  " + name); }
    else { failed++; console.log("  FAIL  " + name + "  [got " + a + ", wanted " + b + "]"); }
}

const now = 1e12, ago = s => F.ago(now - s * 1000, now);
is("how long ago", [0, 59, 60, 3599, 3600, 86399, 86400].map(ago), ["now", "now", "1 min", "59 min", "1 h", "23 h", "1 d"]);
is("a time that is not known says nothing", [F.ago(0, now), F.ago(undefined, now)], ["", ""]);
is("a computer whose clock is ahead", F.ago(now + 90000, now), "now");

is("a computer that is not there says so and claims nothing else",
   ["connecting", "waiting", "refused", "off"].map(phase => F.computerLine({ phase, known: true, live: 3, status: { battery: 50 } })),
   ["Connecting…", "Can’t reach it. Trying again", "It no longer accepts this phone", "Not connected"]);
is("connected and nothing heard yet", F.computerLine({ phase: "up", known: false, live: 0 }), "Connected");
is("one agent", F.computerLine({ phase: "up", known: true, live: 1 }), "1 agent");
is("battery and lock", F.computerLine({ phase: "up", known: true, live: 0, status: { battery: 81, charging: true, locked: true } }),
   "No agents, 81%, charging, locked");
is("a battery at zero is still a battery", F.computerLine({ phase: "up", known: true, live: 2, status: { battery: 0 } }), "2 agents, 0% battery");

const s = (id, live, needs, last) => ({ id, live, needs, last });
const list = [s(1, false, false, 900), s(2, true, false, 100), s(3, true, true, 50), s(4, true, false, 300), s(5, true, false, 300)];
is("live first, then the ones waiting, then the newest", F.sorted(list).map(x => x.id), [3, 5, 4, 2, 1]);
is("the terminal's row opens the running one that did something last", [F.latest(list).id, F.latest([s(1, false, false, 9)]), F.latest(undefined)], [4, null, null]);
is("and the list it was given is left alone", list.map(x => x.id), [1, 2, 3, 4, 5]);
is("no list is an empty one", F.sorted(undefined), []);

is("an agent at work", F.sessionLine({ live: true, label: "working", sub: "Claude", last: now - 180000 }, now), "Working, quiet for 3 min");
is("one that ended without a word", F.sessionLine({ live: false, label: "unknown", last: 0 }, now), "Ended");
is("one that waits says only that", F.sessionLine({ live: true, needs: true, label: "waiting for you", last: now - 180000 }, now), "Waiting for you");
is("one that failed a while ago", F.sessionLine({ live: false, label: "failed", last: now - 7200000 }, now), "Failed 2 h ago");
is("one still going that has not said is not called ended", F.sessionLine({ live: true, label: "unknown", last: 0 }, now), "Running");
is("a paused one", F.sessionLine({ live: true, paused: true, label: "working" }, now), "Paused");

is("a mistyped code says what to do, anything else is passed on",
   ["The code did not match, so the two computers did not pair; that code is now used up", "It is not on this network."].map(m => F.joinRefused(m, "desk")),
   ["That code didn’t match. Show a new one on desk.", "It is not on this network."]);

const up = { id: "a", name: "desk", phase: "up" }, down = { id: "b", name: "lap", phase: "waiting" };
const asks = { a: { approvals: [{ id: 7, fingerprint: "f1" }] }, b: { approvals: [{ id: 7, fingerprint: "f2" }] } };
is("what waits, on every computer, each under its own key", F.waiting([up, down], asks).map(w => [w.machine, w.up, w.key]),
   [["desk", true, "a 7 f1"], ["lap", false, "b 7 f2"]]);
asks.a.approvals[0].fingerprint = "f9";
is("one that changed is a different one", F.waiting([up], asks)[0].key, "a 7 f9");
is("nothing waits", F.waiting([up], {}), []);

is("the question is worded here, and an unknown tool is named", ["run_command", "Bash", "deploy_site", "constructor", ""].map(F.question),
   ["Run a command?", "Run a command?", "Use deploy_site?", "Use constructor?", "Use a tool?"]);

const Qt = { ShiftModifier: 0x02000000, ControlModifier: 0x04000000, AltModifier: 0x08000000,
    Key_Escape: 0x01000000, Key_Tab: 0x01000001, Key_Backtab: 0x01000002, Key_Backspace: 0x01000003, Key_Return: 0x01000004,
    Key_Enter: 0x01000005, Key_Insert: 0x01000006, Key_Delete: 0x01000007, Key_Home: 0x01000010, Key_End: 0x01000011,
    Key_Left: 0x01000012, Key_Up: 0x01000013, Key_Right: 0x01000014, Key_Down: 0x01000015, Key_PageUp: 0x01000016,
    Key_PageDown: 0x01000017, Key_F1: 0x01000030, Key_F12: 0x0100003b };
is("keys by name", ["Escape", "Backtab", "Enter", "PageUp", "F1", "F12"].map(k => F.keyName(Qt["Key_" + k], Qt)),
   ["escape", "tab", "enter", "pageup", "f1", "f12"]);
is("a letter has no name", F.keyName(0x41, Qt), "");
is("the terminal's numbers for Shift, Alt and Ctrl", [0, Qt.ShiftModifier, Qt.AltModifier, Qt.ControlModifier, Qt.ShiftModifier | Qt.ControlModifier].map(m => F.modBits(m, Qt)), [0, 1, 2, 4, 5]);
is("the letter under Ctrl", [F.keyLetter(0x43, false), F.keyLetter(0x43, true), F.keyLetter(Qt.Key_F1, false)], ["c", "C", ""]);

console.log("\ncomputers-app-logic-test: passed=" + passed + " failed=" + failed);
process.exit(failed ? 1 : 0);
