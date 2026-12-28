import QtQuick
import "../../"
import "../../mobile"

// The parts of an app: the bottom edge of the screen, whole. The page above
// ends in two inside corners, as the desktop's does in its frame; the strip
// under an app takes this colour and goes on with it. `tabs` is [{ label, glyph }].
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property var tabs: []
    property int current: 0
    property var counts: []             // what waits in each, if anything
    signal chosen(int index)

    height: root.theme.px(64)
    Accessible.role: Accessible.PageTabList
    Repeater {
        // The inside of a ring, a quarter of it each: Qt has no concave corner.
        model: 2
        Item {
            id: corner
            required property int index
            readonly property real r: root.theme.px(24)
            readonly property real more: Math.ceil(corner.r * 0.5)
            x: corner.index === 0 ? 0 : root.width - corner.r; y: -corner.r
            width: corner.r; height: corner.r; clip: true
            Rectangle {
                width: 2 * (corner.r + corner.more); height: width; radius: width / 2
                x: corner.index === 0 ? -corner.more : -corner.r - corner.more; y: -corner.r - corner.more
                color: "transparent"; border.width: corner.more; border.color: PhoneLook.pageRaised
            }
        }
    }
    Rectangle { anchors.fill: parent; color: PhoneLook.pageRaised }
    Row {
        id: row
        anchors.fill: parent
        Repeater {
            model: root.tabs
            Item {
                id: tab
                required property int index
                required property var modelData
                readonly property bool on: tab.index === root.current
                readonly property int count: root.counts[tab.index] || 0
                readonly property color ink: tab.on ? PhoneLook.appAccent : PhoneLook.pageSecond
                width: row.width / root.tabs.length; height: row.height
                Accessible.role: Accessible.PageTab
                Accessible.name: tab.modelData.label + (tab.count > 0 ? ", " + tab.count + " to update" : "")
                Accessible.onPressAction: root.chosen(tab.index)
                Column {
                    id: words
                    anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: root.theme.px(3) }
                    spacing: root.theme.px(1)
                    Symbol { id: sign; anchors.horizontalCenter: parent.horizontalCenter; glyph: tab.modelData.glyph; color: tab.ink }
                    Line { anchors.horizontalCenter: parent.horizontalCenter; text: tab.modelData.label; size: PhoneLook.text.label; strong: true; color: tab.ink }
                }
                Line { visible: tab.count > 0; x: words.x + words.width / 2 + sign.width / 2 + root.theme.px(5); y: words.y - root.theme.px(3); text: tab.count; size: PhoneLook.text.small; weight: 700; color: PhoneLook.appAccent }
                MouseArea { anchors.fill: parent; onClicked: root.chosen(tab.index) }
            }
        }
    }
}
