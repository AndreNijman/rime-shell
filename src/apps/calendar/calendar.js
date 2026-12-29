.pragma library
// Days, weeks and words for the Calendar app. No Qt in here: tests/calendar-app-logic-test.js runs it in node.
// A day is a whole number, the days since 1 January 1970 on the wall, so that adding one never lands an hour off.

const DAYS = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
const DAY_NAMES = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
const MONTHS = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
const MIN = 60000, HOUR = 60 * MIN
// Reminders of a whole day, in minutes before its midnight: that morning at eight, the evening before at six.
const MORNING = -480, EVENING = 360

function number(y, m, d) { return Math.round(Date.UTC(y, m, d) / 86400000) }
function parts(n) { const d = new Date(n * 86400000); return { y: d.getUTCFullYear(), m: d.getUTCMonth(), d: d.getUTCDate() } }
function dayOf(ms) { const d = new Date(ms); return number(d.getFullYear(), d.getMonth(), d.getDate()) }
function weekday(n) { return ((n + 3) % 7 + 7) % 7 }                // 0 is Monday
function monday(n) { return n - weekday(n) }
// The time a day begins at, or `minutes` past midnight on its clock.
function at(n, minutes) { const p = parts(n); return new Date(p.y, p.m, p.d, 0, minutes || 0).getTime() }
function minutes(ms) { const d = new Date(ms); return d.getHours() * 60 + d.getMinutes() }

// Months counted from year 0, for a list of them.
function monthOf(n) { const p = parts(n); return p.y * 12 + p.m }
function firstOf(month) { return number(Math.floor(month / 12), month % 12, 1) }
// The Mondays of the weeks a month touches.
function weeks(month) {
    const out = []
    for (let n = monday(firstOf(month)); n < firstOf(month + 1); n += 7) out.push(n)
    return out
}

// The first and the last day something is on. What ends at midnight is not on the day that begins there.
function first(e) { return dayOf(e.start) }
function last(e) { return Math.max(first(e), dayOf(e.end - 1)) }
function on(events, n) { return events.filter(e => first(e) <= n && last(e) >= n).sort((a, b) => b.allDay - a.allDay || a.start - b.start) }

// What each week draws under its dates: { monday: [{ from, to, lane, shade, next, starts, ends }] }. A bar takes the highest
// lane that is free, long ones first, as far as `lanes` go. One that runs through today is cut there, because today stands on a
// ground of its own.
function bars(events, shadeOf, next, today, lanes) {
    const out = {}
    const list = events.filter(e => !e.cancelled).map(e => ({ e: e, a: first(e), b: last(e) }))
        .sort((p, q) => p.a - q.a || (q.b - q.a) - (p.b - p.a) || p.e.start - q.e.start)
    const taken = {}
    // The next thing is always seen, however full its day is.
    list.sort((p, q) => (q.e.id === next) - (p.e.id === next))
    for (const p of list) {
        for (let w = monday(p.a); w <= p.b; w += 7) {
            const from = Math.max(p.a, w), to = Math.min(p.b, w + 6)
            const rows = taken[w] || (taken[w] = [])
            let lane = 0
            while (lane < lanes && (rows[lane] || []).some(r => r.from <= to && r.to >= from)) lane++
            if (lane === lanes) continue
            ;(rows[lane] || (rows[lane] = [])).push({ from: from, to: to })
            const week = out[w] || (out[w] = [])
            const cuts = today >= from && today <= to ? [[from, today - 1], [today, today], [today + 1, to]] : [[from, to]]
            for (const c of cuts)
                if (c[0] <= c[1])
                    week.push({ from: c[0] - w, to: c[1] - w, lane: lane, shade: p.e.answer === "no" ? 2 : shadeOf(p.e), next: p.e.id === next, now: c[0] === today && c[1] === today,
                                starts: c[0] === p.a, ends: c[1] === p.b })
        }
    }
    return out
}

