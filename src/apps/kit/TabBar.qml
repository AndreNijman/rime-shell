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
        id: pill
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
            // 1 with its name showing. The name takes its room as the pill comes.
            property real open: tab.on ? 1 : 0
            Behavior on open { Soft { duration: Motion.softTab } }
            // Light or dark by how much of the pill is behind it, so it can be read all the way.
            function ink(it) {
                const at = tab.x + inside.x + it.x, over = Math.min(at + it.width, pill.x + pill.width) - Math.max(at, pill.x)
                const on = it.width > 0 ? Math.max(0, Math.min(1, over / it.width)) : 0, a = root.ink, b = root.litInk
                return Qt.rgba(a.r + (b.r - a.r) * on, a.g + (b.g - a.g) * on, a.b + (b.b - a.b) * on, 1)
            }
            x: root._at(tab.index); y: root._around
            width: root._one * (1 + 0.7 * tab.open); height: parent.height - 2 * y
            Behavior on x { Soft { duration: Motion.softTab } }
            Accessible.role: Accessible.PageTab
            Accessible.name: tab.modelData.label + (tab.count > 0 ? ", " + tab.count + " to update" : "")
            Accessible.selected: tab.on
            Accessible.onPressAction: root.chosen(tab.index)
            Item {
                id: inside
                readonly property real gap: root.theme.px(PhoneLook.gap)
                height: parent.height; width: sign.width + number.width + (number.width > 0 ? gap : 0) + tab.open * (gap + word.width)
                x: (parent.width - width) / 2
                Symbol { id: sign; anchors.verticalCenter: parent.verticalCenter; glyph: tab.modelData.glyph; color: tab.ink(sign) }
                Line {
                    id: word
                    x: sign.width + inside.gap; anchors.verticalCenter: parent.verticalCenter
                    text: tab.modelData.label; color: tab.ink(word); wrapMode: Text.NoWrap
                    opacity: Math.max(0, tab.on ? 2 * tab.open - 1 : 4 * tab.open - 3); visible: opacity > 0
                }
                Line { id: number; wrapMode: Text.NoWrap; x: sign.width + inside.gap; anchors.verticalCenter: parent.verticalCenter; text: tab.count > 0 && !tab.on ? tab.count : ""; size: PhoneLook.text.small; strong: true; color: tab.ink(number) }
            }
            MouseArea { anchors.fill: parent; onClicked: root.chosen(tab.index) }
        }
    }
}
