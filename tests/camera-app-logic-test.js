#!/usr/bin/env node
// What the Camera app works out by itself (src/apps/camera/camera.js).
const fs = require("fs"), path = require("path"), vm = require("vm"), assert = require("assert")
const box = vm.createContext({})
vm.runInContext(fs.readFileSync(path.join(__dirname, "../src/apps/camera/camera.js"), "utf8").replace(".pragma library", "") + "\n;var all = { MODES, SHUTTERS, ISOS, KELVINS, EVS, TIMERS, STRENGTHS }", box)
const C = box, A = box.all
let n = 0
const is = (got, want, what) => { assert.deepStrictEqual(JSON.parse(JSON.stringify(got)), want, what); n++ }

is(C.shutter(1e6 / 500), "1/500"); is(C.shutter(1e6 / 470), "1/500"); is(C.shutter(0), ""); is(C.shutter(500000), "0.5 s")
is(C.nearest(A.SHUTTERS, 1e6 / 71).name, "1/80", "a stop is how many times more light, not how much more")
is(C.nearest(A.EVS, 0.3).name, "+0.3"); is(C.ev(-1), "−1"); is(C.ev(0.02), "0"); is(A.EVS.length, 25)
is(C.kelvin(5282), "5300 K"); is(C.nearest(A.ISOS, 81).name, "80")
is(C.next(A.TIMERS, 10), 0)
is(C.beside("photo", 1), "video"); is(C.beside("pro", 1), "pro"); is(C.beside("long", -1), "long")
is(C.time(5.9), "0:05"); is(C.time(75), "1:15"); is(C.time(3725), "1:02:05")
is(C.zoom(0.48), ".5"); is(C.zoom(1), "1"); is(C.zoom(2.34), "2.3")
const lenses = [{ role: "main", zoom: 1 }, { role: "wide", zoom: 0.48 }, { role: "front", zoom: 1 }]
is(C.stops(lenses), [0.48, 1, 2, 5]); is(C.stops([]), []); is(C.stop([0.48, 1, 2, 5], 1.7), 1); is(C.stop([0.48, 1, 2, 5], 0.4), 0)
is(C.loud(0), 0); is(C.loud(1), 1); is(Math.round(C.loud(0.1) * 100), 67)
is(C.hears({ channels: 2, rate: 32000 }), "Left and right, 32 kHz"); is(C.hears({ channels: 1, rate: 44100 }), "One microphone, 44.1 kHz")
const now = new Date(2026, 0, 2, 9)
is(C.when("20260102_081507.jpg", now), "Today, 8:15"); is(C.when("20260101_235959_2.mp4", now), "Yesterday, 23:59"); is(C.when("20251224_100000.jpg", now), "24 December 2025, 10:00"); is(C.when("holiday.jpg", now), "holiday")
console.log("camera-app-logic-test: passed=" + n + " failed=0")
