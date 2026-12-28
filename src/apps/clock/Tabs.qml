import QtQuick
import "../../"
import "../../mobile"
import "../kit"

// The parts of an app: a pill that floats at the foot of the page. Only the open one says its name; the page fades out
// under it.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property var tabs: []               // [{ id, label, glyph }]
    property string at: ""
    // How far up the page is covered, for what stands above the pill.
    property real over: 0
    signal chosen(string id)
    anchors { bottom: parent.bottom; left: parent.left; right: parent.right }
    height: root.theme.px(76)
    Accessible.role: Accessible.PageTabList

    Rectangle {
        anchors { bottom: parent.bottom; left: parent.left; right: parent.right }
        height: root.height + root.over + root.theme.px(52)
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.alpha(Look.page, 0) }
            GradientStop { position: 0.55; color: Look.page }
        }
    }
    Rectangle {
        anchors { fill: parent; leftMargin: root.theme.px(12); rightMargin: root.theme.px(12); bottomMargin: root.theme.px(4) }
        // Its foot stands off the edge: the strip under an app takes the colour of the last line there (Strips.qml).
        radius: height / 2; color: Look.nav
        // A finger between two of them is not for the page.
        MouseArea { anchors.fill: parent }
        Row {
            id: row
            anchors { fill: parent; margins: root.theme.px(8) }
            spacing: root.theme.px(4)
            // The open one is as wide as 1.7 of the others.
            readonly property real each: (width - (root.tabs.length - 1) * spacing) / (root.tabs.length + 0.7)
            Repeater {
                model: root.tabs
                TouchButton {
                    id: tab
                    required property var modelData
                    readonly property bool on: root.at === modelData.id
                    width: row.each * (on ? 1.7 : 1); height: row.height
                    fill: on ? Look.navOn : "transparent"
                    name: modelData.label
                    Accessible.role: Accessible.PageTab; Accessible.selected: on
                    onTapped: root.chosen(modelData.id)
                    Row {
                        anchors.centerIn: parent
                        spacing: root.theme.px(9)
                        Symbol { anchors.verticalCenter: parent.verticalCenter; glyph: tab.modelData.glyph; size: 23; color: tab.on ? Look.navOnInk : Look.navInk }
                        Words { visible: tab.on; anchors.verticalCenter: parent.verticalCenter; text: tab.modelData.label; size: 16; font.weight: Font.Medium; color: Look.navOnInk }
                    }
                }
            }
        }
    }
}
