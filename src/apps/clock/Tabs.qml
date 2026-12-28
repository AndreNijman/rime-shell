import QtQuick
import "../../"
import "../../mobile"

// The parts of an app, along the bottom where a thumb is.
Rectangle {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property var tabs: []               // [{ id, label, glyph }]
    property string at: ""
    signal chosen(string id)
    anchors { bottom: parent.bottom; bottomMargin: root.theme.px(8); left: parent.left; right: parent.right; leftMargin: root.theme.px(16); rightMargin: root.theme.px(16) }
    height: root.theme.px(60); radius: height / 2; color: Theme.surfaceRaised
    Row {
        id: row
        anchors { fill: parent; margins: root.theme.px(5) }
        Repeater {
            model: root.tabs
            TouchButton {
                id: tab
                required property var modelData
                readonly property bool on: root.at === modelData.id
                width: row.width / root.tabs.length; height: row.height
                name: modelData.label; fill: on ? Theme.surfaceSelected : "transparent"
                onTapped: root.chosen(modelData.id)
                Column {
                    anchors.centerIn: parent
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: tab.modelData.glyph; color: tab.on ? Theme.textPrimary : Theme.textSecondary; font.family: Theme.fontIcon; font.pixelSize: root.theme.fs(20) }
                    Words { anchors.horizontalCenter: parent.horizontalCenter; text: tab.modelData.label; size: 12; strong: true; quiet: !tab.on }
                }
            }
        }
    }
}
