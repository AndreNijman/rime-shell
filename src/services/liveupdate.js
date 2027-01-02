// ─── liveupdate.js ───────────────────────────────────────────────────────────
// Pure logic behind Settings → Updates: reading what the OS's live update
// engine and its update checker left in /run, and turning it into something the
// page can render without holding any of the reasoning itself.
//
// Kept out of the QML for the same reason firewall.js is: this is the part with
// edge cases, and tests/liveupdate-test.js exercises THIS file — the one the
// shell loads. Nothing here does I/O, nothing knows about Theme, and every
// function is data → data.
//
// ── The files ───────────────────────────────────────────────────────────────
//
//   /run/rime-live/status.json   written atomically by root (`sudo rime update`
//                                and the engine behind it), schema 1
//   /run/rime-update/state       key=value lines from the 6-hourly checker:
//                                state=available|none, digest=sha256:…,
//                                release=<the release on offer>,
//                                running=<the release this machine booted>
//                                (the last two only from checkers that know
//                                them; the NixOS one always has)
//   /run/rime-live/progress.json how far the update running now has got, and how
//                                the last one ended, schema 1 (NixOS only)
//
// All are absent on most machines most of the time, and all are DISPLAY DATA.
// The shell never runs anything named in them: the only commands it can start
// are the constants at the bottom of this file. Every string is
// capped and stripped of control characters, unknown fields are dropped, and a
// document that is not schema 1 is reported as unreadable rather than guessed at.
// ─────────────────────────────────────────────────────────────────────────────

var SCHEMA = 1

var MAX_COMPONENTS = 32
var MAX_VERSIONS = 8

var STATES = ["idle", "staged", "activating", "verifying", "active", "deferred",
              "rolled-back", "failed", "superseded"]
var COMPONENT_STATES = ["unchanged", "active", "active-at-next-use", "deferred", "pending",
                        "failed-rolled-back", "failed", "not-applicable"]
// What is still needed after a transaction, from least to most disruptive.
var REQUIREMENTS = ["nothing", "next-use", "live-reload", "service-restart", "app-restart",
                    "driver-reload", "compositor-handover", "session-restart", "soft-reboot",
                    "kernel-transition", "reboot"]
// From here up, only a restart of some kind finishes the job.
var RESTART_FROM = REQUIREMENTS.indexOf("session-restart")

// A string from the file, made safe to show: control characters (newlines
// included) become spaces, runs of whitespace collapse, and anything longer
// than `max` is cut with an ellipsis. Not a string at all is "".
function clean(v, max) {
    if (typeof v !== "string") return ""
    var s = v.replace(/[\u0000-\u001f\u007f-\u009f\u2028\u2029]/g, " ")
             .replace(/\s+/g, " ").trim()
    if (s.length > max) s = s.slice(0, Math.max(0, max - 1)) + "…"
    return s
}

function oneOf(v, list) {
    return typeof v === "string" && list.indexOf(v) >= 0 ? v : ""
}

function _release(o) {
    if (!o || typeof o !== "object" || Array.isArray(o)) return null
    return { digest: clean(o.digest, 80), release: clean(o.release, 40) }
}

function _component(o) {
    if (!o || typeof o !== "object" || Array.isArray(o)) return null
    var versions = []
    if (Array.isArray(o.versions))
        for (var i = 0; i < o.versions.length && versions.length < MAX_VERSIONS; i++) {
            var v = clean(o.versions[i], 120)
            if (v !== "") versions.push(v)
        }
    var id = clean(o.component, 40)
    var label = clean(o.label, 60)
    return {
        component:   id,
        label:       label !== "" ? label : (id !== "" ? id : "Unnamed component"),
        state:       oneOf(o.state, COMPONENT_STATES) || "unknown",
        requirement: oneOf(o.requirement, REQUIREMENTS),
        detail:      clean(o.detail, 300),
        versions:    versions
    }
}

