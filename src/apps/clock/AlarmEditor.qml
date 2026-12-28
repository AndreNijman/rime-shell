import QtQuick
import "../../"
import "../../mobile"
import "../../services"
import "clock.js" as Fmt

// A new alarm, or a changed one, in a window. AlarmEditorPhone.qml has a phone's.
Item {
    id: root
    property var app: null
    readonly property ThemeSet theme: Phone.theme
    readonly property var alarm: root.app ? root.app.alarm : null
    property int days: 0
    readonly property bool h24: Time.use24h

    onAppChanged: {
        const a = root.app.alarm
        root.days = a ? a.days : 0
        label.text = a ? a.label : ""
        hour.set(a ? a.hour : 7)
        minute.set(a ? a.minute : 0)
        hour.forceActiveFocus()
    }
    function remove() { ClockService.remove(root.alarm.id); root.app.back() }
    function save() {
        ClockService.setAlarm(root.alarm ? root.alarm.id : "", hour.value, minute.value, root.days, label.text.trim())
        root.app.back()
    }

    Heading { y: root.theme.px(root.app && root.app.wide ? 14 : 46); text: root.alarm ? "Change alarm" : "New alarm" }

    Column {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: root.theme.px(12) }
        spacing: root.theme.px(18)
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: root.theme.px(6)
            Wheel { id: hour; many: 24; name: "Hour"; typed: n => root.h24 || n > 12 ? n : n % 12 + (value >= 12 ? 12 : 0); words: i => root.h24 ? String(i).padStart(2, "0") : String(i % 12 || 12) }
            Words { anchors.verticalCenter: parent.verticalCenter; text: ":"; numbers: true; size: 44 }
            Wheel { id: minute; many: 60; name: "Minute" }
            TouchButton {
                visible: !root.h24
                anchors.verticalCenter: parent.verticalCenter
                width: root.theme.px(68); height: root.theme.px(60); radius: root.theme.px(PhoneLook.corner.answer)
                label: Fmt.meridiem(hour.value, false); fill: Look.raised; ink: Look.ink
                onTapped: hour.set((hour.value + 12) % 24)
            }
        }
        Row {
            id: week
            width: parent.width; spacing: root.theme.px(6)
            Repeater {
                model: Fmt.DAYS
                TouchButton {
                    required property string modelData
                    required property int index
                    readonly property bool on: root.days >> index & 1
                    width: (week.width - 6 * week.spacing) / 7; height: root.theme.px(52)
                    radius: root.theme.px(18)
                    label: modelData.slice(0, 1); name: modelData + (on ? ", on" : ", off")
                    fill: on ? Look.main : Look.raised; ink: on ? Look.mainInk : Look.ink
                    onTapped: root.days ^= 1 << index
                }
            }
        }
        Words {
            anchors.horizontalCenter: parent.horizontalCenter
            quiet: true; text: Fmt.days(root.days) || "Rings once"
        }
        LabelField { id: label; width: parent.width; onDone: root.save() }
        Row {
            id: foot
            width: parent.width; spacing: root.theme.px(8)
            readonly property int each: (width - spacing * (gone.visible ? 2 : 1)) / (gone.visible ? 3 : 2)
            Press { width: foot.each; label: "Cancel"; onTapped: root.app.back() }
            Press { id: gone; visible: root.alarm !== null; width: foot.each; label: "Delete"; ink: Theme.danger; onTapped: root.remove() }
            Press { width: foot.each; main: true; label: "Save"; onTapped: root.save() }
        }
    }
}
