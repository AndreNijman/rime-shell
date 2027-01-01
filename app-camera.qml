import QtQuick
import Quickshell
import Quickshell.Io
import "./src"
import "./src/mobile"
import "./src/apps/camera"

// ─────────────────────────────────────────────────────────────────────────────
// app-camera.qml: the Camera app.
//
//     bin/rime-camera-app
//
// An ordinary window in a process of its own. The cameras, the pictures and the
// films are the Rime.Camera plugin's (src/native/camera). The volume keys come
// from the shell, which owns them: `rime-camera-app ipc call camera press`.
// ─────────────────────────────────────────────────────────────────────────────
ShellRoot {
    Component.onCompleted: PhoneLook.always = true
    FloatingWindow {
        id: win
        title: "Camera"
        implicitWidth: Phone.desk ? Phone.theme.px(480) : Phone.width; implicitHeight: Phone.desk ? Phone.theme.px(900) : Phone.height
        minimumSize: Phone.desk ? Qt.size(Phone.theme.px(400), Phone.theme.px(700)) : Qt.size(0, 0)
        color: PhoneLook.page
        onVisibleChanged: if (!visible) Qt.quit()
        CameraApp {
            id: app
            anchors.fill: parent
            focus: true
            inFront: Phone.desk ? win.visible : Qt.application.state === Qt.ApplicationActive
        }
    }

    Timer { id: again; interval: 400 }
    IpcHandler {
        target: "camera"
        // The shutter, by a key. One that is held repeats, and is still one press.
        function press(): void { if (!again.running) app.press(); again.restart() }
        // Looks from a .cube, a folder of them or a .zip, as when one is opened from Files.
        function looks(file: string): void { app.camera.addLooks(file) }
        // For tests: what is going on, and where a thing with this name is.
        function status(): string {
            const c = app.camera
            return JSON.stringify({ moving: app.moving, glow: app.lamp.glow, ready: c.ready, error: c.error, active: c.active, mode: c.mode, front: c.front, zoom: c.zoom, aspect: c.aspect, filmAspect: c.filmAspect, raw: c.raw, format: c.format, formats: c.formats, look: c.look, looks: c.looks.length, adding: c.adding, strength: c.strength, ev: c.ev,
                                    shutter: c.shutter, iso: c.iso, kelvin: c.kelvin, distance: c.distance, locked: c.locked, now: c.now, progress: c.progress, developing: c.developing, filming: c.filming, filmed: c.filmed,
                                    late: c.late, mic: c.mic, mics: c.mics, level: c.level, tray: app.tray, count: app.count, options: app.options.about, viewer: app.viewer.open, folder: c.folder, frames: app.finder.view.frames(), size: [win.width, win.height] })
        }
        // Since it was last asked, in ms: how late the picture is, the longest wait for one, the last look, the small pictures.
        // And whether the graphics driver refused to draw any of it.
        function times(): string { return JSON.stringify(Object.assign(app.finder.view.times(), { tiles: app.camera.tilesTook() })) }
        // As a tap on it does.
        function go(mode: string): void { app.go(mode) }
        function look(id: string): void { app.camera.look = id }
        function where(name: string): string {
            const find = o => {
                if (!o.visible) return null
                if (o.Accessible && o.Accessible.name === name && o.width > 0) return o
                for (let i = o.children.length - 1; i >= 0; i--) { const f = find(o.children[i]); if (f) return f }
                return null
            }
            const o = find(app)
            if (!o) return "null"
            const p = o.mapToItem(app, o.width / 2, o.height / 2)
            return JSON.stringify({ x: p.x, y: p.y, on: p.x > 0 && p.y > 0 && p.x < app.width && p.y < app.height })
        }
    }
}