// parseStatus(text) → { present, ok, error, …fields }
//   present  false: there is no file (or it is empty) — the normal case
//   ok       true only for a JSON object that says schema 1
function parseStatus(text) {
    var t = typeof text === "string" ? text.trim() : ""
    var none = { present: t !== "", ok: false, error: "" }
    if (t === "") return none
    var d
    try { d = JSON.parse(t) } catch (e) { none.error = "The live update status could not be read."; return none }
    if (!d || typeof d !== "object" || Array.isArray(d)) {
        none.error = "The live update status could not be read."
        return none
    }
    if (d.schema !== SCHEMA) {
        none.error = "The live update status is in a format this version of Rime Shell does not know."
        return none
    }
    var comps = []
    if (Array.isArray(d.components))
        for (var i = 0; i < d.components.length && comps.length < MAX_COMPONENTS; i++) {
            var c = _component(d.components[i])
            if (c) comps.push(c)
        }
    return {
        present:        true,
        ok:             true,
        error:          "",
        updated:        typeof d.updated === "number" && isFinite(d.updated) ? d.updated : 0,
        txn:            clean(d.txn, 64),
        state:          oneOf(d.state, STATES) || "unknown",
        booted:         _release(d.booted),
        target:         _release(d.target),
        stagedForBoot:  d.staged_for_boot === true,
        components:     comps,
        remaining:      oneOf(d.remaining, REQUIREMENTS),
        recommendation: clean(d.recommendation, 200),
        summary:        clean(d.summary, 300)
    }
}

// A Rime release ID (files/scripts/stamp-release's rule: YYYY.MM.DD, or
// YYYY.MM.DD.N with N >= 2), or "". These go into a URL, so nothing looser.
var RELEASE_ID = /^\d{4}\.\d{2}\.\d{2}(?:\.(?:[2-9]|[1-9]\d+))?$/

function releaseId(v) {
    return typeof v === "string" && RELEASE_ID.test(v) ? v : ""
}

// parseChecker(text) → { present, state: "available"|"none"|"", digest,
//                        release, running }
// key=value lines; anything else on a line is ignored, as are unknown keys.
// release and running are "" unless they are release IDs.
function parseChecker(text) {
    var out = { present: false, state: "", digest: "", release: "", running: "" }
    if (typeof text !== "string" || text.trim() === "") return out
    out.present = true
    var lines = text.split("\n")
    for (var i = 0; i < lines.length && i < 64; i++) {
        var l = lines[i]
        var eq = l.indexOf("=")
        if (eq <= 0) continue
        var k = l.slice(0, eq).trim()
        var v = l.slice(eq + 1).trim()
        if (k === "state") out.state = oneOf(v, ["available", "none"])
        else if (k === "digest") out.digest = clean(v, 80)
        else if (k === "release") out.release = releaseId(v)
        else if (k === "running") out.running = releaseId(v)
    }
    return out
}

function _needsRestart(req) {
    return REQUIREMENTS.indexOf(req) >= RESTART_FROM
}

// ── How far an update is ────────────────────────────────────────────────────

var RUN_STATES = ["running", "done", "failed"]
// In the order they run. Apps come twice: Flatpaks before the firmware and
// catalogue apps after it, so the two are one part of the update to a reader.
var STEPS = ["checking", "downloading", "installing", "activating", "apps", "firmware"]

function _count(v) {
    return typeof v === "number" && isFinite(v) && v > 0 ? Math.floor(v) : 0
}

// parseProgress(text) → { ok, state, step, from, release, bytes, total, rate,
//                         message, partial, started, updated }
// Anything but a schema 1 document with a state and a step it knows is not ok.
function parseProgress(text) {
    var d = null
    try { d = JSON.parse(typeof text === "string" ? text : "") } catch (e) {}
    if (!d || typeof d !== "object" || d.schema !== SCHEMA
            || oneOf(d.state, RUN_STATES) === "" || oneOf(d.step, STEPS) === "") return { ok: false }
    var total = _count(d.total)
    return {
        ok: true, state: d.state, step: d.step,
        from: releaseId(d.from), release: releaseId(d.release),
        bytes: Math.min(_count(d.bytes), total), total: total, rate: _count(d.rate),
        message: clean(d.message, 300), partial: d.partial === true,
        started: _count(d.started), updated: _count(d.updated)
    }
}

