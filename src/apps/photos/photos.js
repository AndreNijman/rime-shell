.pragma library
// Words, dates and searches for the Photos app. No Qt in here: tests/photos-app-logic-test.js runs it in node.

const MONTHS = ["january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december"]
const DAYS = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
const KINDS = { film: "film", films: "film", video: "film", videos: "film", movies: "film", photo: "photo", photos: "photo", pictures: "photo", raw: "raw", raws: "raw", dng: "raw" }

// What was typed, as what to look for: { from, to, kind, words }, the times in ms. A word that is neither a day nor a kind has
// to be in the name of the file or its folder. `now` is a Date.
function search(text, now) {
    const out = {}, words = text.toLowerCase().trim().split(/[\s,]+/).filter(w => w)
    const day = (y, m, d) => new Date(y, m, d).getTime()
    const y = now.getFullYear(), m = now.getMonth(), d = now.getDate()
    let month = -1, year = 0, date = 0
    const rest = []
    for (let i = 0; i < words.length; i++) {
        const w = words[i], two = w + " " + (words[i + 1] || "")
        const named = w.length >= 3 ? MONTHS.findIndex(n => n.startsWith(w)) : -1
        if (w === "today") { out.from = day(y, m, d); out.to = day(y, m, d + 1) }
        else if (w === "yesterday") { out.from = day(y, m, d - 1); out.to = day(y, m, d) }
        else if (two === "this week" || two === "last week") {
            const monday = d - (now.getDay() + 6) % 7 - (w === "last" ? 7 : 0)
            out.from = day(y, m, monday); out.to = day(y, m, monday + 7); i++
        } else if (two === "this month" || two === "last month") { const n = m - (w === "last" ? 1 : 0); out.from = day(y, n, 1); out.to = day(y, n + 1, 1); i++ }
        else if (two === "this year" || two === "last year") { year = y - (w === "last" ? 1 : 0); i++ }
        else if (DAYS.includes(w)) { const back = (now.getDay() - DAYS.indexOf(w) + 7) % 7; out.from = day(y, m, d - back); out.to = day(y, m, d - back + 1) }
        else if (KINDS[w] && !out.kind) out.kind = KINDS[w]
        else if (named >= 0 && month < 0) month = named
        else if (/^(19|20)\d\d$/.test(w) && !year) year = Number(w)
        else if (/^\d{1,2}(st|nd|rd|th)?$/.test(w) && parseInt(w) >= 1 && parseInt(w) <= 31 && !date) date = parseInt(w)
        else rest.push(w)
    }
    // A number alone is part of a name. With a month it is a day of it.
    if (date && month < 0) { rest.push(String(date)); date = 0 }
    if (month >= 0) {
        // Without a year, the last time it was that month.
        const of = year || (month > m || month === m && date > d ? y - 1 : y)
        out.from = day(of, month, date || 1); out.to = date ? day(of, month, date + 1) : day(of, month + 1, 1)
    } else if (year) { out.from = day(year, 0, 1); out.to = day(year + 1, 0, 1) }
    if (rest.length) out.words = rest
    return out
}

function size(bytes) {
    const n = Math.max(0, bytes)
    if (n >= 1e12) return trim(n / 1e12) + " TB"
    if (n >= 1e9) return (n >= 1e10 ? Math.round(n / 1e9) : trim(n / 1e9)) + " GB"
    if (n >= 1e6) return (n >= 1e7 ? Math.round(n / 1e6) : trim(n / 1e6)) + " MB"
    return Math.max(1, Math.round(n / 1000)) + " kB"
}
function trim(n) { return n.toFixed(1).replace(/\.0$/, "") }

function many(n, one, more) { return String(n).replace(/\B(?=(\d{3})+$)/g, ",") + " " + (n === 1 ? one : more) }

// 0:07, 1:02:03
function length(s) {
    const two = n => String(n).padStart(2, "0"), h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60)
    return (h ? h + ":" + two(m) : m) + ":" + two(s % 60)
}

