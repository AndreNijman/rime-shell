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
