// The sums and shapes of the Health app (src/apps/health/health.js). Run: node tests/health-app-logic-test.js
const fs = require("fs"), path = require("path"), assert = require("assert")
const src = fs.readFileSync(path.join(__dirname, "../src/apps/health/health.js"), "utf8").replace(".pragma library", "")
const R = new Function(src + "; return { length, grouped, distance, kind, empty, last, nights, bars, oxygen, scale, runs, hours, ago, block }")()
const MIN = 60000, H = 60 * MIN

assert.deepEqual([0, 45 * MIN, 2 * H, 6 * H + 50 * MIN].map(R.length), ["0 min", "45 min", "2 h", "6 h 50 min"])
assert.deepEqual([0, 999, 9000, 1234567].map(R.grouped), ["0", "999", "9,000", "1,234,567"])
assert.deepEqual([850, 6010.5].map(R.distance), ["850 m", "6.0 km"])
assert.equal(R.kind("exercise_bike"), "Exercise bike")
assert(R.empty({ day: "2026-12-28" }) && !R.empty({ day: "2026-12-28", steps: 0 }))

// Up for an hour in the middle of the night, and a nap after lunch.
const nights = R.nights([
    { start: 14 * H, end: 15 * H, stages: [] },
    { start: 4 * H, end: 6 * H, stages: [[4 * H, 6 * H, "light"]] },
    { start: 0, end: 3 * H, stages: [[0, 2 * H, "deep"], [2 * H, 2.5 * H, "awake"], [2.5 * H, 3 * H, "rem"]] },
])
assert.deepEqual(nights.map(n => [n.start / H, n.end / H, n.slept / H, n.stages.length]), [[0, 6, 4.5, 4], [14, 15, 1, 0]])
assert.deepEqual(R.bars(nights[0])[0], { lane: 3, from: 0, to: 2 / 6 })
// Asleep, with no stages known: a length and no picture.
assert.deepEqual(R.nights([{ start: 0, end: 8 * H, stages: [[0, 7 * H, "asleep"]] }]).map(n => [n.slept / H, n.stages.length]), [[7, 0]])
assert.deepEqual(R.nights(undefined), [])
assert.deepEqual(R.oxygen([[1, 96], [2, 91], [3, 97]]), { low: 91, mean: 95 })

assert.deepEqual(R.scale([44, 162], false), { from: 0, to: 200, ticks: [0, 50, 100, 150, 200] })
assert.deepEqual(R.scale([52, 78], false).ticks, [50, 60, 70, 80])
assert.deepEqual(R.scale([1400, 4200], true).ticks, [0, 2000, 4000, 6000])
assert.deepEqual(R.scale([60], false), { from: 60, to: 61, ticks: [60, 61] })
assert.deepEqual(R.scale([0], true).ticks, [0, 1])
assert.deepEqual([1, 12000, 12001, 31000, 200000].map(R.block), [2000, 2000, 3000, 10000, 40000])
assert.deepEqual(R.runs([[0, 60], [5, 61], [20, 62], [45, 70]]).map(r => r.length), [3, 1])
assert.deepEqual(R.hours([0, 5, 0, 7]), [[60, 5], [180, 7]])
assert.deepEqual([20 * 1000, 3 * MIN, 5 * H, 30 * H, 50 * H].map(R.ago), ["just now", "3 min ago", "5 h ago", "1 day ago", "2 days ago"])
