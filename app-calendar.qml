import QtQuick
import Quickshell
import Quickshell.Io
import "./src"
import "./src/mobile"
import "./src/services"
import "./src/apps/calendar"

// ─────────────────────────────────────────────────────────────────────────────
// app-calendar.qml: Rime Calendar, for the phone.
//
//     bin/rime-calendar-app
//
// An ordinary window in a process of its own, beside shell-mobile.qml because
// it draws with the same theme and the same touch controls. It must never touch
// MobileState, OskService or MobileIpc: those run the phone's shell. The
// calendars and their reminders are rime-calendar's (rime-os); this can be
// closed.
// ─────────────────────────────────────────────────────────────────────────────
ShellRoot {
    // Its account page takes passwords.
    GuardLoader { id: guard }
    Component.onCompleted: guard.start()
    FloatingWindow {
        id: win
        title: "Calendar"
        implicitWidth: Phone.width; implicitHeight: Phone.height
        color: PhoneLook.page
        onVisibleChanged: if (!visible) Qt.quit()
        CalendarApp {
            id: app
            anchors.fill: parent
            focus: true
            inFront: Qt.application.state === Qt.ApplicationActive
        }
    }

    // For tests: where a thing with this name is, and what is being shown.
    IpcHandler {
        target: "calendar"
        function status(): string { return JSON.stringify(app.status()) }
        function where(name: string): string { return JSON.stringify(app.where(name)) }
    }
}
