import QtQuick
import "../"
import "../services"
import "gestures.js" as Gestures

// The navigation strip along the bottom edge: the pill (up: home, up and stop:
// the switcher, right and left: the apps before and after, held: the shade) and
// the keyboard's own button. The
// finger keeps its strip for the whole drag, wherever it goes.
Item {
    id: root

    readonly property ThemeSet theme: Phone.theme
    height: Phone.navHeight
    property bool faint: false
    property bool inApp: false
    // In an app of Rime's own every field asks for the keyboard itself.
    readonly property bool ours: (MobileState.current?.appId ?? "").startsWith("org.rimeos.")
    property color ink: Theme.textPrimary
    // Buttons instead (Settings). Over a film they would be in its way: there
    // the pill stays, and a tap on it brings them for a moment.
    readonly property bool buttons: SettingsService.navButtons && (!root.faint || peek.running)
    readonly property Item zone: root.buttons ? root : lip
    Timer { id: peek; interval: 4000 }
    onFaintChanged: peek.stop()

    Item { id: lip; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: Phone.lip }
    NavButtons { anchors.fill: parent; visible: root.buttons }
    MouseArea {
        anchors.fill: lip
        visible: SettingsService.navButtons && !root.buttons
        Accessible.role: Accessible.Button
        Accessible.name: "Show the buttons"
        Accessible.onPressAction: peek.restart()
        onClicked: peek.restart()
    }

    Rectangle {
        anchors.centerIn: lip
        visible: !root.buttons
        width: root.theme.px(124); height: root.theme.px(5); radius: height / 2
        color: root.ink
        opacity: area.pressed ? 1 : root.faint ? 0.3 : 0.75
    }

    MouseArea {
        id: area
        anchors.fill: parent
        visible: !SettingsService.navButtons
        preventStealing: true
        Accessible.role: Accessible.Button
        Accessible.name: "Home"
        Accessible.onPressAction: MobileState.goHome()

        property real x0: 0
        property real y0: 0
        // The finger stopped on its way up: letting go now is the switcher.
        property bool paused: false
        property bool told: false       // that was felt, once a finger
        TouchSpeed {
            id: finger
            onStopped: {
                area.paused = area.up > Gestures.LIFTED && MobileState.view !== "switcher"
                if (!area.paused) return
                if (!area.told && MobileState.recents.length > 0 && MobileState.sheet === "" && !MobileState.shadeOpen) { area.told = true; Haptics.play("click") }
                MobileState.navPaused()
            }
            onLifted: (vx, vy) => {
                MobileState.touching = false
                if (!MobileState.gesturing) return
                const upSpeed = -vy / Phone.height, sideSpeed = vx / Phone.width
                // An app on its way in is left as one that is there; it has no neighbours yet.
                const opening = MobileState.launching !== null
                const verdict = Gestures.navRelease(area.up, area.side, upSpeed, sideSpeed, opening ? "app" : MobileState.view,
                                                    opening ? 0 : MobileState.recents.length - 1 - MobileState.index,
                                                    opening ? 0 : MobileState.index, area.paused)
                // Lifted as it stopped, before that was noticed: it is felt all the same.
                if (verdict === "switcher" && !area.told && MobileState.view !== "switcher" && MobileState.recents.length > 0
                        && MobileState.sheet === "" && !MobileState.shadeOpen) Haptics.play("click")
                MobileState.navEnd(verdict, upSpeed, sideSpeed)
            }
        }
        // How far it has gone, in screens.
        property real up: 0
        property real side: 0
        // Held where it is: the shade, for a thumb that cannot reach the top.
        property bool held: false
        Timer {
            id: hold
            interval: Math.max(250, SettingsService.pillHoldMs) - sure.interval
            onTriggered: sure.start()
            function drop() { stop(); sure.stop() }
        }
        // After a slow frame the time is up before the finger's moves have been
        // read: they get their turn first, or a flick would be a hold.
        Timer {
            id: sure
            interval: 40
            onTriggered: {
                if (MobileState.gesturing || MobileState.sheet !== "" || MobileState.launching !== null) return
                area.held = true
                Haptics.play("click")
                MobileState.toggleShade()
            }
        }
        onPressed: m => {
            finger.mine = true
            x0 = m.x; y0 = m.y; up = 0; side = 0
            paused = false; told = false; held = false
            // The stage may be about to go, and this finger may be on it.
            MobileState.touching = true
            if (SettingsService.pillHoldMs > 0) { hold.drop(); hold.start() }
        }
        onPositionChanged: m => {
            if (held) return
            up = (y0 - m.y) / Phone.height
            side = (m.x - x0) / Phone.width
            // A tap on the strip is not the start of anything.
            if (!MobileState.gesturing && Math.max(Math.abs(y0 - m.y), Math.abs(m.x - x0)) > root.theme.px(6)) {
                hold.drop()
                MobileState.navBegin()
            }
            MobileState.navMove(up, side)
        }
        onReleased: hold.drop()
        onCanceled: { finger.mine = false; hold.drop(); MobileState.touching = false; if (MobileState.gesturing) MobileState.navEnd("stay") }
    }

    // Where nothing asked for a keyboard, it is one tap away; up, the same
    // place puts it away.
    TouchButton {
        visible: !SettingsService.navButtons && OskService.ready && !root.faint && (OskService.open || root.inApp && !root.ours)
        anchors { right: parent.right; rightMargin: root.theme.px(14); verticalCenter: parent.verticalCenter }
        width: Phone.touch; height: parent.height
        glyph: OskService.open ? "󰅀" : "󰌌"
        glyphSize: root.theme.fs(18); ink: root.ink
        name: OskService.open ? "Hide keyboard" : "Show keyboard"
        onTapped: OskService.toggle()
    }
}
