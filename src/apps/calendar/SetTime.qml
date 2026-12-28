import QtQuick
import "../kit"
import "../clock"
import "../../"
import "../../mobile"
import "../../services"
import "calendar.js" as Cal

// A time in Rime's tall digits, turned with a finger. Minutes go in fives, or one by one from a time that isn't on a five.
Row {
    id: root
    property real tall: Phone.theme.px(124)
    property int minutes: 0             // past midnight; `turned` says what it should be
    signal turned(int minutes)
    readonly property bool h24: Time.use24h
    readonly property int step: many.value
    QtObject { id: many; property int value: 5 }
    property bool _live: false

    function put(m) {
        root._live = false
        if (m % 5) many.value = 1
        hour.set(Math.floor(m / 60)); minute.set(m % 60 / root.step)
        root._live = true
    }
    // Set from outside, by another page.
    onMinutesChanged: if (root.minutes !== root._now()) root.put(root.minutes)
    Component.onCompleted: root.put(root.minutes)
    function _now() { return hour.value * 60 + minute.value * root.step }
    function _turn() { if (root._live && root._now() !== root.minutes) root.turned(root._now()) }

    spacing: hour.gap
    height: root.tall
    BigWheel {
        id: hour
        many: 24; name: "Hour"; toRight: true; height: root.tall
        words: i => root.h24 ? String(i).padStart(2, "0") : String(i % 12 || 12)
        wide: height * 0.44; stroke: height * 0.098; gap: height * 0.07
        // As wide as what it says: a 1 is thinner than the others, and a 12-hour clock has hours of one digit.
        width: said.width
        Behavior on width { enabled: root._live; Soft { duration: Motion.softRoom } }
        Digits { id: said; visible: false; height: root.tall; wide: hour.wide; stroke: hour.stroke; gap: hour.gap; text: hour.words(hour.value) }
        onValueChanged: root._turn()
    }
    Digits { height: root.tall; wide: hour.wide; stroke: hour.stroke; gap: hour.gap; text: ":" }
    BigWheel {
        id: minute
        many: 60 / root.step; name: "Minute"; height: root.tall; wide: hour.wide; stroke: hour.stroke; gap: hour.gap
        words: i => String(i * root.step).padStart(2, "0")
        onValueChanged: root._turn()
    }
    Item {
        visible: !root.h24; width: half.width; height: root.tall
        Accessible.role: Accessible.Button; Accessible.name: half.text + ", change"; Accessible.onPressAction: tap.clicked(null)
        Line { id: half; anchors.bottom: parent.bottom; text: hour.value < 12 ? "AM" : "PM"; size: PhoneLook.text.card; weight: 500; quiet: true }
        MouseArea { id: tap; anchors.fill: parent; anchors.margins: -Phone.theme.px(8); onClicked: hour.set((hour.value + 12) % 24) }
    }
}
