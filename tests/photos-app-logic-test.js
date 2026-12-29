// photos-app-logic-test.js: what is typed, as what to look for, and what the Photos app says (src/apps/photos/photos.js).
const fs = require("fs"), path = require("path"), assert = require("assert")
const P = {}
new Function("out", fs.readFileSync(path.join(__dirname, "../src/apps/photos/photos.js"), "utf8").replace(".pragma library", "") + "\nObject.assign(out, { search, size, many, length, day, clock, small, uri, name, folder, backup, gone, where })")(P)
let n = 0
const is = (what, a, b) => { assert.deepStrictEqual(a, b, what); n++ }
const now = new Date(2026, 11, 29, 9, 30), at = (y, m, d) => new Date(y, m - 1, d).getTime()
const span = s => { const f = P.search(s, now); return [f.from, f.to] }

is("nothing typed is everything", P.search("  ", now), {})
is("today", span("today"), [at(2026, 12, 29), at(2026, 12, 30)])
is("yesterday", span("Yesterday"), [at(2026, 12, 28), at(2026, 12, 29)])
is("a weekday is the last one", span("saturday"), [at(2026, 12, 26), at(2026, 12, 27)])
is("this week starts on Monday", span("this week"), [at(2026, 12, 28), at(2027, 1, 4)])
is("last month", span("last month"), [at(2026, 11, 1), at(2026, 12, 1)])
is("this year", span("this year"), [at(2026, 1, 1), at(2027, 1, 1)])
is("a month", span("march"), [at(2026, 3, 1), at(2026, 4, 1)])
is("a month and a year", span("dec 2024"), [at(2024, 12, 1), at(2025, 1, 1)])
is("a day, either way round", [span("26 december"), span("december 26th")], [[at(2026, 12, 26), at(2026, 12, 27)], [at(2026, 12, 26), at(2026, 12, 27)]])
is("a day still to come this year was last year's", span("31 december"), [at(2025, 12, 31), at(2026, 1, 1)])
is("a year", span("2023"), [at(2023, 1, 1), at(2024, 1, 1)])
is("films of a month", P.search("films march 2025", now), { kind: "film", from: at(2025, 3, 1), to: at(2025, 4, 1) })
is("a name", P.search("Garden 12", now), { words: ["garden", "12"] })
is("a short word is no month", P.search("ma", now), { words: ["ma"] })
is("in January, last month was last year", (f => [f.from, f.to])(P.search("last month", new Date(2027, 0, 5))), [at(2026, 12, 1), at(2027, 1, 1)])

is("sizes", [0, 33000, 4.25e6, 48e6, 1.5e9, 3.388e12, 4e12].map(P.size), ["1 kB", "33 kB", "4.3 MB", "48 MB", "1.5 GB", "3.4 TB", "4 TB"])
is("counts", [P.many(1, "picture", "pictures"), P.many(12345, "picture", "pictures")], ["1 picture", "12,345 pictures"])
is("lengths", [7, 75, 3723].map(P.length), ["0:07", "1:15", "1:02:03"])
is("days", [P.day(at(2026, 12, 29), now), P.day(at(2026, 12, 28), now), P.day(at(2026, 3, 4), now), P.day(at(2024, 3, 4), now)], ["Today", "Yesterday", "4 March", "4 March 2024"])
is("times", [P.clock(new Date(2026, 1, 1, 0, 5).getTime(), false), P.clock(new Date(2026, 1, 1, 15, 5).getTime(), true)], ["12:05 am", "15:05"])
is("a name with everything in it stays one name", P.small("/a b/50% #1?.jpg", 9, 10.4, 20, 3), "image://rimephotos/10x20/3/9/%2Fa%20b%2F50%25%20%231%3F.jpg")
is("and as an address", P.uri("/a b/50% #1?.jpg"), "file:///a%20b/50%25%20%231%3F.jpg")

const on = { on: true }, some = { count: 3, bytes: 1 }, none = { count: 0, bytes: 0 }
is("all there", P.backup({ settings: on, waiting: none, why: "" }), { title: "All backed up", detail: "", act: "" })
is("waiting for the cable", P.backup({ settings: on, waiting: some, why: "power" }), { title: "3 to back up", detail: "Goes when the phone charges on Wi-Fi", act: "now" })
is("no line, no button for it", P.backup({ settings: on, waiting: some, why: "network" }).act, "")
is("what went wrong last time is said", P.backup({ settings: on, waiting: some, why: "", last: "Google can't be reached." }).detail, "Google can't be reached.")
is("on its way", P.backup({ settings: on, waiting: some, sending: { path: "/a/film.mp4", done: 5e7, of: 1e8 } }), { title: "Sending, 3 to go", detail: "film.mp4, 50%", act: "" })
is("signed out comes before all else", P.backup({ settings: on, waiting: none, problem: "signin" }).act, "connect")
is("off, and what that means", P.backup({ settings: { on: false }, waiting: some }).detail, "3 pictures are only on this phone")
is("nearly full is said while all is well", P.backup({ settings: on, waiting: none, room: { used: 9e11, limit: 1e12, level: 1 } }).detail, "Google storage is nearly full")

const sent = { state: "photos", at: at(2026, 12, 3) / 1000 }, here = { state: "waiting" }
is("one that was sent", [P.gone([sent], 1, now).safe, P.gone([sent], 1, now).detail], [true, "It went to Google Photos on 3 December. That copy isn't touched."])
is("one that wasn't", [P.gone([here], 1, now).safe, P.gone([here], 1, now).detail], [false, "It is not in Google Photos. The phone's bin has it until you empty it."])
is("some that weren't", [P.gone([sent, here, here], 3, now).safe, P.gone([sent, here, here], 3, now).detail], [false, "2 are not in Google Photos. The phone's bin has them until you empty it."])
is("nothing known is not safe", P.gone([], 2, now).safe, false)
is("nothing asked is no error", P.gone([], 0, now).safe, false)
is("the title always says where from", P.gone([sent, sent], 2, now).title, "Delete these 2 pictures from the phone?")
console.log(`photos-app-logic-test: ${n} passed`)
