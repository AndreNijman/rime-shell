pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import "../"
import "../services"

// The shell's half of the watch (WatchService): the phone's notifications go to
// it and what is done with them there comes back, Do Not Disturb is one switch
// for both, and a phone the watch is looking for says so on its screen.
QtObject {
    id: root

    // Notification ids start again with the shell, and an answer can arrive
    // from a watch that last saw the phone before that.
    readonly property string _run: Date.now().toString(36)
    readonly property string _ringKey: "rime-watch-ring"
    // key -> notification, for what the watch has been told of.
    property var _told: ({})

    function _key(n) { return root._run + "-" + n.id }

    function _note(n) {
        const actions = []
        if (n.hasInlineReply)
            actions.push({ id: "inline-reply", label: n.inlineReplyPlaceholder || "Reply", reply: true })
        for (const a of n.actions)
            actions.push({ id: a.identifier, label: a.text, reply: false })
        return {
            key: root._key(n), app: n.appName, title: n.summary, text: n.body,
            time: NotificationService.arrivedAt(n),
            urgent: n.urgency === NotificationUrgency.Critical,
            silent: n.urgency === NotificationUrgency.Low,
            actions: actions,
        }
    }

    // Not for the watch: "your watch is looking for this phone", and an alarm,
    // which the watch rings for itself (rime-clock).
    function _mine(n) { return n.hints && (n.hints["x-rime-key"] === root._ringKey || n.hints["x-rime-local"] === true) }

    function _follow(n) {
        const key = root._key(n)
        // A replaced notification changes in place, one property at a time.
        const again = () => Qt.callLater(root._resend, key)
        n.summaryChanged.connect(again)
        n.bodyChanged.connect(again)
        n.actionsChanged.connect(again)
        n.urgencyChanged.connect(again)
    }

    function _resend(key) {
        const n = root._told[key]
        if (n) WatchService.send(Object.assign({ t: "note" }, root._note(n)))
    }

    function _sync() {
        const now = {}
        for (const n of NotificationService.list) if (!root._mine(n)) now[root._key(n)] = n
        const before = root._told
        root._told = now
        for (const key in before) if (!now[key]) WatchService.send({ t: "gone", key: key })
        for (const key in now) if (!before[key]) { root._follow(now[key]); root._resend(key) }
    }

    property Connections _list: Connections {
        target: NotificationService
        function onListChanged() { root._sync() }
    }

    property Connections _state: Connections {
        target: ShellState
        function onDndChanged() { WatchService.send({ t: "dnd", on: ShellState.dnd }) }
    }

    property Connections _watch: Connections {
        target: WatchService
        function onJoined() { root._hello() }
        function onMessage(m) {
            if (m.t === "dnd") {
                ShellState.dnd = m.on
                return
            }
            const n = root._told[m.key]
            if (!n) return
            if (m.t === "dismiss") {
                n.dismiss()
            } else if (m.t === "act") {
                if (m.action === "inline-reply") {
                    if (n.hasInlineReply) n.sendInlineReply(m.text)
                } else {
                    for (const a of n.actions) if (a.identifier === m.action) { a.invoke(); break }
                }
            }
        }
        function onRingingChanged() {
            if (WatchService.ringing) root._ring.running = true
            else NotificationService.retract(root._ringKey)
        }
    }

    function _hello() {
        WatchService.send({ t: "dnd", on: ShellState.dnd })
        WatchService.send({ t: "notes", list: Object.values(root._told).map(root._note) })
    }

    // Stays until it is answered: tapping Stop or throwing the card away both
    // mean the phone has been found.
    property Process _ring: Process {
        command: ["notify-send", "-a", "Watch", "-u", "critical", "-h", "string:x-rime-key:" + root._ringKey,
                  "-A", "stop=Stop", "Your watch is looking for this phone"]
        onExited: code => { if (code === 0 && WatchService.ringing) WatchService.stopRinging() }
    }

    Component.onCompleted: {
        root._sync()
        if (WatchService.available) root._hello()
    }
}
