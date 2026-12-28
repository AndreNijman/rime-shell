pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// ─────────────────────────────────────────────────────────────
// ClockService: the phone's alarms and timers
//
// A client of rime-clock's socket (rime-os docs/nixos/clock.md): one JSON object
// per line each way. rime-clock keeps the list, rings, and wakes the phone, with
// or without this. Times are Unix milliseconds.
// ─────────────────────────────────────────────────────────────
QtObject {
    id: root

    // rime-clock is running here. Without it both lists are empty.
    property bool available: false
    property var alarms: []         // by time of day: { id, hour, minute, days, label, next, snoozed }
    property var timers: []         // oldest first: { id, length, label, next, left }
    property var ringing: []        // the items ringing now

    signal refused(string why)

    // Without an id it is a new one. An alarm that was changed is on afterwards.
    function setAlarm(id, hour, minute, days, label) { root._send({ t: "alarm", id: id, hour: hour, minute: minute, days: days, label: label }) }
    function startTimer(length, label) { root._send({ t: "timer", length: length, label: label }) }
    // An alarm on or off; a timer running or paused.
    function setOn(id, on)  { root._send({ t: "on", id: id, on: on }) }
    function remove(id)     { root._send({ t: "remove", id: id }) }
    // Everything that is ringing, here and on the watch.
    function stop()         { root._send({ t: "stop" }) }
    function snooze()       { root._send({ t: "snooze" }) }

    function _send(m) {
        if (!root.available) { root.refused("The alarm service isn't running"); return }
        root._sock.write(JSON.stringify(m) + "\n")
        root._sock.flush()
    }

    function _onLine(line) {
        let m
        try { m = JSON.parse(line) } catch (e) { console.warn("ClockService: not JSON:", line); return }
        if (m.t === "refused") { root.refused(m.why); return }
        if (m.t !== "clock") return
        const here = m.items.filter(i => !i.gone)
        root.alarms = here.filter(i => i.kind === "alarm").sort((a, b) => a.hour - b.hour || a.minute - b.minute || (a.id < b.id ? -1 : 1))
        root.timers = here.filter(i => i.kind === "timer").sort((a, b) => a.id < b.id ? -1 : 1)
        root.ringing = here.filter(i => m.ringing.includes(i.id))
    }

    function _gone() {
        root.available = false
        root.alarms = root.timers = root.ringing = []
        // A machine without rime-clock is left alone after half a minute.
        if (root._tries < 6) root._again.restart()
    }

    property int _tries: 0

    property Socket _sock: Socket {
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/rime-clock.sock"
        connected: true
        parser: SplitParser { onRead: line => root._onLine(line) }
        onConnectionStateChanged: {
            if (connected) { root._tries = 0; root.available = true }
            else root._gone()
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
