import QtQuick
import "../../"
import "../../mobile"
import "../clock"
import "health.js" as Read

// The steps of the last month, seven days at a time, and the way from one day to another on a phone.
ListView {
    id: root
    property var app: null
    readonly property ThemeSet theme: Phone.theme
    height: root.theme.px(126)
    orientation: ListView.Horizontal; layoutDirection: Qt.RightToLeft
    clip: true; boundsBehavior: Flickable.StopAtBounds; snapMode: ListView.SnapToItem
    // By number, so that a new reading changes the bars and does not scroll back.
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
        Rectangle {
            anchors { bottom: letter.top; bottomMargin: root.theme.px(8); horizontalCenter: parent.horizontalCenter }
            width: root.theme.px(34); radius: Math.min(root.theme.px(8), height / 2); height: Math.max(root.theme.px(3), (root.height - root.theme.px(34)) * (one.of.steps ?? 0) / root.app.most)
            color: one.on ? Look.blockInk : press.pressed ? Look.blockSecond : Look.blockBar
            Behavior on color { enabled: !Motion.reduced; ColorAnimation { duration: 200 } }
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
