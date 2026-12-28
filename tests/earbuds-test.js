#!/usr/bin/env node
// What Rime makes of `rime-buds watch`, and what it asks rime-buds for.
"use strict";
const assert = require("assert"), fs = require("fs"), path = require("path");
const B = require(path.join(__dirname, "../src/services/earbuds/earbuds.js"));
const line = fs.readFileSync(path.join(__dirname, "fixtures/rime-buds-state.json"), "utf8");
let n = 0;
const eq = (got, want, what) => { assert.deepStrictEqual(got, want, what); n++; };
const but = change => { const s = JSON.parse(line); change(s); return s; };
const s = B.parse(line);

eq(B.parse("not json"), null);
eq(B.parse('{"v":2,"daemon":true}'), null, "another version is not guessed at");
eq(B.parse("null"), null);
eq(B.connected(s), true);
eq(B.connected(null), false);
eq(B.connected(but(s => { s.device = null; })), false);
eq(B.connected(but(s => { s.daemon = false; })), false);
eq(B.connected(but(s => { s.device.connected = false; })), false);

eq(B.batteries(s).map(b => [b.text, b.low]), [["Left 84%", false], ["Right 18%", true], ["Case, last seen 48%", false]]);
eq(B.batteries(but(s => { s.wearing.right = false; }))[2].text, "Case 48%, charging", "live while an earbud may be in it");
eq(B.batteries(but(s => { s.battery.left = null; })).length, 2, "one not known is left out, not 0%");
eq(B.batteries(but(s => { s.battery = { left: null, right: null, case: null }; })).map(b => b.text), ["Earbuds 80%"], "BlueZ's own number is the last resort");
eq(B.batteries(but(s => { s.battery = { left: null, right: null, case: null }; s.device.bluez_battery = null; })), []);
eq(B.batteries(null), []);

eq(B.brief(s), "18%, quiet", "the emptier one, and what they do about noise");
eq(B.brief(but(s => { s.battery = {}; s.noise.mode = "off"; })), "");
eq(B.brief(null), "");

eq(B.brief(s), "18%, quiet", "the emptier one, and what they do about noise");
eq(B.brief(but(s => { s.battery = {}; s.noise.mode = "off"; })), "");
eq(B.brief(null), "");

eq(B.trouble(s), "");
eq(B.trouble(but(s => { s.link = "closed"; })), "", "a channel at rest is no trouble");
eq(B.trouble(but(s => { s.link = "busy"; })) !== "", true);
eq(B.trouble(but(s => { s.link = "failed"; })) !== "", true);
eq(B.trouble(but(s => { s.disabled = true; })) !== "", true);
eq(B.notWorn(s), false);
eq(B.notWorn(but(s => { s.wearing.left = false; })), false, "one is enough");
eq(B.notWorn(but(s => { s.wearing = { left: false, right: false }; })), true);
eq(B.notWorn(but(s => { s.wearing = null; })), false, "not known does not lock the controls");

for (let l = 1; l <= 20; l++) eq(B.barToLevel(B.levelToBar(l, [1, 20]), [1, 20]), l);
eq(B.barToLevel(-1, [1, 20]), 1); eq(B.barToLevel(2, [1, 20]), 20); eq(B.levelToBar(5, [5, 5]), 0);

eq(B.value(s, "noise"), "nc"); eq(B.value(s, "ambient-level"), 10); eq(B.value(s, "auto-ambient"), false);
eq(B.value(s, "touch-left"), "noise"); eq(B.value(s, "equaliser"), "off"); eq(B.value(s, "connection-mode"), "quality");
eq(B.value(s, "one-bud-noise"), false); eq(B.value(s, "voice-volume"), 0);
eq(B.value(but(s => { s.noise = null; s.touch = null; s.equaliser = null; s.dsee = null; }), "noise"), null);
eq(B.value(but(s => { s.dsee = null; }), "dsee"), null, "null is not off");
eq(B.value(s, "nonsense"), null); eq(B.value(null, "noise"), null);

eq(B.args("multipoint", true), ["rime-buds", "set", "multipoint", "--", "on"]);
eq(B.args("voice-volume", -2), ["rime-buds", "set", "voice-volume", "--", "-2"]);
eq(B.args("equaliser-bands", [-1, 0, 2]), ["rime-buds", "set", "equaliser-bands", "--", "-1", "0", "2"]);
eq(B.args("equaliser-bands", { 0: 1, 1: -2, length: 2 }).slice(4), ["1", "-2"], "a list from QML");
eq(B.problem("rime-buds: the earbuds are not connected\n"), "The earbuds are not connected");
eq(B.problem(""), "The earbuds did not make the change");
eq(B.presets(s).length, 9); eq(B.presets(null), []);
eq(B.editable("user-1"), true); eq(B.editable("heavy"), false); eq(B.editable(null), false);
eq(B.BANDS.length, 10); eq(B.gain(3), "+3"); eq(B.gain(-3), "-3"); eq(B.gain(0), "0");

// Your other computers, as `rime remote earbuds --json` prints them.
const at = (computers, more) => B.across(JSON.stringify(Object.assign({ address: "00:11:22:33:44:55", name: "WF-1000XM6", connected: false, error: null, computers }, more)));
const desk = { id: "AAAA", name: "desk", connected: true, battery: { left: 80, right: 75, case: 50 } };
eq(B.known(s), true); eq(B.known(but(s => { s.device.connected = false; })), true); eq(B.known(but(s => { s.device = null; })), false); eq(B.known(null), false);
eq(B.across(""), null); eq(B.across('{"error":"no computers"}'), null, "a refusal is no answer"); eq(B.across('{"connected":"yes","computers":[]}'), null);
eq(B.elsewhere(null), ""); eq(B.elsewhere(at([])), "");
eq(B.elsewhere(at([{ id: "B", name: "lap", connected: false, why: "offline" }, desk])), "Connected to desk. Left 80%, right 75%");
eq(B.elsewhere(at([{ id: "A", name: "desk", connected: true }])), "Connected to desk", "a battery nobody read is not shown");
eq(B.elsewhere(at([{ id: "A", name: "desk", connected: true, battery: { right: 0 } }])), "Connected to desk. Right 0%");
eq(B.elsewhere(at([desk, { id: "B", name: "lap", connected: true }])), "Connected to desk and lap. Left 80%, right 75%");
eq(B.elsewhere(at([{ id: "A", name: "a\n\u202eb" + "x".repeat(200), connected: true }])).length, "Connected to ".length + 80, "a name is one short line");
eq(B.refused(at([], { connected: true })), ""); eq(B.refused(at([], { error: "the earbuds did not answer" })), "The earbuds did not answer");
eq(B.refused(at([])) !== "", true); eq(B.refused(null), "");
console.log("earbuds-test: " + n + " checks passed");