// "1.2 of 2.8 GB", both in the unit of the whole.
function amount(bytes, total) {
    var u = total >= 1e9 ? [1e9, "GB", 1] : total >= 1e6 ? [1e6, "MB", 0] : [1e3, "kB", 0]
    return (bytes / u[0]).toFixed(u[2]) + " of " + (total / u[0]).toFixed(u[2]) + " " + u[1]
}

function timeLeft(seconds) {
    if (!isFinite(seconds) || seconds < 0) return ""
    if (seconds < 60) return "less than a minute left"
    var min = Math.ceil(seconds / 60)
    return "about " + (min < 90 ? min + " min" : Math.round(min / 60) + " h") + " left"
}

// What the updater is doing, for the bar and for Settings. `run` is
// UpdateRunService.run: { phase, progress, message }, where phase is
//   ""        nothing to tell
//   asking    the password is being asked for
//   starting  the updater was started and has not said anything yet
//   running   progress says where it is
//   failed    it ended without installing the system; message says why
//   done      it ended; message says why nothing was installed, if nothing was
//
// doing(run) → { on, title, brief, percent, amount, more, install, extras }
//   on       an update is under way
//   percent  of the download, whole, -1 while it is not known. There is none
//            for the whole update: nobody knows how long the rest takes.
//   install, extras  waiting | now | done: the parts after the download
function doing(run) {
    var out = { on: false, title: "", brief: "", percent: -1, amount: "", more: "",
                install: "waiting", extras: "waiting", fetch: "waiting" }
    var phase = run ? run.phase : ""
    if (phase !== "starting" && phase !== "running") return out
    out.on = true
    if (phase === "starting") {
        out.title = "Starting the update…"; out.brief = "Starting update"
        return out
    }
    var p = run.progress
    var words = {
        checking:    ["Checking for the update…",  "Checking for update"],
        downloading: ["Downloading the update…",   "Downloading"],
        installing:  ["Installing the update…",    "Installing update"],
        activating:  ["Starting to use the update…", "Applying update"],
        apps:        ["Updating apps…",            "Updating apps"],
        firmware:    ["Updating device firmware…", "Updating firmware"]
    }[p.step]
    out.title = words[0]; out.brief = words[1]
    var at = STEPS.indexOf(p.step)
    out.fetch = at < 1 ? "waiting" : at === 1 ? "now" : "done"
    out.install = at < 2 ? "waiting" : at < 4 ? "now" : "done"
    out.extras = at < 4 ? "waiting" : "now"
    if (p.total > 0 && at >= 1) {
        out.percent = at > 1 || p.bytes >= p.total ? 100 : Math.min(99, Math.floor(100 * p.bytes / p.total))
        out.amount = amount(p.bytes, p.total)
    }
    if (p.step === "downloading" && out.percent >= 0) {
        out.brief += " " + out.percent + "%"
        if (p.rate > 0) {
            var left = timeLeft((p.total - p.bytes) / p.rate)
            out.more = (p.rate >= 1e6 ? (p.rate / 1e6).toFixed(1) + " MB/s" : Math.ceil(p.rate / 1e3) + " kB/s")
                     + (p.bytes < p.total ? ", " + left : "")
        }
    }
    return out
}

// The run failed, and no later word on this computer is newer: an update that
// got as far as changing the running system wrote status.json after it began,
// and that says more (undone, or waiting for a restart).
function _runFailed(run, s) {
    return !!run && run.phase === "failed"
        && !(s.ok && run.progress && run.progress.ok && s.updated >= run.progress.started)
}

// What the last run left to say beside the page's answer, or "".
function afterword(run) {
    if (!run || run.phase !== "done") return ""
    return run.message !== "" ? run.message
         : run.progress && run.progress.partial ? "Some apps or device firmware could not be updated." : ""
}

// What a requirement still asks of the user, as the end of a sentence.
function requirementLine(req) {
    switch (req) {
        case "next-use":            return "takes effect the next time it is used"
        case "live-reload":         return "reloads on its own"
        case "service-restart":     return "a service restarts"
        case "app-restart":         return "restart the app"
        case "driver-reload":       return "the driver reloads"
        case "compositor-handover": return "the compositor hands over"
        case "session-restart":     return "log out and back in"
        case "soft-reboot":         return "a quick restart"
        case "kernel-transition":   return "restart into the new kernel"
        case "reboot":              return "restart the computer"
        default:                    return ""
    }
}

