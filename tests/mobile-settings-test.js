#!/usr/bin/env node
// The phone's Settings: what its search finds, what it makes of nmcli, mmcli,
// passwd and the hardware check, and that every page it lists is there.
"use strict";
const assert = require("assert"), fs = require("fs"), path = require("path");
const dir = path.join(__dirname, "../src/mobile/settings");
const P = require(dir + "/pages.js"), S = require(dir + "/system.js");
let n = 0;
const eq = (got, want, what) => { assert.deepStrictEqual(got, want, what); n++; };

// ── the pages ────────────────────────────────────────────────────────────────
for (const p of P.PAGES) eq(fs.existsSync(path.join(dir, p.file)), true, p.file);
eq(new Set(P.PAGES.map(p => p.id)).size, P.PAGES.length, "ids are unique");
eq(P.page("nowhere"), null);

// ── what is kept ─────────────────────────────────────────────────────────────
// A setting with no handler of its own works until the next start, and is gone.
const service = fs.readFileSync(path.join(__dirname, "../src/services/SettingsService.qml"), "utf8");
const keys = JSON.parse("[" + /_keys: \[([^\]]*)\]/.exec(service)[1] + "]");
eq(keys.filter(k => !new RegExp("on" + k[0].toUpperCase() + k.slice(1) + "Changed:.*_scheduleSave\\(\\)").test(service)), [], "every setting is saved when it changes");

// ── search ───────────────────────────────────────────────────────────────────
const first = q => { const r = P.find(q)[0]; return r ? [r.page, r.title] : null; };
eq(P.find(""), []);
eq(P.find("   "), []);
eq(first("wi"), ["network", "Wi-Fi"]);
eq(first("bluetooth"), ["devices", "Bluetooth"]);
eq(first("dark"), ["display", "Dark theme"]);
eq(first("pin"), ["lock", "Change PIN"]);
eq(first("headphones"), ["earbuds", "Earbuds"], "by what it is also called");
eq(first("storage"), ["storage", "Storage"]);
eq(P.find("earbuds")[0].where, "Bluetooth", "and says what it is under");
eq(P.chain(""), []); eq(P.chain("battery"), ["battery"]); eq(P.chain("watch"), ["devices", "watch"]);
for (const p of P.PAGES) if (p.under) eq(P.page(p.under) !== null && !P.page(p.under).under, true, p.id + " is under a page of the first one");
eq(first("sound"), ["sound", "Sound"], "a page before what is on it");
eq(first("buttons"), ["touch", "Bottom of the screen"]);
eq(first("change pin"), ["lock", "Change PIN"]);
eq(P.find("dark bluetooth"), [], "every word has to be found");
eq(P.find("(.*"), [], "not a pattern");

// ── a new PIN ────────────────────────────────────────────────────────────────
eq(P.pinProblem("2580", "482913", "482913"), "");
for (const [a, b, c] of [["", "482913", "482913"], ["2580", "4829", "4829"], ["2580", "482913", "482914"],
                         ["482913", "482913", "482913"], ["2580", "111111", "111111"], ["2580", "123456", "123456"], ["2580", "654321", "654321"]])
    eq(P.pinProblem(a, b, c) !== "", true, [a, b, c].join());
eq(P.seconds(30), "30 seconds"); eq(P.seconds(60), "1 minute"); eq(P.seconds(300), "5 minutes");

// ── what passwd says (Linux-PAM and shadow, measured) ────────────────────────
eq(S.passwdProblem(0, "passwd: password updated successfully"), "");
eq(S.passwdProblem(10, "Current password: passwd: Authentication token manipulation error\npasswd: password unchanged"), "Your current PIN or password was not right");
eq(S.passwdProblem(10, "New password: Retype new password: You must choose a longer password.\npasswd: Authentication token manipulation error"), "The system wants a longer one");
eq(S.passwdProblem(10, "BAD PASSWORD: it is based on a dictionary word\npasswd: Authentication token manipulation error"), "The system refused it as too easy to guess");
eq(S.passwdProblem(127, ""), "This system has no way to change it here");
eq(S.passwdProblem(3, "?"), "It was not changed (passwd ended with 3)");

// ── nmcli ────────────────────────────────────────────────────────────────────
eq(S.fields("a\\:b:c\\\\:"), ["a:b", "c\\", ""]);
eq(S.vpns("u1:wireguard:yes:Home\\: NAS\nu2:802-11-wireless:yes:HomeNet\nu3:vpn:no:Work\n"),
   [{ uuid: "u1", active: true, name: "Home: NAS" }, { uuid: "u3", active: false, name: "Work" }]);
