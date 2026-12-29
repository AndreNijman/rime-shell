import QtQuick
import "../../"
import "../../mobile"
import "../kit"

// The parts of an app, on a bar that floats at the foot of its pages, which fade out under it.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property var tabs: []               // [{ id, label, glyph }]
    property string at: ""
    // How far up the page is covered, for what stands above the bar.
    property real over: 0
    signal chosen(string id)
    anchors { bottom: parent.bottom; left: parent.left; right: parent.right }
    height: bar.height + root.theme.px(PhoneLook.tight)

    Rectangle {
        anchors { bottom: parent.bottom; left: parent.left; right: parent.right }
        height: root.height + root.over + root.theme.px(52)
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.alpha(Look.page, 0) }
            GradientStop { position: 0.55; color: Look.page }
        }
    }
    TabBar {
        id: bar
        x: root.theme.px(PhoneLook.edge); width: parent.width - 2 * x
        ground: Look.nav; ink: Look.navInk; lit: Look.navLit; litInk: Look.navLitInk
        tabs: root.tabs
        current: Math.max(0, root.tabs.findIndex(t => t.id === root.at))
        onChosen: index => root.chosen(root.tabs[index].id)
        // A finger between two of them is not for the page.
        MouseArea { anchors.fill: parent; z: -1 }
    }
}
