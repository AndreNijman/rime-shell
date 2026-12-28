import QtQuick
import "../../"
import "../../mobile"

// The parts of an app: a dark pill that floats over the bottom of its pages.
// The open one is a white pill with its name, the others only their symbol.
// `tabs` is [{ label, glyph }].
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property var tabs: []
    property int current: 0
    property var counts: []             // what waits in each, if anything
    signal chosen(int index)
    property color ground: PhoneLook.nav
    property color ink: PhoneLook.navInk
    property color lit: PhoneLook.navLit
    property color litInk: PhoneLook.navLitInk

    readonly property real _around: root.theme.px(8)
    readonly property real _one: (width - 2 * root._around) / Math.max(1, root.tabs.length + 0.7)
    // Where a tab starts and how wide it is: the open one has room for its name.
    function _at(i) { return root._around + root._one * (i + (i > root.current ? 0.7 : 0)) }

    height: root.theme.px(72)
    Accessible.role: Accessible.PageTabList
    Rectangle { anchors.fill: parent; radius: height / 2; color: root.ground }
    Rectangle {
        x: root._at(root.current); y: root._around
        width: root._one * 1.7; height: parent.height - 2 * y; radius: height / 2
        color: root.lit
        Behavior on x { Soft { duration: Motion.softTab } }
    }
    Repeater {
        model: root.tabs
        Item {
            id: tab
            required property int index
            required property var modelData
            readonly property bool on: tab.index === root.current
            readonly property int count: root.counts[tab.index] || 0
            readonly property color ink: tab.on ? root.litInk : root.ink
            x: root._at(tab.index); y: root._around
            width: root._one * (tab.on ? 1.7 : 1); height: parent.height - 2 * y
            Behavior on x { Soft { duration: Motion.softTab } }
            onOnChanged: if (tab.on && !Motion.reduced) showing.restart()
            SequentialAnimation {
                id: showing
                PropertyAction { target: word; property: "opacity"; value: 0 }
                PauseAnimation { duration: Motion.softTab / 4 }
                NumberAnimation { target: word; property: "opacity"; to: 1; duration: Motion.softTab / 2 }
            }
            Accessible.role: Accessible.PageTab
            Accessible.name: tab.modelData.label + (tab.count > 0 ? ", " + tab.count + " to update" : "")
            Accessible.selected: tab.on
            Accessible.onPressAction: root.chosen(tab.index)
            Row {
                anchors.centerIn: parent
                spacing: root.theme.px(PhoneLook.gap)
                Symbol { anchors.verticalCenter: parent.verticalCenter; glyph: tab.modelData.glyph; color: tab.ink }
                Item {
                    // Its name takes its room at once and shows itself on the way.
                    visible: tab.on; width: word.width; height: word.height; anchors.verticalCenter: parent.verticalCenter
                    Line { id: word; text: tab.modelData.label; color: tab.ink; wrapMode: Text.NoWrap }
                }
                Line { visible: tab.count > 0 && !tab.on; anchors.verticalCenter: parent.verticalCenter; text: tab.count; size: PhoneLook.text.small; strong: true; color: tab.ink }
            }
            MouseArea { anchors.fill: parent; onClicked: root.chosen(tab.index) }
        }
    }
}
