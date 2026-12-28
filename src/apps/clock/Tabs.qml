import QtQuick
import "../../"
import "../../mobile"

// The parts of an app: the bottom edge itself, with the page above it ending in two inside corners. The strip under it
// takes its colour (Strips.qml), so it goes on to the edge of the glass.
Rectangle {
    id: root
    readonly property ThemeSet theme: Phone.theme
    readonly property real corner: root.theme.px(24)
    property var tabs: []               // [{ id, label, glyph }]
    property string at: ""
    signal chosen(string id)
    anchors { bottom: parent.bottom; left: parent.left; right: parent.right }
    height: root.theme.px(60); color: Look.group
    Item {
        anchors { bottom: parent.top; left: parent.left; right: parent.right }
        height: root.corner; clip: true
        // The inside of a thick frame, of which only the foot shows.
        Rectangle {
            x: -root.corner; width: parent.width + 2 * root.corner; height: 4 * root.corner
            anchors { bottom: parent.bottom; bottomMargin: -root.corner }
            radius: 2 * root.corner; color: "transparent"; border { width: root.corner; color: Look.group }
        }
    }
    Row {
        anchors { fill: parent; topMargin: root.theme.px(4) }
        Repeater {
            model: root.tabs
            TouchButton {
                id: tab
                required property var modelData
                readonly property bool on: root.at === modelData.id
                readonly property color of: on ? Look.accentText : Look.second
                width: root.width / root.tabs.length; height: parent.height; radius: root.theme.px(PhoneLook.corner.control)
                name: modelData.label
                onTapped: root.chosen(modelData.id)
                Column {
                    anchors.centerIn: parent
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: tab.modelData.glyph; color: tab.of; font.family: Theme.fontIcon; font.pixelSize: root.theme.fs(23) }
                    Words { anchors.horizontalCenter: parent.horizontalCenter; text: tab.modelData.label; size: PhoneLook.text.tag; strong: true; color: tab.of }
                }
            }
        }
    }
}