// hero(status, checker, run) → { kind, title, detail, tone, glyph }
//   kind  up-to-date | available | unknown | applying | active | deferred |
//         restart | rolled-back | failed, and from `run` (doing(), optional):
//         asking | updating | nothing
//   tone  ok | warn | bad | neutral
function hero(status, checker, run) {
    var s = status || { present: false, ok: false }
    var c = checker || { present: false, state: "" }
    var summary = s.ok ? s.summary : ""
    var now = doing(run)

    if (run && run.phase === "asking")
        return { kind: "asking", title: "Waiting for your password…", tone: "neutral", glyph: "󰌾",
                 detail: "Updating Rime needs an administrator's password." }
    if (now.on)
        return { kind: "updating", title: now.title, tone: "neutral", glyph: "󰑐",
                 detail: (run.progress && run.progress.release ? "Rime " + run.progress.release + ". " : "")
                         + "You can keep working, and close this window." }
    if (_runFailed(run, s))
        return { kind: "failed", title: "The update did not go in", tone: "bad", glyph: "󰅙",
                 detail: run.message || "The updater did not say why." }

    if (s.ok) {
        switch (s.state) {
        case "rolled-back":
            return { kind: "rolled-back", title: "Live activation rolled back", tone: "bad", glyph: "󰕍",
                     detail: summary || "Something did not pass its check, so the running system was put back as it was." }
        case "failed":
            return { kind: "failed", title: "Live activation failed", tone: "bad", glyph: "󰅙",
                     detail: summary || "The update could not be applied to the running system." }
        case "staged":
        case "activating":
        case "verifying":
            return { kind: "applying", title: "Applying the update…", tone: "neutral", glyph: "󰑐",
                     detail: summary }
        case "deferred": {
            var waiting = ""
            for (var i = 0; i < s.components.length; i++)
                if (s.components[i].state === "deferred") { waiting = s.components[i]; break }
            return { kind: "deferred", tone: "warn", glyph: "󰔟",
                     title: "Waiting for " + (waiting ? waiting.label : "the next step"),
                     detail: summary || (waiting ? waiting.detail : "") }
        }
        case "active":
            if (_needsRestart(s.remaining))
                return { kind: "restart", title: "Restart recommended", tone: "warn", glyph: "󰜉",
                         detail: summary || ("Still to do: " + requirementLine(s.remaining) + ".") }
            return { kind: "active", title: "Activated live", tone: "ok", glyph: "󰄬",
                     detail: summary || "The update is running now; nothing else is needed." }
        case "idle":
            if (s.stagedForBoot)
                return { kind: "restart", title: "Restart recommended", tone: "warn", glyph: "󰜉",
                         detail: summary || "An update is ready and starts with the next restart." }
            break
        }
        // superseded, unknown, idle with nothing staged: the checker decides.
    }

    if (c.state === "available")
        return { kind: "available", title: "Update available", tone: "warn", glyph: "󰚰",
                 detail: "A newer Rime release is published. Update now installs it." }
    if (c.state === "none")
        return { kind: "up-to-date", title: "Up to date", tone: "ok", glyph: "󰄬",
                 detail: afterword(run) || "The last check found nothing newer than what is running." }
    if (run && run.phase === "done" && run.message !== "")
        return { kind: "nothing", title: "Nothing to install", tone: "ok", glyph: "󰄬", detail: run.message }
    return { kind: "unknown", title: "Not checked yet", tone: "neutral", glyph: "󰋗",
             detail: s.error || "This computer has not looked for an update since it started." }
}

// indicator(status, checker, run) → { kind, glyph, tone, tooltip }
// The top bar's update icon: shown only when there is something for the user
// to do or to know, so `kind` is "" (draw nothing, take no width) whenever the
// machine is up to date, never checked, or in the middle of an update.
//   kind  "" | available | restart | rolled-back | failed
// The glyphs are hero()'s, so the bar and Settings → Updates agree.
var INDICATOR_NONE = { kind: "", glyph: "", tone: "neutral", tooltip: "" }

