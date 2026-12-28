import QtQuick
import Quickshell
import Quickshell.Io
import "./src"
import "./src/mobile"
import "./src/apps/health"

// ─────────────────────────────────────────────────────────────────────────────
// app-health.qml: the phone's Health app (what a watch measured, by day).
//
//     bin/rime-health-app
//
// An ordinary window in a process of its own, beside shell-mobile.qml because
// it draws with the same theme and the same touch controls. It must never touch
// MobileState, OskService or MobileIpc: those run the phone's shell.
// ─────────────────────────────────────────────────────────────────────────────
ShellRoot {
    FloatingWindow {
        id: win
        title: "Health"
        implicitWidth: Phone.width; implicitHeight: Phone.height
        color: Theme.background
        HealthApp {
            id: app
            anchors.fill: parent
            focus: true
            inFront: Qt.application.state === Qt.ApplicationActive
        }
    }

    // For tests: where a thing with this name is, and what is being shown.
    IpcHandler {
        target: "health"
        function status(): string {
            return JSON.stringify({ day: app.day?.day ?? "", days: app.days.length, nothing: app.nothing, nights: app.nights.length, size: [win.width, win.height] })
        }
        function where(name: string): string {
            const find = o => {
                if (!o.visible) return null
                if (o.Accessible && o.Accessible.name === name && o.width > 0) return o
                for (const c of o.children) { const f = find(c); if (f) return f }
                return null
            }
            const o = find(app)
            if (!o) return "null"
            const p = o.mapToItem(app, o.width / 2, o.height / 2)
            return JSON.stringify([p.x, p.y])
        }
    }
}
