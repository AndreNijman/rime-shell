import QtQuick
import "../../"
import "../../mobile"

// The parts of an app, along the bottom. `tabs` is [{ label, glyph }].
Rectangle {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property var tabs: []
    property int current: 0
    property var counts: []             // what waits in each, if anything
    signal chosen(int index)

    height: root.theme.px(60); radius: height / 2
    color: PhoneLook.group
    Accessible.role: Accessible.PageTabList
    Row {
        id: row
        x: root.theme.px(5); y: x; width: parent.width - 2 * x; height: parent.height - 2 * y
        Repeater {
            model: root.tabs
            Rectangle {
                id: tab
                required property int index
                required property var modelData
                readonly property bool on: tab.index === root.current
                readonly property int count: root.counts[tab.index] || 0
                readonly property color ink: tab.on ? PhoneLook.pageInk : PhoneLook.pageSecond
                width: row.width / root.tabs.length; height: row.height; radius: height / 2
                color: tab.on ? PhoneLook.pageRaised : "transparent"
                Accessible.role: Accessible.PageTab
                Accessible.name: tab.modelData.label + (tab.count > 0 ? ", " + tab.count + " to update" : "")
                Accessible.onPressAction: root.chosen(tab.index)
                Column {
                    anchors.centerIn: parent
                    Text { id: sign; anchors.horizontalCenter: parent.horizontalCenter; text: tab.modelData.glyph; color: tab.ink; font.family: Theme.fontIcon; font.pixelSize: root.theme.fs(22) }
                    Line { anchors.horizontalCenter: parent.horizontalCenter; text: tab.modelData.label; size: 12.5; strong: true; color: tab.ink }
                }
                Rectangle {
                    visible: tab.count > 0
                    x: parent.width / 2 + root.theme.px(8); y: root.theme.px(3)
                    width: Math.max(height, n.implicitWidth + root.theme.px(8)); height: root.theme.px(18); radius: height / 2; color: PhoneLook.appAccent
                    Line { id: n; anchors.centerIn: parent; text: tab.count; size: 12; strong: true; color: PhoneLook.appAccentInk }
                }
                MouseArea { anchors.fill: parent; onClicked: root.chosen(tab.index) }
            }
        }
    }
}