function indicator(status, checker, run) {
    var s = status || { ok: false }
    var c = checker || { state: "", digest: "" }

    // The bar says how far it is in a place of its own.
    if (doing(run).on) return INDICATOR_NONE
    if (_runFailed(run, s))
        return { kind: "failed", glyph: "󰅙", tone: "bad", tooltip: "An update could not be installed" }

    if (s.ok) {
        switch (s.state) {
        case "failed":
            // A failure after the release was queued for boot still installs
            // it at the next restart (docs/live-update.md: "either
            // download-only or queued, both safe").
            return { kind: "failed", glyph: "󰅙", tone: "bad",
                     tooltip: s.stagedForBoot ? "An update could not be applied live; it applies at the next restart"
                                              : "An update could not be applied" }
        case "rolled-back":
            return { kind: "rolled-back", glyph: "󰕍", tone: "bad",
                     tooltip: s.stagedForBoot ? "An update was undone and applies at the next restart"
                                              : "An update was undone" }
        case "active":
        case "deferred":
        case "idle":
            // A restart finishes the job only when something is queued for
            // the next boot: `--plan` and `--live-only` leave a restart owed
            // in `remaining` with nothing queued, and restarting would not
            // install anything.
            if (s.stagedForBoot && (s.state === "idle" || _needsRestart(s.remaining)))
                return { kind: "restart", glyph: "󰜉", tone: "warn",
                         tooltip: s.remaining === "session-restart"
                                  ? "Log out and back in to finish the update"
                                  : "Restart to finish the update" }
            break
        case "staged":
        case "activating":
        case "verifying":
            // It is going on.
            return INDICATOR_NONE
        }
    }

    // "available" with no digest is a partial write (rime-update-notice
    // ignores it too). A digest that is already running, or already queued or
    // applied by `sudo rime update`, is not news: the checker only notices on
    // its next run, up to six hours later.
    if (c.state === "available" && c.digest !== "") {
        if (s.ok && s.booted && s.booted.digest === c.digest) return INDICATOR_NONE
        if (s.ok && s.target && s.target.digest === c.digest
                && (s.stagedForBoot || s.state === "active")) return INDICATOR_NONE
        return { kind: "available", glyph: "󰚰", tone: "warn",
                 tooltip: "A Rime update is available" }
    }
    return INDICATOR_NONE
}

// whatsNew(status, checker, bootedId) → { url, release, from } or null
// The "What's in this update" notes, named by their page on rimeos.com: the
// release this update brings, with ?from= the release this machine runs, so
// the page also lists every release in between. Offered only where the bar's
// icon is about an update still to come:
//   available                       the checker's release=
//   restart, and a failure or an    the release `sudo rime update` installed
//   undo that still applies at the  (status.json target.release), which runs
//   next restart                    after the restart
// Nothing (null) when the icon is not shown, or for a failure that left
// nothing queued. A target that is not known (a checker without release=)
// is the list of updates, never a guessed URL. `from`, in order: the image's
// own release.json (bootedId), status.json's booted release, the checker's
// running=; dropped when it is not a release ID or is the target itself.
var UPDATES_URL = "https://rimeos.com/updates"

function whatsNew(status, checker, bootedId) {
    var s = status || { ok: false }
    var c = checker || { state: "" }
    var kind = indicator(s, c).kind
    var target = ""
    if (kind === "available") target = releaseId(c.release)
    else if (kind === "restart" || ((kind === "failed" || kind === "rolled-back") && s.stagedForBoot))
        target = s.target ? releaseId(s.target.release) : ""
    else return null

    var from = releaseId(bootedId)
        || (s.ok && s.booted ? releaseId(s.booted.release) : "")
        || releaseId(c.running)
    if (target === "") return { url: UPDATES_URL, release: "", from: "" }
    if (from === target) from = ""
    return { url: UPDATES_URL + "/" + target + (from !== "" ? "?from=" + from : ""),
             release: target, from: from }
}

