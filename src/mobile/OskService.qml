pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "osklayout.js" as Layout

// ─────────────────────────────────────────────────────────────────────────────
// OskService — whether the on-screen keyboard is up, and where its keys go.
//
// scripts/rime-osk.py is the Wayland half: it is the seat's input method, so it
// says when a text field takes focus, and it types. This holds the policy.
//
// The keyboard comes up by itself with a text field and leaves with it. Put
// away by hand, it stays away until the next field. `manual` is the person
// asking for it where nothing asked (a terminal or a game that does not speak
// text-input): then the row with Esc, Tab, Ctrl and arrows shows too.
// ─────────────────────────────────────────────────────────────────────────────
Singleton {
    id: root

    property bool ready: false
    property bool fieldActive: false
    property int  hint: 0
    property int  purposeId: 0
    property bool manual: false
    property bool dismissed: false

    readonly property string purpose: root.fieldActive ? Layout.purposeName(root.purposeId, root.hint) : "text"
    readonly property bool secret:  root.fieldActive && Layout.isSecret(root.hint, root.purposeId)
    readonly property bool control: !root.fieldActive || root.purpose === "terminal"
    readonly property bool open: root.ready && (root.manual || (root.fieldActive && !root.dismissed))

    // The drawn keyboard's height while it is up, for whatever has to clear it.
    property real height: 0
    // Any of it is still on the screen, on its way out too.
    property bool drawn: false

    // How many words slid away on Backspace can come back.
    property int wiped: 0

    // A field took focus, another kind or after a while: the keyboard starts
    // again at its first page.
    signal fieldChanged()
    // The word that ends at the cursor changed (rime-osk.py).
    signal wordTold(string word)

    function show() { root.dismissed = false; root.manual = true }
    function hide() { root.dismissed = true; root.manual = false }
    function toggle() { if (root.open) root.hide(); else root.show() }

    function type(s) { root._send("text " + JSON.stringify(s)) }
    function key(name, mods) { root._send("key " + name + (mods && mods.length ? " " + mods.join(" ") : "")) }
    function words(on) { root._send("words " + (on ? 1 : 0)) }
    function swap(was, now) { root._send("swap " + JSON.stringify([was, now])) }
    function wipe(nibbled) { root._send("wipe " + nibbled) }
    function unwipe(all) { root._send("unwipe " + (all ? "all" : 1)) }
    function _send(line) { if (_proc.running) _proc.write(line + "\n") }

    function _event(line) {
        const w = line.split(" ")
        if (w[0] === "ready") {
            root.ready = true
            if (w[1] !== "1") console.warn("rime-osk: no input-method protocol here; the keyboard only opens by hand")
        } else if (w[0] === "active") {
            const hint = Number(w[1]) || 0, purpose = Number(w[2]) || 0
            // From one field straight to another of its kind: the page stays, so
            // a PIN's digits do too. (Qt 6.12.1 leaves and enters for that.)
            const alike = _left.running && root.fieldActive && hint === root.hint && purpose === root.purposeId
            _left.stop()
            root.hint = hint
            root.purposeId = purpose
            root.fieldActive = true
            root.dismissed = false
            if (!alike) root.fieldChanged()
        } else if (w[0] === "word") {
            root.wordTold(JSON.parse(line.slice(5)))
        } else if (w[0] === "wiped") {
            root.wiped = Number(w[1]) || 0
        } else if (w[0] === "inactive") {
            _left.restart()
        } else if (w[0] === "unavailable") {
            root.fieldActive = false
            console.warn("rime-osk: another input method owns this seat; the keyboard only opens by hand")
        }
    }

    // Chromium leaves a field and enters it again at once when its kind changes,
    // and so does a finger going from one to the next. The keyboard stays for
    // it: closed and opened, the app would move under the next key.
    readonly property Timer _left: Timer {
        interval: 60
        onTriggered: { root.fieldActive = false; root.manual = false }
    }

    // Started again if it dies, a few times: a phone with no keyboard is a
    // phone nobody can type a password into.
    property int _tries: 0
    readonly property Process _proc: Process {
        running: true
        stdinEnabled: true
        command: ["python3", "-I", Quickshell.shellDir + "/src/scripts/rime-osk.py"]
        stdout: SplitParser { onRead: line => root._event(line) }
        stderr: SplitParser { onRead: line => console.warn(line) }
        onExited: code => {
            root.ready = false
            root.fieldActive = false
            root.wiped = 0
            root.manual = false
            if (root._tries < 5) root._again.start()
            else console.warn("rime-osk: exited " + code + " six times; the on-screen keyboard is off")
        }
    }
    readonly property Timer _again: Timer {
        interval: 500 * (root._tries + 1)
        onTriggered: { root._tries += 1; root._proc.running = true }
    }
    // Five minutes up counts as healthy again.
    readonly property Timer _healthy: Timer {
        interval: 300000
        running: root.ready
        onTriggered: root._tries = 0
    }
}
