import QtQuick
import "../../"
import "../../mobile"
import "../clock"
import "health.js" as Read

// The steps of the last month, seven days at a time, and the way from one day to another on a phone. A day is a stack
// of blocks, each the same number of steps; the top one is as tall as what is left over.
ListView {
    id: root
    property var app: null
    readonly property ThemeSet theme: Phone.theme
    readonly property int each: Read.block(root.app ? root.app.most : 0)
    readonly property real tall: root.theme.px(28)
    readonly property real gap: root.theme.px(2)
    height: Read.BLOCKS * tall + (Read.BLOCKS - 1) * gap + root.theme.px(28)
    orientation: ListView.Horizontal; layoutDirection: Qt.RightToLeft
    clip: true; boundsBehavior: Flickable.StopAtBounds; snapMode: ListView.SnapToItem
    // By number, so that a new reading changes the blocks and does not scroll back.
    model: root.app ? root.app.days.length : 0
    delegate: Item {
        id: one
        required property int index
        readonly property var of: root.app.days[root.app.days.length - 1 - index]
        readonly property bool on: root.app.day === of
        width: root.width / 7; height: root.height
        Accessible.role: Accessible.Button
        Accessible.name: root.app.title(of.day) + ", " + (of.steps === undefined ? "no steps" : Read.grouped(of.steps) + " steps")
        Accessible.onPressAction: root.app.pick(of.day)
        Repeater {
            model: Math.ceil((one.of.steps ?? 0) / root.each)
            Rectangle {
                required property int index
                readonly property real part: Math.min(1, one.of.steps / root.each - index)
                x: root.theme.px(1); width: parent.width - 2 * x
                height: Math.max(root.theme.px(4), root.tall * part)
                y: letter.y - root.theme.px(8) - index * (root.tall + root.gap) - height
                radius: Math.min(root.theme.px(7), height / 2)
                color: one.on ? Look.blockInk : press.pressed ? Look.blockSecond : Look.blockBar
                Behavior on color { enabled: !Motion.reduced; ColorAnimation { duration: Motion.state } }
            }
        }
        Words {
            id: letter
            anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
            // A weekday says which day it was for a week, and no longer.
            text: root.app.date(one.of.day).toLocaleDateString(Qt.locale(), one.index < 7 ? "ddd" : "d MMM"); size: 13; strong: one.on; color: one.on ? Look.blockInk : Look.blockSecond
        }
        MouseArea { id: press; anchors.fill: parent; onClicked: root.app.pick(one.of.day) }
    }
}
