import QtQuick
import Quickshell
import Quickshell.Io
import "./src"
import "./src/mobile"
import "./src/apps/store"

// ─────────────────────────────────────────────────────────────────────────────
// app-store.qml: Rime Apps, where the phone's apps come from.
//
//     bin/rime-apps
//
// An ordinary window in a process of its own, beside shell-mobile.qml because
// it draws with the same theme and the same touch controls. It must never touch
// MobileState, OskService or MobileIpc: those run the phone's shell.
// Everything it knows comes from rime-apps-helper (rime-os), which it starts.
// ─────────────────────────────────────────────────────────────────────────────
ShellRoot {
    FloatingWindow {
        id: win
        title: "Apps"
        implicitWidth: Phone.width; implicitHeight: Phone.height
        color: PhoneLook.page
        onVisibleChanged: if (!visible) Qt.quit()

        StoreApp {
            id: app
            anchors.fill: parent
            focus: true
            inFront: Qt.application.state === Qt.ApplicationActive
            Component.onCompleted: {
                const what = (Quickshell.env("RIME_APPS_OPEN") || "").split(" ")
                if (what[0] === "search") app.search(what.slice(1).join(" "))
                else if (what[0] === "file") app.file(what.slice(1).join(" "))
                else if (what.length === 2) app.show(what[0], what[1])
            }
        }
    }

    IpcHandler {
        target: "store"
        function status(): string { return JSON.stringify(app.status()) }
        function where(name: string): string { return JSON.stringify(app.where(name)) }
        function openApp(kind: string, id: string): void { app.show(kind, id) }
        function openFile(path: string): void { app.file(path) }
        function search(text: string): void { app.search(text) }
    }
}
