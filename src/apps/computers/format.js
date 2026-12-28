.pragma library
// What the screens of Rime Computers say, as plain functions
// (tests/computers-app-logic-test.js runs them in node).

// How long ago, in one short word. Both in milliseconds.
function ago(then, now) {
    if (!(then > 0)) return ""
    const s = Math.max(0, Math.round((now - then) / 1000))
    if (s < 60) return "now"
    if (s < 3600) return Math.floor(s / 60) + " min"
    if (s < 86400) return Math.floor(s / 3600) + " h"
    return Math.floor(s / 86400) + " d"
}

function upper(s) { return s ? s[0].toUpperCase() + s.slice(1) : "" }

// What a tool would do, asked in words. From a list, so an agent cannot word
// it; a tool that is not on it is asked about by its name.
const ASKS = {
    run_command: "Run a command?", bash: "Run a command?", shell: "Run a command?", exec: "Run a command?",
    write_file: "Write a file?", write: "Write a file?", edit_file: "Change a file?", edit: "Change a file?", apply_patch: "Change files?",
    read_file: "Read a file?", read: "Read a file?", delete_file: "Delete a file?", web_fetch: "Open a web page?", webfetch: "Open a web page?"
}
function question(tool) {
    const t = String(tool || "")
    return Object.prototype.hasOwnProperty.call(ASKS, t.toLowerCase()) ? ASKS[t.toLowerCase()] : "Use " + (t || "a tool") + "?"
}

function count(n, one, many) { return n + " " + (n === 1 ? one : many) }

// The line under a computer's name.
function computerLine(c) {
    switch (c.phase) {
    case "connecting": return "Connecting…"
    case "waiting": return "Can’t reach it. Trying again"
    case "refused": return "It no longer accepts this phone"
    case "off": return "Not connected"
    }
    if (!c.known) return "Connected"
    const parts = [c.live > 0 ? count(c.live, "agent", "agents") : "No agents"]
    return parts.concat(condition(c)).join(", ")
}

// Its battery and its lock, when it says.
function condition(c) {
    const s = c.status || {}, parts = []
    if (typeof s.battery === "number") parts.push(s.battery + "%" + (s.charging ? ", charging" : " battery"))
    if (s.locked === true) parts.push("locked")
    return parts
}

// Live sessions first, the ones waiting for a person before the rest, then
// the newest activity.
function sorted(list) {
    return (list || []).slice().sort((a, b) =>
        (b.live - a.live) || (b.needs - a.needs) || (b.last - a.last) || (b.id - a.id))
}

function sessionLine(s, now) {
    if (s.paused) return "Paused"
    const t = ago(s.last, now), long = t !== "" && t !== "now"
    if (!s.live) return upper(s.label === "unknown" ? "ended" : s.label) + (long ? " " + t + " ago" : "")
    if (s.needs) return upper(s.label)
    // It last wrote something then; how long it has worked is not known.
    return (s.label === "unknown" ? "Running" : upper(s.label)) + (long ? ", quiet for " + t : "")
}

// The running session something happened in last, or null.
function latest(list) {
    return (list || []).filter(s => s.live).reduce((a, b) => a === null || b.last > a.last ? b : a, null)
}

// Why the second pairing did not happen. The computer's own words, but for the
// one a person meets: a digit mistyped, which uses the code up.
function joinRefused(message, machine) {
    return /^the code did not match/i.test(message) ? "That code didn’t match. Show a new one on " + machine + "." : message
}

// Everything waiting for an answer, on every computer.
function waiting(computers, asks) {
    const out = []
    for (const c of computers)
        for (const a of ((asks[c.id] || {}).approvals || []))
            out.push({ computer: c.id, machine: c.name, up: c.phase === "up", ask: a, key: c.id + " " + a.id + " " + a.fingerprint })
    return out
}

// A key event as the terminal and the touchpad name it, or "".
function keyName(key, Qt) {
    const names = {}
    names[Qt.Key_Escape] = "escape"; names[Qt.Key_Tab] = "tab"; names[Qt.Key_Backtab] = "tab"
    names[Qt.Key_Return] = "enter"; names[Qt.Key_Enter] = "enter"; names[Qt.Key_Backspace] = "backspace"
    names[Qt.Key_Up] = "up"; names[Qt.Key_Down] = "down"; names[Qt.Key_Left] = "left"; names[Qt.Key_Right] = "right"
    names[Qt.Key_Home] = "home"; names[Qt.Key_End] = "end"; names[Qt.Key_PageUp] = "pageup"
    names[Qt.Key_PageDown] = "pagedown"; names[Qt.Key_Insert] = "insert"; names[Qt.Key_Delete] = "delete"
    if (names[key]) return names[key]
    if (key >= Qt.Key_F1 && key <= Qt.Key_F12) return "f" + (key - Qt.Key_F1 + 1)
    return ""
}

// Shift 1, Alt 2, Ctrl 4: the terminal's numbers for them.
function modBits(m, Qt) {
    return (m & Qt.ShiftModifier ? 1 : 0) | (m & Qt.AltModifier ? 2 : 0) | (m & Qt.ControlModifier ? 4 : 0)
}

// The letter of a key pressed with Ctrl or Alt: its text is a control
// character then, or empty.
function keyLetter(key, shift) {
    if (key < 0x20 || key > 0x7e) return ""
    const c = String.fromCharCode(key)
    return shift ? c : c.toLowerCase()
}

if (typeof module !== "undefined")
    module.exports = { ago, question, condition, latest, count, computerLine, sorted, sessionLine, joinRefused, waiting, keyName, modBits, keyLetter }
