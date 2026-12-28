import QtQuick
import "../../"
import "../../mobile"

// A number on a wheel: spun with a finger, or moved by one with a tap above or below the middle.
PathView {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property int many: 60
    property int start: 0
    property string name: ""
    property var words: i => String(i).padStart(2, "0")
    property int size: 44
    readonly property int value: root.currentIndex
    readonly property int row: root.theme.px(64)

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
        startX: root.width / 2; startY: -root.row
        PathLine { x: root.width / 2; y: root.row * 4 }
    }
    Component.onCompleted: root.set(root.start)
    // At once, not by turning there.
    function set(i) { root.still = true; root.currentIndex = i; root.still = false }
    property bool still: false

    Accessible.role: Accessible.SpinBox
    Accessible.name: root.name + ", " + root.words(root.value)
    Accessible.onIncreaseAction: root.incrementCurrentIndex()
    Accessible.onDecreaseAction: root.decrementCurrentIndex()

    delegate: Item {
        id: one
        required property int index
        width: root.width; height: root.row
        Words {
            anchors.centerIn: parent
            text: root.words(one.index); numbers: true; size: root.size
            opacity: one.PathView.isCurrentItem ? 1 : 0.35
        }
        MouseArea { anchors.fill: parent; onClicked: root.currentIndex = one.index }
    }
}
