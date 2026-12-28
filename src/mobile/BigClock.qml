import QtQuick
import "../"
import "../services"

// The time, tall, the minutes in the accent as on the desktop. There is one of
// it: it stands across the lock, goes to half its size over the PIN pad, and from
// there to its corner on home. Between them it is only moved and scaled.
Item {
    id: root
    readonly property real u: Phone.theme.scale
    property real pin: 0        // 0 across the lock, 1 over the PIN pad
    property real home: 0       // 1 on home, wherever it was

    function mix(a, b, t) { return a + (b - a) * t }
    readonly property real lockSize: Math.min(1, 372 * root.u / Math.max(1, digits.width))
    readonly property real homeSize: 158 * root.u / Math.max(digits.width, 300 * root.u)
    readonly property real away: root.mix(root.lockSize, 0.5, root.pin)
    readonly property real size: root.mix(root.away, root.homeSize, root.home)
    x: root.mix((Phone.width - digits.width * root.away) / 2, 24 * root.u, root.home)
    y: root.mix(root.mix(112, 104, root.pin), 62, root.home) * root.u
    width: digits.width * root.size; height: digits.height * root.size

    TallDigits {
        id: digits
        text: Time.clock(false, false); height: 236 * root.u
        transformOrigin: Item.TopLeft; scale: root.size
    }
}
