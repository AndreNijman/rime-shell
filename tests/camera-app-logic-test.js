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
const mics = [{ id: "a", title: "Buds", outside: true }, { id: "b", title: "Phone", outside: false, normal: true }]
is(C.matched(mics, "a", { a: 183 }), "183 ms late in the last film, and put right"); is(C.matched(mics, "a", {}).startsWith("Found out"), true); is(C.matched(mics, "", { b: 5 }).startsWith("Earbuds"), true); is(C.matched([], "gone", {}).startsWith("Earbuds"), true)
const looks = [["", ""], ["slide", ""], ["/a", "Yours"], ["/p/1", "Coast"], ["/p/2", "Coast"]].map(([id, pack]) => ({ id, pack }))
is(C.packs(looks, []), ["", "Yours", "Coast"]); is(C.packs(looks, ["gone"]), ["", "Yours", "Coast"], "a liked look that is gone has no row"); is(C.packs(looks, ["/p/2"]).length, 4); is(C.packName(""), "Rime")
is(C.row(looks, [], "Coast").map(l => l.id), ["", "/p/1", "/p/2"]); is(C.row(looks, ["/p/2"], C.packs(looks, ["/p/2"])[0]).map(l => l.id), ["", "/p/2"])
is(C.like(["a"], "b"), ["a", "b"]); is(C.like(["a", "b"], "a"), ["b"])
is(C.added({ added: 12, same: 0, bad: 0, presets: 0, packs: ["Coast"] }), "12 looks added, under Coast."); is(C.added({ added: 1, packs: [] }), "Added."); is(C.added({ added: 0, same: 1 }), "You have this one already.")
is(C.added({ added: 2, bad: 1, presets: 7, packs: ["Coast"] }), "2 looks added, under Coast. 1 couldn't be read. 7 Lightroom presets were left out.")
is(C.ratio("4:3").toFixed(3), "1.333"); is(C.ratio("5:4"), C.ratio("4:5")); is(C.ratio("2.39:1"), 2.39); is(C.ratio(""), 4 / 3)
is(C.rawOf("/a/20260102_081507.heic"), "/a/20260102_081507.dng"); is(C.rawOf("film.mp4"), "film.mp4"); is(C.strange("a.jxl"), true); is(C.strange("a.jpg"), false)
const now = new Date(2026, 0, 2, 9)
is(C.when("20260102_081507.jpg", now), "Today, 8:15"); is(C.when("20260101_235959_2.mp4", now), "Yesterday, 23:59"); is(C.when("20251224_100000.jpg", now), "24 December 2025, 10:00"); is(C.when("holiday.jpg", now), "holiday")
console.log("camera-app-logic-test: passed=" + n + " failed=0")
