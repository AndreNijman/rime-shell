import Quickshell
import QtQuick
import "./src"
import "./src/theme"
import "./src/services"

// One login, as far as the look goes: what the bar is built from, what it is
// once the whole file is read, the background colour, and one choice (LOOK_DO) made then.
// Run via tests/run-look-default-test.sh.
ShellRoot {
    id: t
    property string first: ""
    readonly property color background: Theme.background   // here, so the palette is read from the start
    Component.onCompleted: t.first = SettingsService.barStyle
    Timer {
        interval: 50; repeat: true; running: true
        onTriggered: {
            if (!SettingsService._loaded) return
            running = false
            console.warn("RESULT " + t.first + " " + SettingsService.barStyle + " " + SettingsService.cornerRadius + " " + SettingsService.lockStyle)
            const act = Quickshell.env("LOOK_DO") || ""
            if (act === "reset") SettingsService.resetAll()
            else if (act.startsWith("lock:")) SettingsService.set("lockStyle", act.slice(5))
            else if (act !== "") SettingsService.set("barStyle", act)
            leave.start()
        }
    }
    Timer { id: leave; interval: 900; onTriggered: { console.warn("BACKGROUND " + t.background); Qt.exit(0) } }   // past the save's 350 ms
}
