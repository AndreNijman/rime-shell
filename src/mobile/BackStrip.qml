import QtQuick
import "../"
import "gestures.js" as Gestures

// One side edge. A finger that comes in from it goes back; turned round before
// it is lifted, it does not. The arrow says which of the two it would be, unless
// the page itself comes with the finger (BackPull).
Item {
    id: root

    property bool atLeft: true
    readonly property ThemeSet theme: Phone.theme
    readonly property alias zone: area
    readonly property real pulled: area.pressed ? Math.max(0, area.inward) : 0
    readonly property bool armed: Gestures.backRelease(root.pulled / root.theme.px(1), 0)
    // Read before any finger comes: this is what starts BackPull listening.
    readonly property bool followed: BackPull.following
    // Once a finger, however it wavers there.
    property bool told: false
    onArmedChanged: if (root.armed && !root.told) { root.told = true; Haptics.play("click") }
    width: Phone.backReach

    MouseArea {
        id: area
        width: Phone.backZone; height: parent.height
        anchors.left: root.atLeft ? parent.left : undefined
        anchors.right: root.atLeft ? undefined : parent.right
        preventStealing: true
        Accessible.role: Accessible.Button
        Accessible.name: "Back"
        Accessible.onPressAction: MobileState.back()

        property real x0: 0
        property real inward: 0
        TouchSpeed {
            id: finger
            onLifted: vx => {
                const speed = vx * (root.atLeft ? 1 : -1) / Phone.width
                const go = Gestures.backRelease(area.inward / root.theme.px(1), speed)
                area.inward = 0
                if (!BackPull.end(go, speed) && go) MobileState.back()
            }
        }
        onPressed: m => { finger.mine = true; root.told = false; x0 = m.x; arrow.at = m.y; inward = 0; BackPull.begin() }
        onPositionChanged: m => { inward = (m.x - x0) * (root.atLeft ? 1 : -1); BackPull.at(inward / Phone.width) }
        onCanceled: { finger.mine = false; inward = 0; BackPull.end(false, 0) }
    }

    Rectangle {
        id: arrow
        property real at: 0
        readonly property real out: Math.min(1, root.pulled / root.theme.px(56))
        visible: root.pulled > root.theme.px(4) && !root.followed
        width: root.theme.px(44); height: width; radius: width / 2
        y: Math.max(0, Math.min(root.height - height, at - height / 2))
        x: root.atLeft ? out * (width + root.theme.px(8)) - width : root.width - out * (width + root.theme.px(8))
        color: root.armed ? PhoneLook.lit : PhoneLook.raised
        Text {
            anchors.centerIn: parent
            text: root.atLeft ? "󰅁" : "󰅂"; color: root.armed ? PhoneLook.litInk : PhoneLook.ink
            font.family: Theme.fontIcon; font.pixelSize: root.theme.fs(24)
        }
    }
}
