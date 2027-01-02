import QtQuick
import Quickshell
import Quickshell.Io
import "./src"
import "./src/services"
import "./src/mobile"
import "./src/apps/computers"

// ─────────────────────────────────────────────────────────────────────────────
// app-computers.qml: Rime Computers, the phone's app for the computers it is
// paired with (their agents, what those ask, a terminal, a touchpad).
//
//     bin/rime-computers
//
// An ordinary window in a process of its own, beside shell-mobile.qml because
// it draws with the same theme and the same touch controls. It must never touch
// MobileState, OskService or MobileIpc: those run the phone's shell.
// Everything it knows comes from rime-computers-link (rime-os), which it starts.
// ─────────────────────────────────────────────────────────────────────────────
ShellRoot {
    // It asks for pairing codes.
    GuardLoader { id: guard }
    Component.onCompleted: guard.start()

    FloatingWindow {
        id: win
        title: "Computers"
        implicitWidth: Phone.width; implicitHeight: Phone.height
        color: PhoneLook.page
        onVisibleChanged: if (!visible) Qt.quit()

        ComputersApp {
            id: app
            anchors.fill: parent
            focus: true
            inFront: Qt.application.state === Qt.ApplicationActive
        }
    }

    IpcHandler {
        target: "computers"
        function status(): string { return JSON.stringify(app.status()) }
        function where(name: string): string { return JSON.stringify(app.where(name)) }
    }
}
