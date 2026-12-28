.pragma library
// Words and numbers for alarms and timers. No Qt in here: tests/clock-app-logic-test.js runs it in node.

const DAYS = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

function days(bits) {
    if (bits === 0) return ""
    if (bits === 127) return "Every day"
    if (bits === 31) return "Weekdays"
    if (bits === 96) return "Weekends"
    return DAYS.filter((_, i) => bits >> i & 1).join(", ")
}

function time(hour, minute, h24) {
    const m = String(minute).padStart(2, "0")
    return h24 ? String(hour).padStart(2, "0") + ":" + m : (hour % 12 || 12) + ":" + m
}
function meridiem(hour, h24) { return h24 ? "" : hour < 12 ? "AM" : "PM" }

// How long until something, to the minute and never "0 min".
function until(ms) {
    const min = Math.max(1, Math.ceil(ms / 60000))
    const d = Math.floor(min / 1440), h = Math.floor(min % 1440 / 60), m = min % 60
    const parts = [d && d + (d === 1 ? " day" : " days"), h && h + " h", d ? 0 : m && m + " min"].filter(p => p)
    return "in " + parts.join(" ")
}

// 4:05, 1:02:03. A timer shows 0:01 until its last second is over, so it rounds up; a stopwatch rounds down.
function count(ms, up) {
    const s = Math.max(0, up ? Math.floor(ms / 1000) : Math.ceil(ms / 1000))
    const two = n => String(n).padStart(2, "0")
    const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60)
    return (h ? h + ":" + two(m) : m) + ":" + two(s % 60)
}
function hundredths(ms) { return "." + String(Math.floor(ms % 1000 / 10)).padStart(2, "0") }

// 90 s: "1 min 30 s"
function length(ms) {
    const s = Math.round(ms / 1000)
    return [[Math.floor(s / 3600), "h"], [Math.floor(s % 3600 / 60), "min"], [s % 60, "s"]].filter(p => p[0]).map(p => p.join(" ")).join(" ")
}
