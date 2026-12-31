// Days, bars and words of the Calendar app (src/apps/calendar/calendar.js). Run: node tests/calendar-app-logic-test.js
process.env.TZ = "Australia/Sydney"      // a place where the clocks change
const fs = require("fs"), path = require("path"), assert = require("assert")
const src = fs.readFileSync(path.join(__dirname, "../src/apps/calendar/calendar.js"), "utf8").replace(".pragma library", "")
const names = [...src.matchAll(/^(?:function|const) (\w+)/gm)].map(m => m[1])
const C = new Function(src + "; return { " + names.join(", ") + " }")()
const H = 3600000, day = (y, m, d) => C.number(y, m - 1, d), t = (y, m, d, h, min) => new Date(y, m - 1, d, h || 0, min || 0).getTime()
const ev = (id, start, end, more) => Object.assign({ id: id, title: id, start: start, end: end, allDay: false, answer: "", cancelled: false }, more)

// 28 December 2026 is a Monday
const now = t(2026, 12, 28, 10, 42), today = C.dayOf(now)
assert.equal(today, day(2026, 12, 28))
assert.equal(C.weekday(today), 0)
assert.deepEqual([-1, -3, -4].map(C.weekday), [2, 0, 6])        // before 1970
assert.deepEqual(C.weeks(2026 * 12 + 11).map(n => C.parts(n).d), [30, 7, 14, 21, 28])
assert.equal(C.weeks(2027 * 12 + 1).length, 4)                  // February 2027 is four weeks to the day
// Across the end of a year and of February: every day is in its month's weeks, the one after it in the same or the next
// month's, and its name has the year when that is another one.
assert.deepEqual([day(2026, 12, 30), day(2026, 12, 31), day(2027, 1, 1)].map(n => C.date(n, day(2026, 12, 31))),
                 ["Wednesday 30 December", "Thursday 31 December", "Friday 1 January 2027"])
assert.deepEqual([C.date(day(2026, 12, 31), day(2027, 1, 1)), C.date(day(2027, 1, 1), day(2027, 1, 1))], ["Thursday 31 December 2026", "Friday 1 January"])
assert.deepEqual([C.near(day(2027, 1, 1), day(2026, 12, 31)), C.near(day(2026, 12, 31), day(2027, 1, 1))], ["Tomorrow", "Yesterday"])
assert.deepEqual([C.date(day(2028, 2, 28) + 1, day(2028, 2, 28)), C.date(day(2028, 2, 29) + 1, day(2028, 2, 29)), C.date(day(2027, 2, 28) + 1, day(2027, 2, 28))],
                 ["Tuesday 29 February", "Wednesday 1 March", "Monday 1 March"])
for (const n of [day(2026, 12, 30), day(2026, 12, 31), day(2027, 1, 1), day(2027, 2, 28), day(2028, 2, 28), day(2028, 2, 29)]) {
    assert.ok(C.weeks(C.monthOf(n)).includes(C.monday(n)))
    assert.ok(C.weeks(C.monthOf(n + 1)).includes(C.monday(n + 1)) && C.monthOf(n + 1) - C.monthOf(n) <= 1)
}
assert.ok(C.weeks(C.monthOf(day(2026, 12, 31))).includes(C.monday(day(2027, 1, 1))))       // New Year's Day, from December
// The day the clocks change has 23 hours, and still one date.
const short = day(2026, 10, 4)
assert.equal(C.at(short + 1) - C.at(short), 23 * H)
assert.equal(C.dayOf(C.at(short + 1)), short + 1)
assert.equal(C.minutes(C.at(short, 540)), 540)

// What is on a day
const camp = ev("camp", C.at(today + 1), C.at(today + 4), { allDay: true }), night = ev("night", t(2026, 12, 28, 22), t(2026, 12, 29, 0)), late = ev("late", t(2026, 12, 28, 22), t(2026, 12, 29, 1))
assert.deepEqual([C.first(camp) - today, C.last(camp) - today, C.last(night) - today, C.last(late) - today], [1, 3, 0, 1])
assert.deepEqual(C.on([late, night, camp], today + 1).map(e => e.id), ["camp", "late"])
assert.equal(C.last(ev("moment", now, now)), today)

// Bars: a long one first, lanes shared, cut by the week and by today
const long = ev("long", C.at(today - 2), C.at(today + 2), { allDay: true })
let b = C.bars([ev("a", now + H, now + 2 * H), long, camp], () => 1, "a", today, 4)
assert.deepEqual(b[today - 7].map(x => [x.from, x.to, x.lane, x.starts, x.ends]), [[5, 6, 0, true, false]])
assert.deepEqual(b[today].map(x => [x.from, x.to, x.lane, x.next, x.now]), [[0, 0, 0, true, true], [0, 0, 1, false, true], [1, 1, 1, false, false], [1, 3, 0, false, false]])
b = C.bars([1, 2, 3, 4, 5, 6].map(i => ev("e" + i, now + i * H, now + i * H + 1)), () => 0, "e6", today, 4)
assert.equal(b[today].length, 4)
assert.ok(b[today].some(x => x.next), "the next one is there on a full day")
assert.deepEqual(C.bars([ev("x", now, now + H, { cancelled: true })], () => 0, "", today, 4), {})

