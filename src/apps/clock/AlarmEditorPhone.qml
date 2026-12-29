import QtQuick
import "../../"
import "../../mobile"
import "../../services"
import "../kit"
import "clock.js" as Fmt

// A new alarm, or a changed one, on a phone: the time as large as the page is wide, and under it what else there is to
// say, in rows between thin lines.
Item {
    id: root
    property var app: null
    property bool shown: false
    signal back()
    readonly property ThemeSet theme: Phone.theme
    readonly property var alarm: root.app ? root.app.alarm : null
    property int days: 0
    property int again: 31              // the days that Repeat stands for: the last ones chosen here
    property bool live: false           // open, so what changes moves
    readonly property bool h24: Time.use24h

    onAppChanged: {
        const a = root.app.alarm
        root.days = a ? a.days : 0
        if (root.days) root.again = root.days
        label.name = a ? a.label : ""
        if (a) { hour.set(a.hour); minute.set(a.minute) }
        else { hour.arrive(7); minute.arrive(0) }
        root.live = true
    }
    function remove() { ClockService.remove(root.alarm.id); root.app.back() }
    function save() {
        ClockService.setAlarm(root.alarm ? root.alarm.id : "", hour.value, minute.value, root.days, label.name.trim())
        root.app.back()
    }

    Heading { id: title; y: root.theme.px(68); text: root.alarm ? "Change alarm" : "New alarm" }
    Back { onTapped: root.back() }

    Row {
        id: time
        // Above the keyboard there is less room, and the time is set by then.
        readonly property real tall: Math.min(root.theme.px(210), root.height - rows.height - foot.height - title.y - title.height - root.theme.px(26 + 30 + 24))
        visible: tall > root.theme.px(60)
        anchors.horizontalCenter: parent.horizontalCenter
        y: title.y + title.height + root.theme.px(26)
        spacing: root.theme.px(12)
        BigWheel {
            id: hour
            many: 24; name: "Hour"; toRight: true; height: time.tall
            // A 12-hour clock has hours of one digit.
            width: root.h24 || root.words(value).length > 1 ? implicitWidth : wide
            words: i => root.words(i)
        }
        Digits { height: time.tall; wide: hour.wide; stroke: hour.stroke; gap: hour.gap; text: ":" }
        BigWheel { id: minute; many: 60; name: "Minute"; height: time.tall }
    }
    function words(i) { return root.h24 ? String(i).padStart(2, "0") : String(i % 12 || 12) }

    Column {
        id: rows
        y: time.visible ? time.y + time.tall + root.theme.px(30) : title.y + title.height + root.theme.px(20)
        x: root.theme.px(22); width: parent.width - 2 * x
        RuledRow {
            width: parent.width
            WordChoice {
                anchors.verticalCenter: parent.verticalCenter
                size: 23; words: [{ id: false, label: "Once" }, { id: true, label: "Repeat" }]; at: root.days !== 0
                onChosen: id => { if (root.days) root.again = root.days; root.days = id ? root.again : 0 }
            }
            WordChoice {
                visible: !root.h24
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                size: 23; words: [{ id: 0, label: "AM" }, { id: 12, label: "PM" }]; at: hour.value < 12 ? 0 : 12
                onChosen: id => hour.set(hour.value % 12 + id)
            }
        }
        // There once it repeats; the row under it makes room.
        RuledRow {
            width: parent.width; height: root.days ? root.theme.px(76) : 0
            visible: height > 0; clip: true
            Behavior on height { enabled: root.live && !Motion.reduced; Soft {} }
            Row {
                id: week
                anchors { bottom: parent.bottom; bottomMargin: root.theme.px(16) }
                width: parent.width; spacing: (width - 7 * root.theme.px(44)) / 6
                Repeater {
                    model: Fmt.DAYS
                    TouchButton {
                        required property string modelData
                        required property int index
                        readonly property bool on: root.days >> index & 1
                        width: root.theme.px(44); height: width
                        label: modelData.slice(0, 1); name: modelData + (on ? ", on" : ", off")
                        fill: on ? Look.main : Qt.alpha(Look.main, 0); ink: on ? Look.mainInk : Look.second
                        Behavior on fill { enabled: !Motion.reduced; ColorAnimation { duration: Motion.state } }
                        onTapped: root.days ^= 1 << index
                    }
                }
            }
        }
        NameRow { id: label; onDone: root.save() }
    }

    Row {
        id: foot
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: root.theme.px(12); bottomMargin: root.theme.px(PhoneLook.tight) }
        spacing: root.theme.px(10)
        readonly property real each: root.alarm ? (width - spacing) / 2 : width
        Press { visible: root.alarm !== null; width: foot.each; label: "Delete"; onTapped: root.remove() }
        Press { width: foot.each; main: true; label: "Save"; onTapped: root.save() }
    }
}
