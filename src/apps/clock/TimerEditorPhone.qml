import QtQuick
import "../../"
import "../../mobile"
import "../../services"
import "../kit"
import "clock.js" as Fmt

// A new timer on a phone: how long, in digits a finger turns, or one of the usual ones with a tap.
Item {
    id: root
    property var app: null
    property bool shown: false
    signal back()
    readonly property ThemeSet theme: Phone.theme
    readonly property int length: ((hour.value * 60 + minute.value) * 60 + second.value) * 1000

    onAppChanged: minute.arrive(5)
    function start(ms) { ClockService.startTimer(ms, label.name.trim()); root.app.back() }

    Heading { id: title; y: root.theme.px(68); text: "New timer" }
    Back { onTapped: root.back() }

    Row {
        id: time
        readonly property real tall: root.theme.px(132)
        // Above the keyboard there is less room, and the time is set by then.
        readonly property bool fits: root.height - rows.height - start.height - title.y - title.height > tall + root.theme.px(26 + 18 + 24 + 24)
        visible: fits
        anchors.horizontalCenter: parent.horizontalCenter
        y: title.y + title.height + root.theme.px(26)
        spacing: root.theme.px(8)
        component Colon: Digits { height: time.tall; wide: hour.wide; stroke: hour.stroke; gap: hour.gap; text: ":" }
        component Part: BigWheel {
            id: part
            height: time.tall
            Words { parent: time.parent; visible: time.visible; x: time.x + part.x + (part.width - width) / 2; y: time.y + time.tall + root.theme.px(8); text: part.name; quiet: true }
        }
        Part { id: hour; many: 24; name: "hours" }
        Colon {}
        Part { id: minute; many: 60; name: "minutes" }
        Colon {}
        Part { id: second; many: 60; name: "seconds" }
    }
    Column {
        id: rows
        y: time.visible ? time.y + time.tall + root.theme.px(46) : title.y + title.height + root.theme.px(20)
        x: root.theme.px(22); width: parent.width - 2 * x
        RuledRow {
            width: parent.width; tall: 132
            Grid {
                id: usual
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width; columns: 4; spacing: root.theme.px(8)
                Repeater {
                    model: [1, 3, 5, 10, 15, 20, 30, 60]
                    TouchButton {
                        required property int modelData
                        width: (usual.width - 3 * usual.spacing) / 4; height: root.theme.px(48)
                        label: Fmt.length(modelData * 60000); name: "Start " + label; fill: Look.group; ink: Look.ink
                        onTapped: root.start(modelData * 60000)
                    }
                }
            }
        }
        NameRow { id: label; onDone: if (root.length > 0) root.start(root.length) }
    }
    Press {
        id: start
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: root.theme.px(12); bottomMargin: root.theme.px(PhoneLook.tight) }
        main: true; label: "Start"; enabled: root.length > 0
        onTapped: root.start(root.length)
    }
}
