// ─── releasenotes.js ────────────────────────────────────────────────────────
// What each Rime release changed, as the "What's in this update" window shows
// it. Pure, so tests/releasenotes-test.js drives the file ReleaseNotesService
// loads.
//
// One shape for both places notes come from:
//   { schema: 1, releases: [ { id, title, date, maintenance, summary,
//                              changes: [ { area, kind, title, summary } ] } ] }
// The update itself carries that (rime-os writes the verified release's notes
// to /var/lib/rime/release-notes.json), and https://rimeos.com/updates/<id>.json
// is one entry of it with more fields, which are dropped here.
//
// Everything is text from a file or the network: bounded here, and drawn as
// plain text.
// ────────────────────────────────────────────────────────────────────────────

var MAX_RELEASES = 60
var MAX_CHANGES = 80
// How many releases one fetch asks for, and how many stand for "every release".
var MAX_FETCH = 40
var RECENT = 12

var KINDS = [["new", "New"], ["improved", "Improved"], ["fixed", "Fixed"], ["security", "Security"]]
var AREAS = { shell: "Shell", system: "System", security: "Security", gaming: "Gaming", agents: "Agents", developer: "Developer" }

// "YYYY.MM.DD" or "YYYY.MM.DD.N" (N >= 2), as [y, m, d, n]; null for the rest.
function parseId(id) {
    var m = /^(\d{4})\.(\d{2})\.(\d{2})(?:\.([2-9]|[1-9]\d{1,4}))?$/.exec(String(id || ""))
    return m ? [+m[1], +m[2], +m[3], m[4] === undefined ? 1 : +m[4]] : null
}
function compare(a, b) {
    var x = parseId(a), y = parseId(b)
    if (!x || !y) return NaN
    for (var i = 0; i < 4; i++) if (x[i] !== y[i]) return x[i] - y[i]
    return 0
}

function _text(v, max) {
    if (typeof v !== "string") return ""
    // Paragraphs are kept, control characters are not.
    var t = v.replace(/\r\n?/g, "\n").replace(/[\u0000-\u0009\u000b-\u001f\u007f]/g, " ").replace(/\n{3,}/g, "\n\n").trim()
    return t.length > max ? t.slice(0, max - 1).trim() + "…" : t
}

// One release, or null when it is not one.
function release(r) {
    if (!r || typeof r !== "object" || !parseId(r.id)) return null
    var changes = []
    var list = Array.isArray(r.changes) ? r.changes : []
    for (var i = 0; i < list.length && changes.length < MAX_CHANGES; i++) {
        var c = list[i] || {}
        var title = _text(c.title, 200)
        if (title === "") continue
        changes.push({
            area: AREAS[c.area] !== undefined ? c.area : "system",
            kind: KINDS.some(function (k) { return k[0] === c.kind }) ? c.kind : "improved",
            title: title,
            summary: _text(c.summary, 2000)
        })
    }
    return { id: r.id, title: _text(r.title, 200), date: /^\d{4}-\d{2}-\d{2}/.test(r.date) ? String(r.date).slice(0, 10) : "",
             maintenance: r.maintenance === true || changes.length === 0,
             summary: _text(r.summary, 2000), changes: changes }
}

// The text of a notes file → { id: release }. Anything unreadable is {}.
function parse(text) {
    var out = {}
    try {
        var d = JSON.parse(text)
        if (!d || d.schema !== 1 || !Array.isArray(d.releases)) return out
        for (var i = 0; i < d.releases.length; i++) {
            var r = release(d.releases[i])
            if (r) out[r.id] = r
        }
    } catch (e) { return {} }
    return out
}

// Both, `over` winning where both know a release; the newest MAX_RELEASES.
function merge(under, over) {
    var all = {}, k
    for (k in under) all[k] = under[k]
    for (k in over) all[k] = over[k]
    var out = {}
    ids(all).slice(0, MAX_RELEASES).forEach(function (id) { out[id] = all[id] })
    return out
}

// Newest first.
function ids(notes) { return Object.keys(notes).sort(function (a, b) { return compare(b, a) }) }

