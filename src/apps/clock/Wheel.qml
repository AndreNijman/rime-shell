import QtQuick
import "../../"
import "../../mobile"

// A number on a wheel: spun with a finger, or moved by one with a tap above or below the middle.
// With a keyboard: arrows, or the number itself. With a mouse: its wheel.
PathView {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property int many: 60
    property int start: 0
    property string name: ""
    property var words: i => String(i).padStart(2, "0")
    property int size: 44
    // The value a typed number stands for.
    property var typed: n => n
    readonly property int value: root.currentIndex
    readonly property int row: root.theme.px(Phone.desk ? 64 : 88)

    width: root.theme.px(96); height: root.row * 3
    clip: true
    model: root.many
    pathItemCount: 5
    preferredHighlightBegin: 0.5; preferredHighlightEnd: 0.5
    highlightRangeMode: PathView.StrictlyEnforceRange
    highlightMoveDuration: root.still || Motion.reduced ? 0 : 160
    snapMode: PathView.SnapToItem
    flickDeceleration: 900
    path: Path {
        // Five rows, of which three show: the next ones come out of nothing.
        startX: root.width / 2; startY: -root.row
        PathAttribute { name: "seen"; value: 0 }
        PathLine { x: root.width / 2; y: 0 }
        PathAttribute { name: "seen"; value: 0 }
        PathLine { x: root.width / 2; y: root.row / 2 }
        PathAttribute { name: "seen"; value: 0.4 }
        PathLine { x: root.width / 2; y: root.row * 1.5 }
        PathAttribute { name: "seen"; value: 1 }
        PathLine { x: root.width / 2; y: root.row * 2.5 }
        PathAttribute { name: "seen"; value: 0.4 }
        PathLine { x: root.width / 2; y: root.row * 3 }
        PathAttribute { name: "seen"; value: 0 }
        PathLine { x: root.width / 2; y: root.row * 4 }
        PathAttribute { name: "seen"; value: 0 }
    }
    Component.onCompleted: root.set(root.start)
    // At once, not by turning there.
    function set(i) { root.still = true; root.currentIndex = i; root.still = false }
    property bool still: false

    Accessible.role: Accessible.SpinBox
    Accessible.name: root.name + ", " + root.words(root.value)
    Accessible.onIncreaseAction: root.incrementCurrentIndex()
    Accessible.onDecreaseAction: root.decrementCurrentIndex()

    activeFocusOnTab: Phone.desk
    property string keyed: ""
    onActiveFocusChanged: root.keyed = ""
    Keys.onUpPressed: root.decrementCurrentIndex()
    Keys.onDownPressed: root.incrementCurrentIndex()
    Keys.onPressed: e => {
        if (!/^[0-9]$/.test(e.text)) return
        e.accepted = true
        const next = Number(root.keyed + e.text)
        root.keyed = root.keyed.length < 2 && next < root.many ? root.keyed + e.text : e.text
        root.set(root.typed(Number(root.keyed)))
    }
    WheelHandler {
        enabled: Phone.desk; acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        property real turned: 0
        onWheel: e => {
            turned += e.angleDelta.y
            for (; turned >= 120; turned -= 120) root.decrementCurrentIndex()
            for (; turned <= -120; turned += 120) root.incrementCurrentIndex()
        }
    }
    Rectangle {
        anchors.centerIn: parent
        visible: Phone.desk && root.activeFocus
        width: parent.width - root.theme.px(8); height: root.row; radius: root.theme.px(PhoneLook.corner.row); z: -1
        color: "transparent"; border.width: root.theme.px(2); border.color: Look.accent
    }

    delegate: Item {
        id: one
        required property int index
        width: root.width; height: root.row
        opacity: Phone.desk ? (PathView.isCurrentItem ? 1 : 0.35) : PathView.seen ?? 0
        Words {
            visible: Phone.desk
            anchors.centerIn: parent
            text: root.words(one.index); numbers: true; size: root.size
        }
        Digits { visible: !Phone.desk; anchors.centerIn: parent; height: root.theme.px(62); text: root.words(one.index); ink: one.PathView.isCurrentItem ? Look.ink : Look.second }
        MouseArea { anchors.fill: parent; onClicked: root.currentIndex = one.index }
    }
}
