// The words and numbers of the Clock app (src/apps/clock/clock.js). Run: node tests/clock-app-logic-test.js
const fs = require("fs"), path = require("path"), assert = require("assert")
const src = fs.readFileSync(path.join(__dirname, "../src/apps/clock/clock.js"), "utf8").replace(".pragma library", "")
const C = new Function(src + "; return { days, time, meridiem, until, count, hundredths, length }")()
const MIN = 60000, H = 60 * MIN

assert.deepEqual([0, 127, 31, 96, 5].map(C.days), ["", "Every day", "Weekdays", "Weekends", "Mon, Wed"])
assert.deepEqual([[0, 5], [12, 0], [19, 30]].map(([h, m]) => C.time(h, m, false) + " " + C.meridiem(h, false)), ["12:05 AM", "12:00 PM", "7:30 PM"])
assert.equal(C.time(7, 5, true) + C.meridiem(7, true), "07:05")
assert.deepEqual([1, MIN, MIN + 1, 8 * H, 8 * H + 5 * MIN, 24 * H, 50 * H + MIN].map(C.until),
                 ["in 1 min", "in 1 min", "in 2 min", "in 8 h", "in 8 h 5 min", "in 1 day", "in 2 days 2 h"])
assert.deepEqual([300000, 299001, 1, 0, -5, H + 2 * MIN + 3000].map(t => C.count(t, false)), ["5:00", "5:00", "0:01", "0:00", "0:00", "1:02:03"])
assert.deepEqual([999, 1000, 61999].map(t => C.count(t, true) + C.hundredths(t)), ["0:00.99", "0:01.00", "1:01.99"])
assert.deepEqual([5 * MIN, 90000, H, H + MIN + 1000].map(C.length), ["5 min", "1 min 30 s", "1 h", "1 h 1 min 1 s"])
console.log("clock-app-logic-test: passed")
