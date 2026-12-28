pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import "../"
import "../services"

// Something that rings lights the phone up: a notification that is critical and
// never expires, whoever sends it. The screen stays on while it is there, for 45
// seconds at most; then hypridle counts its usual time again.
Singleton {
    id: root
    property var ringing: null
    readonly property Connections _new: Connections {
        target: NotificationService
        function onNotificationAdded(n) {
            if (n.urgency !== NotificationUrgency.Critical || n.expireTimeout !== 0) return
            root.ringing = n
            IdleDimService.wake()
            _awake.running = true
        }
        function onListChanged() {
            if (root.ringing && NotificationService.list.indexOf(root.ringing) < 0) { root.ringing = null; _awake.running = false }
        }
    }
    readonly property Process _awake: Process {
        command: ["setpriv", "--pdeathsig", "TERM", "systemd-inhibit", "--what=idle", "--who=Rime Shell", "--why=Something is ringing",
                  "--mode=block", "setpriv", "--pdeathsig", "TERM", "sleep", "45"]
        onExited: root.ringing = null
    }
}