eq(S.vpns(""), []);

// ── storage ──────────────────────────────────────────────────────────────────
const disk = (mount, usedStr, totalStr) => ({ mount, usedStr, totalStr });
eq(S.mainDisk([]), null);
eq(S.mainDisk([disk("/boot"), disk("/")]).mount, "/");
eq(S.mainDisk([disk("/"), disk("/home")]).mount, "/home", "where a person's files are");
const G = 1024;
eq(S.space({ totalMib: 128 * G, freeMib: 90 * G }), { value: 38, part: 38 / 128, of: "of 128 GB" });
eq(S.space({ totalMib: 4 * G, freeMib: 4 * G - 900 }), { value: 900, part: 900 / (4 * G), of: "MB of 4 GB" });
eq(S.space({ totalMib: 0, freeMib: 0 }).part, 0);
eq(S.plugged([{ mount: "/", totalMib: 9 }, { mount: "/opt/tool", totalMib: 9 }, { mount: "/run/media/me/My Disk", totalMib: 9 }, { mount: "/mnt/card", totalMib: 9 }, { mount: "/mnt/empty", totalMib: 0 }]).map(p => p.name), ["My Disk", "card"]);

// ── mmcli ────────────────────────────────────────────────────────────────────
eq(S.sleep("on\n", 0), { on: true, why: "" });
eq(S.sleep("off: turned off by hand\n", 0), { on: false, why: "" });
eq(S.sleep("off: the phone went to sleep at 80% and had to be restarted", 0).why, "Turned itself off: the phone went to sleep at 80% and had to be restarted");
eq(S.sleep("off until a restart: 5 sleeps in a row failed, last at usb", 0).why, "Turned itself off until a restart: 5 sleeps in a row failed");
eq([S.sleep("", 127), S.sleep("usage: rime-power", 2), S.sleep("off: this version doesn't sleep by itself", 0), S.sleep("something new", 0)], [null, null, null, null]);
const modem = (generic, g3) => S.modem(JSON.stringify({ modem: { generic, "3gpp": g3 } }), 0);
eq(S.modem("", 127).found, false);
eq(S.modem("error: couldn't find modem", 1).line, "No modem found");
eq(modem({ state: "failed", "state-failed-reason": "sim-missing" }).line, "No SIM");
eq(modem({ state: "locked" }).line, "SIM is locked");
eq(modem({ state: "connected", "access-technologies": ["lte"], "signal-quality": { value: "71" } }, { "operator-name": "Telstra" }),
   { found: true, line: "Telstra", detail: "LTE, 71% signal" });
eq(modem({ state: "registered", "access-technologies": ["--"], "signal-quality": { value: "--" } }, { "operator-name": "--" }),
   { found: true, line: "On a network", detail: "" });

// ── the hardware check ───────────────────────────────────────────────────────
const said = JSON.stringify({ parts: [
    { id: "a", label: "A", glyph: "", state: "found", detail: "x", test: "touch" }, { id: "b", label: "B", glyph: "", state: "missing", detail: "" },
    { id: "c", label: "C", glyph: "", state: "unknown", detail: "" }, { id: "d", label: "D", glyph: "", state: "found", detail: "" }] });
eq(S.parts("nonsense", {}), null, "unreadable is not an empty phone");
eq(S.parts(said, {}).map(p => p.tone), ["found", "off", "unknown", "found"], "a driver is never 'works'");
const judged = S.parts(said, { a: { works: true }, b: { works: true }, d: { works: false } });
eq(judged.map(p => p.tone), ["good", "off", "unknown", "bad"], "no driver outranks an old answer");
eq(S.summary(judged), "1 of 4 works. 1 doesn’t, 1 has no driver, 1 not known.");
eq(S.access({ native: true, id: "any native application", controllable: 0 }, "").name, "Apps that came with the system");
eq(["Files", ""].map(name => S.access({ native: false, id: "org.x.Y", controllable: 1 }, name)),
   [{ name: "Files", detail: "1 permission you can turn off" }, { name: "org.x.Y", detail: "1 permission you can turn off" }]);
eq(S.access({ native: false, id: "x", controllable: 0 }, "X").detail, "Nothing you can turn off");
console.log("mobile-settings-test: " + n + " checks passed");
