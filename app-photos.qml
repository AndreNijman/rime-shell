import QtQuick
import Quickshell
import Quickshell.Io
import "./src"
import "./src/mobile"
import "./src/apps/photos"

// ─────────────────────────────────────────────────────────────────────────────
// app-photos.qml: the Photos app.
//
//     bin/rime-photos
//
// An ordinary window in a process of its own. Finding the pictures and making
// the small ones is the Rime.Photos plugin's (src/native/photos), and all that
// has to do with Google is bin/rime-photos-backup's.
// ─────────────────────────────────────────────────────────────────────────────
ShellRoot {
    Component.onCompleted: PhoneLook.always = true
    FloatingWindow {
        id: win
        title: "Photos"
        implicitWidth: Phone.desk ? Phone.theme.px(480) : Phone.width; implicitHeight: Phone.desk ? Phone.theme.px(900) : Phone.height
        minimumSize: Phone.desk ? Qt.size(Phone.theme.px(400), Phone.theme.px(700)) : Qt.size(0, 0)
        color: PhoneLook.page
        PhotosApp {
            id: app
            anchors.fill: parent
            focus: true
            inFront: Phone.desk ? win.visible : Qt.application.state === Qt.ApplicationActive
        }
    }

    IpcHandler {
        target: "photos"
        // A picture, as when one is opened from Files.
        function open(file: string): void { app.open(file) }
        // For tests: what is going on, and where a thing with this name is.
        function status(): string { return JSON.stringify(Object.assign(app.status(), { size: [win.width, win.height] })) }
        function where(name: string): string {
            // The last that is on the screen: what is over the pages comes after them.
            const find = o => {
                if (!o.visible || o.opacity === 0) return null
                if (o.Accessible && o.Accessible.name === name && o.width > 0) { const p = o.mapToItem(app, o.width / 2, o.height / 2); if (p.x > 0 && p.y > 0 && p.x < app.width && p.y < app.height) return o }
                for (let i = o.children.length - 1; i >= 0; i--) { const f = find(o.children[i]); if (f) return f }
                return null
            }
            const o = find(app)
            if (!o) return "null"
            const p = o.mapToItem(app, o.width / 2, o.height / 2)
            return JSON.stringify({ x: p.x, y: p.y, on: o.enabled })
        }
    }
}
