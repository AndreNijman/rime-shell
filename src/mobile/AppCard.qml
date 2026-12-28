import QtQuick
import QtQuick.Window
import "../"

// An app as a card, anywhere between its icon and the whole screen: a square of
// the icon's own ground at first, the screen's shape by 60% of the way. With a
// picture (`shot`) that is what it shows, and its icon only near its icon's size.
Item {
    id: root

    readonly property ThemeSet theme: Phone.theme
    property var entry: null
    property string fallback: ""
    property string shot: ""
    property bool docked: false         // its icon is in the dock, which gives it no ground
    property bool flat: true            // not square however small
    property real full: 1               // 0 its icon, 1 the screen (MobileState.full)
    property real wide: Phone.width
    property color head: PhoneLook.page
    property color foot: PhoneLook.page
    readonly property bool pictured: root.shot !== "" && picture.status === Image.Ready

    function up(from, to) { return Math.max(0, Math.min(1, (root.full - from) / (to - from))) }
    function mix(a, b, t) { return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1) }
    readonly property color ground: root.mix(root.docked ? PhoneLook.nav : PhoneLook.iconGround, PhoneLook.page, root.up(0, 0.25))
    readonly property real corner: root.theme.scale * (18.6 + 19.4 * root.up(0, 0.5) + 8 * root.up(0.9, 1))

    width: root.wide
    height: root.wide * (root.flat ? Phone.height / Phone.width : 1 + (Phone.height / Phone.width - 1) * root.up(0, 0.6))

    Image { id: picture; source: root.shot; visible: Phone.painted && root.shot !== "" && root.up(0.05, 0.28) === 1; z: 1
            y: Phone.statusHeight * root.wide / Phone.width; width: root.wide; height: implicitHeight * width / Math.max(1, implicitWidth) }
    Rectangle {
        anchors.fill: parent
        visible: !shaded.visible
        radius: root.corner; color: root.ground
    }
    ShaderEffect {
        id: shaded
        anchors.fill: parent
        visible: root.pictured && !Phone.painted
        fragmentShader: "appcard.frag.qsb"
        property real corner: root.corner
        property real edge: 0.5 / Screen.devicePixelRatio
        property real zoom: Phone.width / root.wide
        property real seen: root.up(0.055, 0.28)
        property size extent: Qt.size(width, height)
        // One without the keyboard under it is shorter, and starts at the top. One
        // from before the screen was turned fills it, cut at the sides.
        property size shotSize: {
            const w = Math.max(1, picture.implicitWidth), h = Math.max(1, picture.implicitHeight)
            const wide = w > h && Phone.height > Phone.width ? Phone.height * w / h : Phone.width
            return Qt.size(wide, wide * h / w)
        }
        property point shotAt: Qt.point((Phone.width - shotSize.width) / 2, Phone.statusHeight)
        property color ground: root.ground
        property color head: root.head
        property color foot: root.foot
        property var shot: picture
    }
    // Read once at its largest, and only scaled: a new size is a new picture.
    AppIcon {
        z: 2
        visible: opacity > 0
        opacity: root.pictured ? 1 - root.up(0.055, 0.28) : 1
        anchors.centerIn: parent
        width: root.theme.px(104); height: width; scale: Math.min(width, root.wide) / width
        bare: true; entry: root.entry; fallback: root.fallback
    }
}
