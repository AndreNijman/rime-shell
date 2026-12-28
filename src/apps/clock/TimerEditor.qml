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

    Heading { y: root.theme.px(Phone.desk ? (root.app && root.app.wide ? 14 : 46) : 68); text: "New timer" }
    Back { visible: !Phone.desk; onTapped: root.app.back() }

    Column {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: root.theme.px(12); bottomMargin: root.theme.px(Phone.desk ? 12 : 4) }
        spacing: root.theme.px(Phone.desk ? 18 : 20)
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
                    width: (usual.width - 3 * usual.spacing) / 4; height: root.theme.px(Phone.desk ? 52 : 48); radius: Phone.desk ? root.theme.px(18) : height / 2
                    label: Fmt.length(modelData * 60000); name: "Start " + label; fill: Phone.desk ? Look.raised : Look.group; ink: Look.ink
                    onTapped: root.start(modelData * 60000)
                }
            }
        }
        LabelField { id: label; width: parent.width; onDone: if (root.length > 0) root.start(root.length) }
        Row {
            id: foot
            width: parent.width; spacing: root.theme.px(8)
            Press { visible: Phone.desk; width: (foot.width - foot.spacing) / 2; label: "Cancel"; onTapped: root.app.back() }
            Press { width: Phone.desk ? (foot.width - foot.spacing) / 2 : foot.width; main: true; label: "Start"; enabled: root.length > 0; onTapped: root.start(root.length) }
        }
    }
}
