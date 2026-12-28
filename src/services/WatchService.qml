pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// ─────────────────────────────────────────────────────────────
// WatchService — the watch joined to this phone by Rime Watch
//
// A client of rime-watch's socket (rime-os docs/nixos/watch.md): one JSON object
// per line each way. Several programs may be on it at once, so a settings app
// can use this too. It only reports and asks; src/mobile/WatchNotes.qml, which
// only the shell loads, is what sends notifications to the watch.
// ─────────────────────────────────────────────────────────────
QtObject {
    id: root

    // rime-watch is running here. Without it everything below stays false.
    property bool available: false

    property bool paired:    false
    property bool connected: false
    property string name:    ""
    property int  battery:   -1            // percent, -1 while not known
    property bool charging:  false
    // What goes to the watch: notifications, calls, and what is playing.
    property bool notify:    true
    property bool calls:     true
    property bool media:     true
    property bool finding:   false         // the watch is ringing
    property bool ringing:   false         // the watch is making the phone ring

    // Rime's own faces for it: [{ id, name }], empty from a watch that takes
    // none. It holds one at a time. When `faceShown` is false the wearer has to
    // choose it on the watch; an app may only do that once.
    property var    faces:        []
    property string face:         ""
    property bool   faceShown:    false
    property bool   faceFailed:   false
    property bool   faceChanging: false
    // The watch's settings that it lets Rime change: [{ name, value, min, max }].
    property var settings: []

    // Pairing: "" | "searching" | "confirm" | "done" | "failed". In "confirm"
    // both screens show pairingCode, and confirm() says whether they match.
    property string pairing:      ""
    property string pairingCode:  ""
    property string pairingError: ""

    signal joined()                        // connected to rime-watch
    signal message(var m)                  // every message, status included

    function find(on)      { root.send({ t: "find", on: on }) }
    function setNotify(on) { root.send({ t: "notify", on: on }) }
    function setCalls(on)  { root.send({ t: "calls", on: on }) }
    function setMedia(on)  { root.send({ t: "media", on: on }) }
    function setFace(id)   { root.send({ t: "face", id: id }) }
    function setSetting(name, value) { root.send({ t: "set", name: name, value: Math.round(value) }) }
    function setting(name) { return root.settings.find(s => s.name === name) ?? null }
    function stopRinging() { root.send({ t: "quiet" }) }
    function pair()        { root.send({ t: "pair" }) }
    function confirm(ok)   { root.send({ t: "confirm", ok: ok }) }
    function forget()      { root.send({ t: "forget" }) }

    function send(m) {
        if (!root.available) return
        root._sock.write(JSON.stringify(m) + "\n")
        root._sock.flush()
    }

    function _onLine(line) {
        let m
        try { m = JSON.parse(line) } catch (e) { console.warn("WatchService: not JSON:", line); return }
        if (m.t === "status") {
            root.paired    = m.paired
            root.connected = m.connected
            root.name      = m.name
            root.battery   = m.battery ?? -1
            root.charging  = m.charging
            root.notify    = m.notify
            root.calls     = m.calls
            root.media     = m.media
            root.finding   = m.finding
            root.ringing   = m.ringing
            root._watchSays(m.faces ?? null, m.changing ?? false, m.settings ?? [])
        } else if (m.t === "pairing") {
            root.pairingCode  = m.code ?? ""
            root.pairingError = m.why ?? ""
            root.pairing      = m.state
        }
        root.message(m)
    }

    // A list that has not changed keeps its rows, and a finger on one of them.
    function _watchSays(f, changing, settings) {
        const list = f ? f.list : []
        if (JSON.stringify(list) !== JSON.stringify(root.faces)) root.faces = list
        root.face         = f && f.current ? f.current : ""
        root.faceShown    = f !== null && f.shown
        root.faceFailed   = f !== null && f.failed
        root.faceChanging = changing
        if (JSON.stringify(settings) !== JSON.stringify(root.settings)) root.settings = settings
    }

    function _gone() {
        root.available = false
        root.paired = root.connected = root.charging = root.finding = root.ringing = false
        root.battery = -1
        root._watchSays(null, false, [])
        root.pairing = root.pairingCode = root.pairingError = ""
        // A machine without rime-watch is left alone after half a minute.
        if (root._tries < 6) root._again.restart()
    }

    property int _tries: 0

    property Socket _sock: Socket {
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/rime-watch.sock"
        connected: true
        parser: SplitParser { onRead: line => root._onLine(line) }
        onConnectionStateChanged: {
            if (connected) {
                root._tries = 0
                root.available = true
                root.joined()
            } else {
                root._gone()
            }
        }
        onError: root._gone()
    }

    property Timer _again: Timer {
        interval: 500 * Math.pow(2, root._tries)
        onTriggered: {
            root._tries++
            root._sock.connected = false
            root._sock.connected = true
        }
    }
}
