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
        contentHeight: column.height + root.theme.px(16)
        Column {
            id: column
            width: parent.width
            Item { width: 1; height: root.theme.px(28) }
            Words {
                visible: root.front === null
                anchors.horizontalCenter: parent.horizontalCenter
                height: root.theme.px(110); verticalAlignment: Text.AlignVCenter; quiet: true
                text: ClockService.available ? "No timers running" : "The alarm service isn't running."
            }
            BigTime {
                visible: root.front !== null
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.front ? root.rest(root.front) : "0:00"; quiet: !root.running; size: text.length > 5 ? 104 : 138
            }
            Words {
                visible: root.front !== null
                topPadding: root.theme.px(14)
                anchors.horizontalCenter: parent.horizontalCenter
                quiet: true
                text: root.front ? [root.front.label, Fmt.length(root.front.length), root.running ? "" : "paused"].filter(t => t).join(", ") : ""
            }
            Item { visible: root.front !== null; width: 1; height: root.theme.px(20) }
            Row {
                visible: root.front !== null
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: root.theme.px(10)
                Press { width: root.theme.px(125); label: "Remove"; name: "Remove this timer"; onTapped: ClockService.remove(root.front.id) }
                Press { width: root.theme.px(125); main: true; label: root.running ? "Pause" : "Resume"; onTapped: ClockService.setOn(root.front.id, !root.running) }
            }
            Item { width: 1; height: root.theme.px(30) }
            component Line: TouchButton {
                id: line
                property string end: ""
                property bool counts: false
                property string words: ""
                width: column.width; height: root.theme.px(58); radius: 0
                Words { anchors { left: parent.left; leftMargin: root.theme.px(PhoneLook.margin); right: tail.left; rightMargin: root.theme.px(12); verticalCenter: parent.verticalCenter } text: line.words; size: PhoneLook.text.entry }
                Words { id: tail; anchors { right: parent.right; rightMargin: root.theme.px(PhoneLook.margin); verticalCenter: parent.verticalCenter } text: line.end; size: PhoneLook.text.entry; numbers: true; color: line.counts ? Look.accentText : Look.second }
            }
            Repeater {
                // By id, so that a finger on one is not lost when another changes.
                model: ClockService.timers.map(t => t.id).filter(id => id !== root.front?.id)
                Line {
                    required property string modelData
                    readonly property var timer: ClockService.timers.find(t => t.id === modelData) ?? null
                    words: timer ? timer.label || Fmt.length(timer.length) : ""; end: timer ? root.rest(timer) + (counts ? "" : ", paused") : ""
                    counts: timer !== null && timer.next !== 0
                    name: "Show the timer " + words
                    onTapped: root.chosen = modelData
                    Rectangle { x: root.theme.px(PhoneLook.margin); anchors.bottom: parent.bottom; width: parent.width - 2 * x; height: 1; color: Look.divider }
                }
            }
            Line { words: "New timer"; name: "Add a timer"; enabled: ClockService.available; onTapped: root.app.add("timer") }
        }
    }
}
