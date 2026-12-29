import QtQuick
import "../../"
import "../../mobile"
import "../../components"
import "../../services"
import "clock.js" as Fmt

// The phone's timers: one large, the others in a list under it. A tap on another makes that the large one.
Item {
    id: root
    property var app: null
    readonly property ThemeSet theme: Phone.theme
    property string chosen: ""
    readonly property var front: ClockService.timers.find(t => t.id === root.chosen)
                              ?? ClockService.timers.filter(t => t.next !== 0).sort((a, b) => a.next - b.next)[0] ?? ClockService.timers[0] ?? null
    readonly property bool running: root.front !== null && root.front.next !== 0
    readonly property bool counting: root.app !== null && root.app.inFront && root.visible && ClockService.timers.some(t => t.next !== 0)
    ServiceRef { service: Time; active: root.counting }
    // secondsDate stands still while nothing counts, so never before the last change.
    function rest(t) {
        const ms = t.next !== 0 ? t.next - Math.max(Time.secondsDate.getTime(), t.changed) : t.left
        return Fmt.count(Math.min(ms, Math.max(t.length, 60000)), false)
    }

    Flickable {
        anchors.fill: parent
        clip: true; boundsBehavior: Flickable.StopAtBounds
        contentHeight: column.height + (root.app ? root.app.covered : 0)
        Column {
            id: column
            width: parent.width
            Item { width: 1; height: root.theme.px(26) }
            Words {
                visible: root.front === null
                anchors.horizontalCenter: parent.horizontalCenter
                height: root.theme.px(110); verticalAlignment: Text.AlignVCenter; quiet: true
                text: ClockService.available ? "No timers running" : "The alarm service isn't running."
            }
            BigTime {
                visible: root.front !== null
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.front ? root.rest(root.front) : "0:00"; quiet: !root.running; size: text.length > 5 ? 100 : 132
            }
            Words {
                visible: root.front !== null
                topPadding: root.theme.px(14)
                anchors.horizontalCenter: parent.horizontalCenter
                quiet: true
                text: root.front ? [root.front.label, Fmt.length(root.front.length), root.running ? "" : "paused"].filter(t => t).join(", ") : ""
            }
            Item { visible: root.front !== null; width: 1; height: root.theme.px(24) }
            Row {
                visible: root.front !== null
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: root.theme.px(10)
                Press { width: root.theme.px(145); label: "Remove"; name: "Remove this timer"; onTapped: ClockService.remove(root.front.id) }
                Press { width: root.theme.px(145); main: true; label: root.running ? "Pause" : "Resume"; onTapped: ClockService.setOn(root.front.id, !root.running) }
            }
            Item { width: 1; height: root.theme.px(30) }
            component Line: TouchButton {
                id: line
                property string end: ""
                property string words: ""
                width: rows.width; height: root.theme.px(64); radius: root.theme.px(27)
                Words { anchors { left: parent.left; leftMargin: root.theme.px(20); right: tail.left; rightMargin: root.theme.px(12); verticalCenter: parent.verticalCenter } text: line.words; size: 17; font.weight: Font.Medium }
                Words { id: tail; anchors { right: parent.right; rightMargin: root.theme.px(20); verticalCenter: parent.verticalCenter } text: line.end; size: 15; numbers: true; quiet: true }
            }
            Rectangle {
                visible: ClockService.timers.length > 0
                x: root.theme.px(12); width: parent.width - 2 * x; height: rows.height + 2 * rows.y
                radius: root.theme.px(30); color: Look.group
                Column {
                    id: rows
                    y: root.theme.px(3); width: parent.width
                    Repeater {
                        // By id, so that a finger on one is not lost when another changes.
                        model: ClockService.timers.map(t => t.id).filter(id => id !== root.front?.id)
                        Line {
                            required property string modelData
                            readonly property var timer: ClockService.timers.find(t => t.id === modelData) ?? null
                            words: timer ? timer.label || Fmt.length(timer.length) : ""; end: timer ? root.rest(timer) + (timer.next !== 0 ? "" : ", paused") : ""
                            name: "Show the timer " + words
                            onTapped: root.chosen = modelData
                            Rectangle { x: root.theme.px(20); anchors.bottom: parent.bottom; width: parent.width - 2 * x; height: 1; color: Look.divider }
                        }
                    }
                    Line { words: "New timer"; name: "Add a timer"; enabled: ClockService.available; onTapped: root.app.add("timer") }
                }
            }
        }
    }
}
