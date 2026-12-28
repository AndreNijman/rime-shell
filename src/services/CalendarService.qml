pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// ─────────────────────────────────────────────────────────────
// CalendarService: the phone's calendars
//
// A client of rime-calendar's socket (rime-os docs/nixos/calendar.md): one JSON
// object per line each way. rime-calendar keeps and syncs the calendars and
// gives the reminders, with or without this. Times are Unix milliseconds; the
// end of a day is the midnight after it.
//
// An event: { id, calendar, title, place, start, end, allDay, answer, cancelled }
// ─────────────────────────────────────────────────────────────
QtObject {
    id: root

    property bool available: false
    property var calendars: []      // { id, name, shown, kind, account, accountName, trouble, writable, removable }
    property var accounts: []       // { id, name, trouble }
    property string preferred: ""   // where a new event goes
    property var soon: []           // the next eight days, for a card: they come by themselves
    property var events: []         // between `from` and `to`, for whoever asked with watch()
    property real from: 0
    property real to: 0

    // The app is to show this event, or what a file holds.
    signal opened(string id, var offer)

    // Events between two times, now and whenever they change.
    function watch(start, end) {
        if (root._range && root._range[0] === start && root._range[1] === end) return
        root._range = [start, end]
        if (root.available) root._send({ t: "watch", start: start, end: end })
    }
    // This is the app, which `opened` is for.
    function isApp() { root._app = true; if (root.available) root._send({ t: "app" }) }
    // `done(ok, answer)`; when it is not ok, answer.why says so in words.
    function ask(what, m, done) {
        if (!root.available) { if (done) done(false, { why: "The calendar service isn't running" }); return }
        const n = ++root._n
        if (done) root._asked[n] = done
        root._send(Object.assign({ t: what, n: n }, m || {}))
    }
    // Where it stopped, or gave up on it.
    function start() {
        Quickshell.execDetached(["systemctl", "--user", "restart", "rime-calendar.socket", "rime-calendar.service"])
        root._tries = 1
        root._again.restart()
    }
    function calendar(id) { return root.calendars.find(c => c.id === id) || null }

    function _send(m) { if (m.n === undefined) m.n = ++root._n; root._sock.write(JSON.stringify(m) + "\n"); root._sock.flush() }
    function _onLine(line) {
        let m
        try { m = JSON.parse(line) } catch (e) { console.warn("CalendarService: not JSON:", line); return }
        if (m.t === "answer") {
            const done = root._asked[m.n]
            delete root._asked[m.n]
            if (done) done(m.ok, m)
        } else if (m.t === "calendars") { root.calendars = m.calendars; root.accounts = m.accounts; root.preferred = m["default"] }
        else if (m.t === "soon") root.soon = m.events
        else if (m.t === "events") { root.from = m.start; root.to = m.end; root.events = m.events }
        else if (m.t === "open") root.opened(m.id, m.offer)
    }
    function _came() {
        root._tries = 0
        root.available = true
        if (root._app) root._send({ t: "app" })
        if (root._range) root._send({ t: "watch", start: root._range[0], end: root._range[1] })
    }
    function _gone() {
        root.available = false
        const asked = root._asked
        root._asked = ({})
        for (const n in asked) asked[n](false, { why: "The calendar service stopped" })
        // A machine without rime-calendar is left alone after half a minute.
        if (root._tries < 6) root._again.restart()
    }

    property var _range: null
    property bool _app: false
    property int _n: 0
    property var _asked: ({})
    property int _tries: 0

    property Socket _sock: Socket {
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/rime-calendar.sock"
        connected: true
        parser: SplitParser { onRead: line => root._onLine(line) }
        onConnectionStateChanged: if (connected) root._came(); else root._gone()
        onError: root._gone()
    }
    property Timer _again: Timer {
        interval: 500 * Math.pow(2, root._tries)
        onTriggered: { root._tries++; root._sock.connected = false; root._sock.connected = true }
    }
}