// chip(componentState) → { text, tone }
function chip(state) {
    switch (state) {
        case "unchanged":          return { text: "Unchanged",     tone: "neutral" }
        case "active":             return { text: "Active",        tone: "ok" }
        case "active-at-next-use": return { text: "At next use",   tone: "ok" }
        case "deferred":           return { text: "Waiting",       tone: "warn" }
        case "pending":            return { text: "After restart", tone: "warn" }
        case "failed-rolled-back": return { text: "Rolled back",   tone: "bad" }
        case "failed":             return { text: "Failed",        tone: "bad" }
        case "not-applicable":     return { text: "Not used",      tone: "neutral" }
        default:                   return { text: "Unknown",       tone: "neutral" }
    }
}

// The description under a component's label: its detail, then what moved.
function componentLine(c) {
    if (!c) return ""
    var parts = []
    if (c.detail !== "") parts.push(c.detail)
    if (c.versions.length > 0) parts.push(c.versions.join(", "))
    return parts.join(" · ")
}

// ── The only commands the shell can start for an update ─────────────────────
// Constants, never assembled from the files above.
//
// APPLY_ARGV asks rimed to start the system's own updater, which runs in the
// background; polkit asks for the password in a window of its own, so the wait
// is a person's (busctl alone gives up after 25 s). applied() reads its answer.
var APPLY_ARGV = ["busctl", "--system", "--timeout=600", "call", "org.rimeos.Rimed1", "/org/rimeos/Rimed1",
                  "org.rimeos.Rimed1.Updates", "Apply"]

// applied(code, text, ms) → { kind, message }: what became of APPLY_ARGV, `ms`
// after it was asked.
//   ok        the updater was started
//   declined  nobody gave the password
//   terminal  this system has no updater to start (bootc, an older rimed, no
//             rimed), or nobody can be asked here (refused too soon for a
//             person: there is no password window): UPDATE_ARGV instead
//   failed    anything else, in its own words
function applied(code, text, ms) {
    if (code === 0) return { kind: "ok", message: "" }
    var t = clean(text, 300).replace(/^Call failed: /, "")
    if (/not authori[sz]ed|access ?denied|permission denied|authentication is required/i.test(t))
        return { kind: ms < 700 ? "terminal" : "declined", message: "" }
    if (t === "" || code === 127
            || /NixOS only|unknown (interface|method|object)|no such (interface|method|object)|not provided by any|not activatable|failed to (connect|set)|unit \S+ not found/i.test(t))
        return { kind: "terminal", message: "" }
    return { kind: "failed", message: t }
}

// The rest run in the user's
// terminal through DesktopExec.runInTerminal, wrapped so the window stays open
// until Enter: the plan and the explanation are output to READ, and a terminal
// that closes the instant the command exits shows neither. The plan needs root:
// it downloads the release (staged download-only, never queued for boot) to
// measure it. `sudo` asks for the password in that terminal; the shell holds
// no privilege and asks for none.
var HOLD = "\"$@\"; printf '\\nPress Enter to close this window. '; read -r _"
var UPDATE_ARGV  = ["sh", "-c", HOLD, "sh", "sudo", "rime", "update"]
var PLAN_ARGV    = ["sh", "-c", HOLD, "sh", "sudo", "rime", "update", "--plan"]
var EXPLAIN_ARGV = ["sh", "-c", HOLD, "sh", "rime", "live", "explain"]

if (typeof module !== "undefined" && module.exports)
    module.exports = {
        clean: clean,
        parseStatus: parseStatus,
        parseChecker: parseChecker,
        parseProgress: parseProgress,
        doing: doing,
        afterword: afterword,
        timeLeft: timeLeft,
        applied: applied,
        APPLY_ARGV: APPLY_ARGV,
        hero: hero,
        indicator: indicator,
        whatsNew: whatsNew,
        releaseId: releaseId,
        UPDATES_URL: UPDATES_URL,
        chip: chip,
        componentLine: componentLine,
        requirementLine: requirementLine,
        UPDATE_ARGV: UPDATE_ARGV,
        PLAN_ARGV: PLAN_ARGV,
        EXPLAIN_ARGV: EXPLAIN_ARGV,
        MAX_COMPONENTS: MAX_COMPONENTS
    }