const SHORT = MONTHS.map(m => m[0].toUpperCase() + m.slice(1))
function day(ms, now) {
    const t = new Date(ms), start = d => new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime()
    const ago = Math.round((start(now) - start(t)) / 86400000)
    if (ago === 0) return "Today"
    if (ago === 1) return "Yesterday"
    return t.getDate() + " " + SHORT[t.getMonth()] + (t.getFullYear() === now.getFullYear() ? "" : " " + t.getFullYear())
}
function clock(ms, h24) {
    const t = new Date(ms), m = String(t.getMinutes()).padStart(2, "0")
    return h24 ? String(t.getHours()).padStart(2, "0") + ":" + m : (t.getHours() % 12 || 12) + ":" + m + (t.getHours() < 12 ? " am" : " pm")
}

// A small picture's address for Rime.Photos: exactly w by h of the panel's pixels.
function small(path, changed, w, h, corner) { return "image://rimephotos/" + Math.round(w) + "x" + Math.round(h) + "/" + Math.round(corner) + "/" + changed + "/" + encodeURIComponent(path) }

function uri(path) { return "file://" + path.split("/").map(encodeURIComponent).join("/") }
function name(path) { return path.split("/").pop() }
function folder(path) { return path.split("/").slice(-2, -1)[0] }

// How the backup stands: { title, detail, act }, of what rime-photos-backup says.
function backup(s) {
    const n = s.waiting ? s.waiting.count : 0, left = many(n, "to go", "to go"), wait = many(n, "to back up", "to back up"), left_ = s.room && s.room.limit ? s.room.limit - s.room.used : null
    if (s.problem === "signin") return { title: "Sign in again", detail: "Google no longer lets this phone in. Nothing is backed up until then.", act: "connect" }
    if (s.problem === "full") return { title: "Google storage is full", detail: left + ". They stay on the phone until there is room.", act: "" }
    if (s.problem === "service") return { title: "A Google service is off", detail: "All three have to be on for your key.", act: "services" }
    if (s.sending) {
        const o = s.sending
        return { title: "Sending, " + left, detail: o.path ? name(o.path) + (o.of > 2e7 ? ", " + Math.floor(100 * o.done / o.of) + "%" : "") : "", act: "" }
    }
    if (!s.settings || !s.settings.on) return { title: "Backup is off", detail: n ? many(n, "picture is", "pictures are") + " only on this phone" : "", act: "" }
    if (n === 0) return { title: "All backed up", detail: left_ !== null && s.room.level > 0 ? "Google storage is nearly full" : "", act: "" }
    const when = s.why === "power" ? "Goes when the phone charges on Wi-Fi" : s.why === "wifi" ? "Goes on Wi-Fi" : s.why === "network" ? "Goes when there is a connection" : "Goes within half an hour"
    return { title: wait, detail: s.last || when, act: s.why === "network" ? "" : "now" }
}

// What deleting would leave: of `rime-photos-backup about` for each. { title, detail, sure }
function gone(states, n, now) {
    const safe = states.filter(s => s.state === "photos" || s.state === "drive" || s.state === "here-from-google").length
    const what = n === 1 ? "this picture" : "these " + n + " pictures"
    const title = "Delete " + what + " from the phone?"
    if (n > 0 && states.length === n && safe === n) {
        const to = states.every(s => s.state === "drive") ? "Google Drive" : "Google Photos", on = n === 1 && states[0].at ? day(states[0].at * 1000, now) : ""
        return { title: title, safe: true, detail: n > 1 ? "They are all backed up. The copies in " + to + " aren't touched."
                 : states[0].state === "here-from-google" ? "It came from Google Photos, and that one isn't touched."
                 : "It went to " + to + (on === "" ? "" : on === "Today" || on === "Yesterday" ? " " + on.toLowerCase() : " on " + on) + ". That copy isn't touched." }
    }
    if (safe === 0) return { title: title, detail: (n === 1 ? "It is" : "They are") + " not in Google Photos. The phone's bin has " + (n === 1 ? "it" : "them") + " until you empty it.", safe: false }
    return { title: title, detail: many(n - safe, "is", "are") + " not in Google Photos. The phone's bin has them until you empty it.", safe: false }
}

function where(state) {
    switch (state) {
    case "photos": return "In Google Photos"
    case "drive": return "In Google Drive"
    case "here-from-google": return "Came from Google Photos"
    case "waiting": return "Not backed up yet"
    case "refused": return "Google doesn't take this file"
    default: return "Not backed up"
    }
}
