// check-ipc-while-locked.js: every IPC verb of the Shell either refuses first thing
// while the session is locked, or is on the list below of those that must work then.
// A new verb is on neither, and fails here until somebody has decided.
"use strict"
const fs = require("fs"), path = require("path")
const root = path.join(__dirname, "..")
const src = fs.readFileSync(process.argv[2] || path.join(root, "src/state/IpcManager.qml"), "utf8")

const WORKS = {
    "lockscreen": ["lock", "unlock"],          // unlock does nothing, ever
    "shell": ["revision", "state"],            // the updater asks whether it is locked
    "idle": ["dim", "screenOff", "wake", "state"],
    "keyboard-layout": ["next", "prev"],       // the password may need the other one
    "caffeine": ["toggle", "state"],
    "display": ["revert"],                     // a layout nobody can see gets put back
    "nexus": ["close", "pages"],               // pages: ids that are in the source
    "notepad-toggle": ["close"], "overview-toggle": ["close"], "context-menu": ["close"],
    "agent-help": ["close", "sections"], "window-switcher": ["cancel"], "touchpad": ["stop"],
}
// These refuse in a function of their own, checked with the same rule.
const VIA = { "toggleDashboard": 0, "toggleOverview": 0 }

let failed = 0, n = 0
const fail = m => { failed++; console.log("  FAIL " + m) }
const guard = /^\s*(\/\/[^\n]*\n\s*)*if \(LockState\.sealed\) return\b/
for (const f in VIA) {
    const m = new RegExp("\\n    function " + f + "\\([^)]*\\) \\{\\n").exec(src)
    if (!m || !guard.test(src.slice(m.index + m[0].length))) fail(f + "() does not refuse first")
}
const blocks = src.split(/IpcHandler \{/).slice(1)
for (const b of blocks) {
    const target = (/^\s*target: "([^"]+)"/.exec(b) || [])[1]
    if (!target) { fail("a handler without a target where one is expected"); continue }
    const end = b.search(/\n    \}/)
    const body = b.slice(0, end)
    for (const m of body.matchAll(/\n        function (\w+)\([^)]*\)(?:: \w+)? \{/g)) {
        n++
        const rest = body.slice(m.index + m[0].length)
        if ((WORKS[target] || []).includes(m[1])) continue
        const via = /^\s*(?:return )?root\.(\w+)\([^)]*\)\s*\}/.exec(rest)
        if (guard.test(rest) || (via && via[1] in VIA)) continue
        if (target === "voice-ptt" && m[1] === "toggle" && /^\s*if \(LockState\.sealed && !PushToTalkService\.micOpen\) return/.test(rest)) continue
        if (target === "screenrec-on" && /else if \(LockState\.sealed\) \{\s*return/.test(rest)) continue
        fail(target + " " + m[1] + " runs while the session is locked")
    }
}
for (const t in WORKS) for (const f of WORKS[t])
    if (!blocks.some(b => b.includes('target: "' + t + '"') && new RegExp("function " + f + "\\(").test(b)))
        fail("the list names " + t + " " + f + ", which is gone")
if (n < 60) fail("only " + n + " verbs found; this check no longer reads the file")
console.log("check-ipc-while-locked: " + n + " verbs, failed=" + failed)
process.exit(failed ? 1 : 0)
