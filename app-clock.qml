import QtQuick
import Quickshell
import Quickshell.Io
import "./src"
import "./src/mobile"
import "./src/services"
import "./src/apps/clock"

// ─────────────────────────────────────────────────────────────────────────────
// app-clock.qml: the Clock app (alarms, timers, a stopwatch).
//
//     bin/rime-clock-app
//
// An ordinary window in a process of its own, on the phone and on a desktop, beside shell-mobile.qml because
// it draws with the same theme and the same touch controls. It must never touch
// MobileState, OskService or MobileIpc: those run the phone's shell. Alarms ring
// without it: rime-clock (rime-os) keeps them, and the shell shows what rings.
// ─────────────────────────────────────────────────────────────────────────────
ShellRoot {
    FloatingWindow {
        id: win
        // The phone reads the colour at the foot of the window again when this changes.
        title: app.editing === "" ? "Clock" : app.editing === "timer" ? "New timer" : app.alarm ? "Change alarm" : "New alarm"
        implicitWidth: Phone.desk ? Phone.theme.px(1120) : Phone.width; implicitHeight: Phone.desk ? Phone.theme.px(760) : Phone.height
        minimumSize: Phone.desk ? Qt.size(Phone.theme.px(400), Phone.theme.px(560)) : Qt.size(0, 0)
        color: Look.page
        onVisibleChanged: if (!visible) Qt.quit()
        ClockApp {
            id: app
            anchors.fill: parent
            focus: true
            // A phone's screen has one app. On a desktop a window is read while something else is being done.
            inFront: Phone.desk || Qt.application.state === Qt.ApplicationActive
        }
    }

    // For tests: where a thing with this name is, and what is being shown.
    IpcHandler {
        target: "clock"
        function status(): string {
            return JSON.stringify({ page: app.page, wide: app.wide, editing: app.editing, moving: app.moving, ticking: Time.secondsEnabled, available: ClockService.available,
                                    alarms: ClockService.alarms, timers: ClockService.timers, size: [win.width, win.height] })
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