// The next thing to happen: what starts first from now on, or else what is on.
function next(events, now) {
    const timed = events.filter(e => !e.allDay && !e.cancelled && e.answer !== "no")
    return timed.filter(e => e.start > now).sort((a, b) => a.start - b.start)[0] || timed.filter(e => e.end > now)[0] || null
}
// When that has to be looked at again: something starts or ends, or a day does.
function turns(events, now) {
    const times = events.reduce((all, e) => all.concat([e.start, e.end]), [at(dayOf(now) + 1)]).filter(t => t > now)
    return Math.min.apply(null, times)
}

// ── Words ───────────────────────────────────────────────────────────────────
function clock(ms, h24) {
    const d = new Date(ms), m = String(d.getMinutes()).padStart(2, "0")
    return h24 ? String(d.getHours()).padStart(2, "0") + ":" + m : (d.getHours() % 12 || 12) + (m === "00" ? "" : ":" + m) + (d.getHours() < 12 ? " am" : " pm")
}
// "16:00 to 18:00", "4 to 6 pm"
function span(start, end, h24) {
    if (end <= start) return clock(start, h24)
    const a = clock(start, h24), b = clock(end, h24)
    return (!h24 && a.slice(-3) === b.slice(-3) && dayOf(start) === dayOf(end) ? a.slice(0, -3) : a) + " to " + b
}
function length(ms) {
    const m = Math.round(ms / MIN), d = Math.floor(m / 1440), h = Math.floor(m % 1440 / 60)
    return [d && d + (d === 1 ? " day" : " days"), h && h + " h", m % 60 && m % 60 + " min"].filter(p => p).join(" ") || "0 min"
}
// "Tuesday 29 December", with the year when it is another one.
function date(n, today, short) {
    const p = parts(n), name = DAY_NAMES[weekday(n)], month = MONTHS[p.m]
    return (short ? name.slice(0, 3) : name) + " " + p.d + " " + (short ? month.slice(0, 3) : month) + (p.y !== parts(today).y ? " " + p.y : "")
}
function near(n, today) { return n === today ? "Today" : n === today + 1 ? "Tomorrow" : n === today - 1 ? "Yesterday" : date(n, today) }
function month(m, today, short) {
    const y = Math.floor(m / 12), name = MONTHS[m % 12]
    return (short ? name.slice(0, 3) : name) + (y !== parts(today).y ? " " + y : "")
}
// What a card says under its title, on the day it is shown on.
function when(e, n, h24) {
    const a = first(e), b = last(e)
    if (a === b) return e.allDay ? "All day" : span(e.start, e.end, h24)
    if (e.allDay) return "Day " + (n - a + 1) + " of " + (b - a + 1)
    return n === a ? "From " + clock(e.start, h24) : n === b ? "Until " + clock(e.end, h24) : "All day"
}
// The same for a page about it: its days, and its times.
function days(e, today) { const a = first(e), b = last(e); return a === b ? date(a, today) : date(a, today, true) + " to " + date(b, today, true) }
function hours(e, h24) {
    if (e.allDay) return "All day"
    return span(e.start, e.end, h24) + (e.end > e.start ? ", " + length(e.end - e.start) : "")
}

const REPEATS = { "": "Once", daily: "Every day", weekdays: "Every weekday", weekly: "Every week", fortnightly: "Every two weeks", monthly: "Every month", yearly: "Every year" }
function repeat(e, today) {
    const words = e.repeat === "custom" ? e.repeats || "Repeats" : REPEATS[e.repeat] || ""
    if (!e.repeat) return e.series ? "One of a series" : ""
    const u = (e.until || "").split("-").map(Number)
    return words + (u.length === 3 ? " until " + date(number(u[0], u[1] - 1, u[2]), today, true) : "")
}
// A reminder. One of a whole day is counted from its midnight, so it is told by the clock.
function remind(min, allDay, h24) {
    if (allDay) {
        const off = -Math.floor(-min / 1440), c = clock(at(0, -min + off * 1440), h24)
        return (off === 0 ? "On the day" : off === 1 ? "The day before" : off > 1 ? off + " days before" : -off + (off === -1 ? " day" : " days") + " after") + " at " + c
    }
    if (min === 0) return "When it starts"
    if (min < 0) return length(-min * MIN) + " after it starts"
    return length(min * MIN) + " before"
}

