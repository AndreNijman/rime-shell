.pragma library
// What the store says about an app, apart from drawing it.
// tests/store-app-logic-test.js holds it to that.

function size(bytes) {
    if (!(bytes > 0)) return ""
    if (bytes < 1e6) return "under 1 MB"
    const unit = bytes >= 1e9 ? 1e9 : 1e6, n = bytes / unit
    return (n < 10 && unit === 1e9 ? n.toFixed(1) : String(Math.round(n))) + (unit === 1e9 ? " GB" : " MB")
}

function fit(kind) {
    return ({ phone: "Made for phones", unknown: "May not fit a phone’s screen", wide: "Made for a bigger screen" })[kind] || ""
}

// Little enough to get without saying how much: the first app brings a
// gigabyte of shared parts with it.
function small(cost, state) { return cost.download <= 1e8 && cost.space <= state.free }

// The pick of the week: one of the shelves' apps that is not on the phone yet,
// another each Monday. And the shelves without it.
function pick(shelves, state, seconds) {
    const all = [].concat(...(shelves || []).map(s => s.apps)).filter(a => standing(a, state) === "")
    return all.length > 0 ? all[Math.floor((seconds / 86400 + 3) / 7) % all.length] : null
}
function without(shelves, app) {
    return (shelves || []).map(s => ({ title: s.title, apps: s.apps.filter(a => !app || a.id !== app.id) })).filter(s => s.apps.length > 0)
}

// A colour for what has none of its own, the same every time.
function hue(id) {
    let h = 7
    for (let i = 0; i < id.length; i++) h = (h * 31 + id.charCodeAt(i)) % 997
    return h / 997
}

const KINDS = { Phone: "phone", Chat: "chat", Games: "game", Media: "music", Photos: "picture", News: "news", Learn: "learn", Internet: "globe", Work: "work", Code: "code", Tools: "tools" }
function kindGlyph(id) { return KINDS[id] || "grid" }
// What an app may use, by the helper's words for it.
function reachGlyph(what) {
    const known = [[/^Run anything/, "unlocked"], [/^Talk to/, "talk"], [/files$/, "folder"], [/^Your /, "folder"], [/internet/, "wifi"], [/microphone/, "mic"], [/^Cameras/, "camera"]].find(k => k[0].test(what))
    return known ? known[1] : "info"
}

const STEPS = { waiting: "Waiting", starting: "Getting ready", downloading: "Downloading", installing: "Installing", removing: "Removing" }
function step(job) {
    if (!job) return ""
    if (job.step === "failed") return job.act === "remove" ? "Not removed" : job.act === "update" ? "Not updated" : "Not installed"
    const word = STEPS[job.step] || ""
    return job.step === "downloading" ? word + ", " + percent(job) : word
}
function percent(job) { return Math.floor(100 * Math.min(1, Math.max(0, job ? job.done : 0))) + "%" }

// Where an app stands, from what the helper last said:
// job, failed, update, own (it came with Rime), here, or "" for not on the phone.
function standing(app, state) {
    if (!app) return ""
    const job = jobOf(app, state)
    if (job) return job.step === "failed" ? "failed" : "job"
    const android = app.kind === "android", a = state.android || {}
    const here = android ? (a.installed || {})[app.id] : (state.installed || {})[app.id]
    if (here) return ((android ? a.updates : state.updates) || []).some(u => u.id === app.id) ? "update" : "here"
    return app.with ? "own" : ""
}
function jobOf(app, state) { return (state.jobs || []).find(j => j.id === app.id && j.kind === app.kind) || null }

// The end of an app's row.
function mark(app, state) {
    switch (standing(app, state)) {
    case "job": { const j = jobOf(app, state); return j.step === "downloading" ? percent(j) : step(j) }
    case "failed": return step(jobOf(app, state))
    case "update": return "Update"
    case "here": case "own": return "On this phone"
    }
    return ""
}

// Whether an app on the phone is waiting for an update, or getting one.
function waits(app, state) { const j = jobOf(app, state); return standing(app, state) === "update" || (j !== null && j.act === "update") }

function updates(state) { return (state.updates || []).concat((state.android || {}).updates || []) }

function date(seconds) {
    if (!(seconds > 0)) return ""
    const d = new Date(seconds * 1000)
    return d.getDate() + " " + ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"][d.getMonth()] + " " + d.getFullYear()
}

// F-Droid's names for what it warns of.
const WARNINGS = { Ads: "Shows ads", Tracking: "Tracks you", NonFreeNet: "Depends on a service that isn’t free software", NonFreeDep: "Needs other software that isn’t free",
                   NonFreeAdd: "Promotes software that isn’t free", KnownVuln: "Has a known security hole", NSFW: "Has adult content", UpstreamNonFree: "Its original isn’t all free software",
                   NonFreeAssets: "Has artwork that isn’t free to reuse", DisabledAlgorithm: "Is signed in an old, weak way", NoSourceSince: "Its source code is no longer published", TetheredNet: "Is tied to one online service" }
function warnings(list) { return (list || []).map(w => WARNINGS[w] || w) }

// Licence names for people: SPDX is for lawyers and machines.
function licence(app) { return app.free === false ? "Not open source" : app.licence ? "Open source" : "" }

// The Flatpak app an entry of the drawer starts, or the Android one, or null for what came with Rime.
function removable(id, command) {
    if (id.startsWith("waydroid.")) return { kind: "android", id: id.slice("waydroid.".length) }
    const c = command || [], run = c.indexOf("run")
    if (run < 1 || !/(^|\/)flatpak$/.test(c[run - 1])) return null
    const app = c.slice(run + 1).find(a => !a.startsWith("-"))
    return app ? { kind: "flathub", id: app } : null
}