function serialize(notes) {
    return JSON.stringify({ schema: 1, releases: ids(notes).map(function (id) { return notes[id] }) })
}

// Whether the window has something true to say about `id` ("": about recent
// releases in general).
function has(notes, id) { return id === "" ? Object.keys(notes).length > 0 : notes[id] !== undefined }

// The releases a page shows, newest first: `id`, then each release after `from`
// that changed something. No `from`: `id` alone. No `id`: the recent ones.
function between(notes, id, from) {
    var all = ids(notes)
    if (id === "") return all.filter(function (x) { return !notes[x].maintenance }).slice(0, RECENT)
    return all.filter(function (x) {
        if (x === id) return true
        return parseId(from) !== null && !notes[x].maintenance && compare(x, id) < 0 && compare(x, from) > 0
    })
}

var MONTHS = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
function dateText(d) {
    var m = /^(\d{4})-(\d{2})-(\d{2})/.exec(d || "")
    return m && MONTHS[+m[2] - 1] ? +m[3] + " " + MONTHS[+m[2] - 1] + " " + m[1] : ""
}

// The site's filler where nobody wrote a summary says nothing to a reader.
function _said(text) { return /^From rime-\w+ pull requests? #[\d, #and]+\.$/.test(text) ? "" : text }

// The page as one flat list, so a view builds only the rows on screen:
//   { type: "release", id, title, date, summary, first }
//   { type: "kind",    title }
//   { type: "change",  title, summary, area }
function rows(notes, id, from) {
    var out = []
    between(notes, id, from).forEach(function (x, n) {
        var r = notes[x]
        // One change: it is the release's title already, and is not said twice.
        var alone = r.changes.length === 1 && r.changes[0].title === r.title
        out.push({ type: "release", id: x, title: r.title || "Rime " + x, date: dateText(r.date), area: "", first: n === 0,
                   summary: alone && _said(r.changes[0].summary) !== "" ? r.changes[0].summary : _said(r.summary) })
        if (alone) return
        KINDS.forEach(function (k) {
            var some = r.changes.filter(function (c) { return c.kind === k[0] })
            if (some.length > 0) out.push({ type: "kind", id: x, title: k[1], date: "", area: "", first: false, summary: "" })
            some.forEach(function (c) {
                out.push({ type: "change", id: x, title: c.title, date: "", area: AREAS[c.area], first: false, summary: _said(c.summary) })
            })
        })
    })
    return out
}

// From the site's index.json: which releases to ask it for, newest first, to
// show `id` since `from`, leaving out the ones held. `id` itself only when the
// site has it.
function wanted(indexText, notes, id, from) {
    var list = []
    try {
        var d = JSON.parse(indexText)
        list = d && Array.isArray(d.releases) ? d.releases : []
    } catch (e) { return [] }
    var site = {}
    for (var i = 0; i < list.length; i++)
        if (list[i] && parseId(list[i].id)) site[list[i].id] = { maintenance: list[i].maintenance === true }
    return between(site, id, from).filter(function (x) { return notes[x] === undefined }).slice(0, MAX_FETCH)
}

// The answers to that, one JSON document after another with `\x1e` between.
function parseFetched(text) {
    var out = {}
    String(text).split("\u001e").forEach(function (part) {
        try {
            var r = release(JSON.parse(part))
            if (r) out[r.id] = r
        } catch (e) { /* one that did not arrive */ }
    })
    return out
}

// An update page's address → { id, from }.
function parseUrl(url) {
    var m = /^https:\/\/rimeos\.com\/updates(?:\/([0-9.]+))?(?:\?from=([\w.-]+))?$/.exec(String(url || ""))
    return m ? { id: parseId(m[1]) ? m[1] : "", from: parseId(m[2]) ? m[2] : "" } : null
}

if (typeof module !== "undefined" && module.exports)
    module.exports = { parseId: parseId, compare: compare, release: release, parse: parse, merge: merge, ids: ids, has: has,
                       serialize: serialize, between: between, rows: rows, wanted: wanted, parseFetched: parseFetched,
                       parseUrl: parseUrl, dateText: dateText, MAX_RELEASES: MAX_RELEASES, MAX_FETCH: MAX_FETCH }