// ── A new event, and changes to one ─────────────────────────────────────────
// The next full hour today; nine o'clock on another day.
function fresh(n, now, calendar) {
    const today = dayOf(now), start = n === today ? Math.floor(now / HOUR) * HOUR + HOUR : at(n, 540)
    return { id: "", which: "", series: false, calendar: calendar, title: "", place: "", notes: "", start: start, end: start + HOUR, allDay: false, repeat: "", until: "", reminders: [10] }
}
function draft(e) {
    return { id: e.id, which: e.series ? "this" : "all", series: e.series, calendar: e.calendar, title: e.title, place: e.place, notes: e.notes, start: e.start, end: e.end, allDay: e.allDay,
             repeat: e.repeat, until: e.until, repeats: e.repeats, reminders: e.reminders, otherReminders: e.otherReminders }
}
// The choices for its reminder, the one it has among them. "set" is more than one, left as they are.
function reminds(d, h24) {
    const base = d.allDay ? [[-1e9, "None"], [MORNING, "That morning"], [EVENING, "Evening before"]] : [[-1e9, "None"], [10, "10 min"], [60, "1 h"], [1440, "1 day"]]
    const out = base.map(b => ({ id: b[0], label: b[1], name: b[1] === "None" ? "No reminder" : "Reminder " + remind(b[0], d.allDay, h24).toLowerCase() }))
    const has = remindOf(d)
    if (!out.some(o => o.id === has)) out[out.length - 1] = { id: has, label: has === "set" ? (d.reminders.length + d.otherReminders) + " set" : d.allDay ? remind(has, true, h24) : length(Math.abs(has) * MIN) }
    return out
}
function remindOf(d) { return d.reminders.length + (d.otherReminders || 0) > 1 || d.otherReminders ? "set" : d.reminders.length ? d.reminders[0] : -1e9 }
// The choices for how long it is: "other" is the end picked by hand.
const LENGTHS = [[30, "30 min"], [60, "1 h"], [120, "2 h"]]
function lengthOf(d) { const m = (d.end - d.start) / MIN; return LENGTHS.some(l => l[0] === m) ? m : "other" }
// A new time for its end: the first such time after its start, or on the day it ends where it is longer than a day.
function ends(d, minutesPast) {
    const end = at(d.end - d.start > 1440 * MIN ? last(d) : first(d), minutesPast)
    return { end: end > d.start ? end : at(first(d) + 1, minutesPast) }
}
// Its last day. The first one goes no further than that.
function endDay(d, n) {
    if (n < first(d)) return {}
    if (d.allDay) return { end: at(n + 1) }
    const end = at(n, minutes(d.end))
    return { end: end > d.start ? end : at(n + 1, minutes(d.end)) }
}
// Changes that carry others with them.
function starts(d, ms) { return { start: ms, end: ms + (d.end - d.start) } }
function onDay(d, n) {
    if (d.allDay) return { start: at(n), end: at(n + last(d) - first(d) + 1) }
    return starts(d, at(n, minutes(d.start)))
}
function allDay(d, on, now) {
    if (on === d.allDay) return {}
    const n = first(d)
    if (on) return { allDay: true, start: at(n), end: at(last(d) + 1), reminders: d.reminders.length ? [MORNING] : [] }
    const start = n === dayOf(now) ? Math.floor(now / HOUR) * HOUR + HOUR : at(n, 540)
    return { allDay: false, start: start, end: start + HOUR, reminders: d.reminders.length ? [10] : [] }
}