// The next thing
const on = ev("on", now - H, now + H), soon = ev("soon", now + H / 2, now + H)
assert.equal(C.next([on, soon, camp], now).id, "soon")
assert.equal(C.next([on, camp], now).id, "on")
assert.equal(C.next([camp, ev("no", now + H, now + 2 * H, { answer: "no" })], now), null)
assert.equal(C.turns([on, soon], now), soon.start)
assert.equal(C.turns([], now), C.at(today + 1))

// Words
assert.deepEqual([[16, 18], [11, 13]].map(([a, z]) => C.span(t(2026, 12, 28, a), t(2026, 12, 28, z), false)), ["4 to 6 pm", "11 am to 1 pm"])
assert.equal(C.span(t(2026, 12, 28, 0, 30), t(2026, 12, 28, 9), true), "00:30 to 09:00")
assert.equal(C.span(now, now, true), "10:42")
assert.deepEqual([90 * 60000, 24 * H, 49 * H, 0].map(C.length), ["1 h 30 min", "1 day", "2 days 1 h", "0 min"])
assert.deepEqual([0, 1, -1, 2, 10].map(n => C.near(today + n, today)), ["Today", "Tomorrow", "Yesterday", "Wednesday 30 December", "Thursday 7 January 2027"])
assert.deepEqual([C.month(2026 * 12 + 11, today), C.month(2027 * 12, today, true)], ["December", "Jan 2027"])
assert.deepEqual([C.when(camp, today + 2, true), C.when(late, today, true), C.when(late, today + 1, true), C.when(night, today, true)], ["Day 2 of 3", "From 22:00", "Until 01:00", "22:00 to 00:00"])
assert.deepEqual([C.days(camp, today), C.hours(camp, true), C.hours(on, true)], ["Tue 29 Dec to Thu 31 Dec", "All day", "09:42 to 11:42, 2 h"])
assert.deepEqual([{ repeat: "weekly", until: "2027-02-01" }, { repeat: "", series: true }, { repeat: "" }, { repeat: "custom", repeats: "Every Tuesday" }].map(e => C.repeat(e, today)),
                 ["Every week until Mon 1 Feb 2027", "One of a series", "", "Every Tuesday"])
assert.deepEqual([0, 10, 1440, -30].map(m => C.remind(m, false, true)), ["When it starts", "10 min before", "1 day before", "30 min after it starts"])
assert.deepEqual([-480, 360, 0, 1440, 1800].map(m => C.remind(m, true, true)), ["On the day at 08:00", "The day before at 18:00", "On the day at 00:00", "The day before at 00:00", "2 days before at 18:00"])

// Setting one up
let d = C.fresh(today, now, "c")
assert.deepEqual([C.clock(d.start, true), d.end - d.start], ["11:00", H])
assert.equal(C.clock(C.fresh(short, now, "c").start, true), "09:00")
Object.assign(d, C.onDay(d, short))
assert.deepEqual([C.clock(d.start, true), C.dayOf(d.start), d.end - d.start], ["11:00", short, H])
Object.assign(d, C.allDay(d, true, now))
assert.deepEqual([d.start, d.end, d.reminders], [C.at(short), C.at(short + 1), [-480]])
Object.assign(d, C.onDay(d, today))
assert.deepEqual([d.start, d.end], [C.at(today), C.at(today + 1)])
Object.assign(d, C.allDay(d, false, now))
assert.deepEqual([C.clock(d.start, true), d.allDay, d.reminders], ["11:00", false, [10]])
assert.equal(C.clock(C.ends(d, 750).end, true), "12:30")
assert.equal(C.ends(d, 60).end, C.at(today + 1, 60))
assert.equal(C.endDay(d, today + 2).end, C.at(today + 2, 720))
assert.deepEqual(C.endDay(d, today - 1), {})
assert.deepEqual([C.lengthOf(d), C.lengthOf(Object.assign({}, d, C.ends(d, 750)))], [60, "other"])
assert.deepEqual([[10], [30], [], [10, 60]].map(r => { const e = Object.assign({}, d, { reminders: r, otherReminders: 0 }), l = C.reminds(e, true); return l.find(o => o.id === C.remindOf(e)).label }), ["10 min", "30 min", "None", "2 set"])
console.log("calendar-app-logic-test: passed")
