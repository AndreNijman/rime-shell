import QtQuick
import "../kit"
import "../../"
import "../../mobile"
import "calendar.js" as Cal

// A week: a thin line, seven dates under it, and a bar for each thing that is on.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property int start: 0               // its Monday
    property int month: -1              // days of other months are fainter; -1 for none
    property int lit: -1                // the day on an ink tab that hangs from the line
    property int soft: -1               // the day on a quiet one
    property int today: -1
    property int least: -1000000        // days before this can't be chosen
    property var bars: []
    property bool closed: false         // a line below as well
    signal chosen(int day)

    readonly property real cell: root.width / 7
    height: root.theme.px(84)

    Rectangle { width: parent.width; height: 1; color: PhoneLook.outline }
    Rectangle { visible: root.closed; y: parent.height; width: parent.width; height: 1; color: PhoneLook.outline }
    component Tab: Rectangle {
        property int day: -1
        visible: day >= root.start && day < root.start + 7
        x: Math.round((day - root.start) * root.cell); width: Math.round(root.cell); height: root.height
        bottomLeftRadius: root.theme.px(14); bottomRightRadius: bottomLeftRadius
    }
    Tab { day: root.soft === root.lit ? -1 : root.soft; color: PhoneLook.pageHigh }
    Tab { day: root.lit; color: PhoneLook.lit }
    Repeater {
        model: 7
        Item {
            id: one
            required property int index
            readonly property int day: root.start + one.index
            readonly property bool out: root.month >= 0 && Cal.monthOf(one.day) !== root.month
            x: Math.round(one.index * root.cell); width: Math.round(root.cell); height: root.height
            enabled: one.day >= root.least
            Accessible.role: Accessible.Button; Accessible.name: Cal.date(one.day, root.today); Accessible.onPressAction: root.chosen(one.day)
            Text {
                y: root.theme.px(12); width: parent.width; height: root.theme.px(28)
                horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                text: Cal.parts(one.day).d
                color: one.day === root.lit ? PhoneLook.litInk : one.day < root.today || one.out || !one.enabled ? PhoneLook.pageSecond : PhoneLook.pageInk
                opacity: one.day !== root.lit && (one.out || !one.enabled) ? 0.45 : 1
                font.family: PhoneLook.font; font.pixelSize: root.theme.fs(23); font.weight: 500; font.letterSpacing: -0.02 * root.theme.fs(23)
            }
            MouseArea { anchors.fill: parent; onClicked: root.chosen(one.day) }
        }
    }
    Repeater {
        model: root.bars
        Rectangle {
            required property var modelData
            readonly property real inset: root.theme.px(2)
            // A piece that goes on beside it, or in the next week, runs right up to it.
            readonly property bool a: modelData.starts || modelData.from === 0
            readonly property bool b: modelData.ends || modelData.to === 6
            x: Math.round(modelData.from * root.cell) + (a ? inset : 0)
            width: Math.round((modelData.to + 1) * root.cell) - x - (b ? inset : 0)
            y: root.theme.px(48 + modelData.lane * 9); height: root.theme.px(6)
            topLeftRadius: a ? height / 2 : 0; bottomLeftRadius: topLeftRadius
            topRightRadius: b ? height / 2 : 0; bottomRightRadius: topRightRadius
            color: modelData.next ? PhoneLook.block : modelData.shade === 1 ? PhoneLook.pageSecond : modelData.shade === 2 ? PhoneLook.outline : modelData.now ? PhoneLook.litInk : PhoneLook.pageInk
        }
    }
}
