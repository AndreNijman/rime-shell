import QtQuick
import "../../"
import "../../mobile"
import "../../services"
import "clock.js" as Fmt

Item {
    id: root
    property var app: null
    readonly property ThemeSet theme: Phone.theme
    readonly property int length: ((hour.value * 60 + minute.value) * 60 + second.value) * 1000

    onAppChanged: { minute.set(5); if (Phone.desk) minute.take() }
    function start(ms) { ClockService.startTimer(ms, label.text.trim()); root.app.back() }

    Words { x: Phone.edge; y: root.theme.px(14); text: "New timer"; size: 28; strong: true }

    Column {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: root.theme.px(12) }
        spacing: root.theme.px(18)
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: root.theme.px(6)
            component Part: Column {
                property alias many: wheel.many
                property alias value: wheel.value
                property alias name: unit.text
                function set(i) { wheel.set(i) }
                function take() { wheel.forceActiveFocus() }
                Wheel { id: wheel; name: unit.text }
                Words { id: unit; anchors.horizontalCenter: parent.horizontalCenter; quiet: true; size: 13 }
            }
            Part { id: hour; many: 24; name: "hours" }
            Part { id: minute; many: 60; name: "minutes" }
            Part { id: second; many: 60; name: "seconds" }
        }
        // The usual ones start with one tap.
        Grid {
            id: usual
            width: parent.width; columns: 4; spacing: root.theme.px(8)
            Repeater {
                model: [1, 3, 5, 10, 15, 20, 30, 60]
                TouchButton {
                    required property int modelData
                    width: (usual.width - 3 * usual.spacing) / 4; height: root.theme.px(52); radius: root.theme.px(18)
                    label: Fmt.length(modelData * 60000); name: "Start " + label; fill: Theme.surfaceHigh
                    onTapped: root.start(modelData * 60000)
                }
            }
        }
        LabelField { id: label; width: parent.width; onDone: if (root.length > 0) root.start(root.length) }
        Row {
            id: foot
            width: parent.width; spacing: root.theme.px(8)
            TouchButton { width: (foot.width - foot.spacing) / 2; height: root.theme.px(60); radius: root.theme.px(22); label: "Cancel"; fill: Theme.surfaceHigh; onTapped: root.app.back() }
            TouchButton { width: (foot.width - foot.spacing) / 2; height: root.theme.px(60); radius: root.theme.px(22); label: "Start"; enabled: root.length > 0
                          fill: Theme.active; ink: Theme.onAccent; onTapped: root.start(root.length) }
        }
    }
}
