import QtQuick
import "../"
import "gestures.js" as Gestures

// The navigation strip along the bottom edge: the pill (up: home, up and stop:
// the switcher, right: the app before) and the keyboard's own button. The
// finger keeps its strip for the whole drag, wherever it goes.
Item {
    id: root

    readonly property ThemeSet theme: Phone.theme
    height: Phone.navHeight

    Rectangle {
        anchors.centerIn: parent
        width: root.theme.px(124); height: root.theme.px(5); radius: height / 2
        color: Theme.textPrimary
        opacity: area.pressed ? 1 : 0.75
    }

    MouseArea {
        id: area
        anchors.fill: parent
        preventStealing: true
        Accessible.role: Accessible.Button
        Accessible.name: "Home"
        Accessible.onPressAction: MobileState.goHome()

        // Where the finger was over the last 90 ms, for its speed at the end.
        property var trail: []
        property real x0: 0
        property real y0: 0
        function speeds(now) {
            const t = trail.filter(p => now - p.t < 90)
            if (t.length < 2) return { up: 0, side: 0 }
            const a = t[0], b = t[t.length - 1], dt = Math.max(1, b.t - a.t) / 1000
            return { up: (a.y - b.y) / dt / Phone.height, side: (b.x - a.x) / dt / Phone.width }
        }
        onPressed: m => {
            x0 = m.x; y0 = m.y
            trail = [{ t: Date.now(), x: m.x, y: m.y }]
        }
        onPositionChanged: m => {
            const now = Date.now()
            trail = trail.filter(p => now - p.t < 200).concat([{ t: now, x: m.x, y: m.y }])
            const up = (y0 - m.y) / Phone.height, side = (m.x - x0) / Phone.width
            // A tap on the strip is not the start of anything.
            if (!MobileState.gesturing && Math.max(Math.abs(y0 - m.y), Math.abs(m.x - x0)) > root.theme.px(6))
                MobileState.navBegin()
            MobileState.navMove(up, side)
        }
        onReleased: m => {
            if (!MobileState.gesturing) return
            const v = speeds(Date.now())
            MobileState.navEnd(Gestures.navRelease((y0 - m.y) / Phone.height, (m.x - x0) / Phone.width, v.up, v.side,
                                                   MobileState.view, MobileState.recents.length - 1))
        }
        onCanceled: if (MobileState.gesturing) MobileState.navEnd("stay")
    }

    // Where nothing asked for a keyboard, it is one tap away; up, the same
    // place puts it away.
    TouchButton {
        visible: OskService.ready
        anchors { right: parent.right; rightMargin: root.theme.px(14); verticalCenter: parent.verticalCenter }
        width: Phone.touch; height: parent.height
        glyph: OskService.open ? "󰅀" : "󰌌"
        glyphSize: root.theme.fs(18)
        name: OskService.open ? "Hide keyboard" : "Show keyboard"
        onTapped: OskService.toggle()
    }
}
