import QtQuick
import "../"
import "../services"

// The time, tall and white. There is one of it: it stands across the lock, goes to
// a little over half its size over the PIN pad, and rises a little on home.
// Between them it is only moved and scaled.
Item {
    id: root
    readonly property real u: Phone.theme.scale
    property real pin: 0        // 0 across the lock, 1 over the PIN pad
    property real home: 0       // 1 on home

    function mix(a, b, t) { return a + (b - a) * t }
    readonly property real lockSize: Math.min(1, 353 * root.u / Math.max(1, digits.width))
    readonly property real homeSize: Math.min(0.6, 205 * root.u / Math.max(1, digits.width))
    readonly property real size: root.mix(root.lockSize, root.homeSize, root.pin)
    x: root.mix((Phone.width - digits.width * root.lockSize) / 2, 34 * root.u, root.pin)
    y: root.mix(root.mix(112, 88, root.pin), 72, root.home) * root.u
    width: digits.width * root.size; height: digits.height * root.size

    TallDigits {
        id: digits
        text: Time.clock(false, false); height: 236 * root.u
        ink: PhoneLook.overPicture
        transformOrigin: Item.TopLeft; scale: root.size
    }
}
