import QtQuick
import "../../"
import "../../mobile"
import "../kit"
import "camera.js" as Cam

// What the microphone hears, on the left and on the right.
Rectangle {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property var camera: null
    readonly property var level: root.camera ? root.camera.level : ({})
    readonly property bool two: (root.level.channels || 0) > 1
    signal tapped()
    width: row.width + 2 * root.theme.px(14); height: root.theme.px(40); radius: height / 2; color: PhoneLook.pageRaised
    Accessible.role: Accessible.Button
    Accessible.name: "Microphone"
    Accessible.onPressAction: root.tapped()
    component Bar: Rectangle {
        property real of: 0
        width: root.theme.px(74); height: root.theme.px(4); radius: height / 2; color: PhoneLook.pageHigh
        Rectangle { width: Math.max(parent.height, parent.width * Cam.loud(parent.of)); height: parent.height; radius: height / 2; color: parent.of > 0.98 ? PhoneLook.block : PhoneLook.pageInk }
    }
    Row {
        id: row
        anchors.centerIn: parent; spacing: root.theme.px(8)
        Symbol { anchors.verticalCenter: parent.verticalCenter; glyph: root.two ? "ears" : "mic"; size: 18 }
        Column {
            anchors.verticalCenter: parent.verticalCenter; spacing: root.theme.px(5)
            Bar { of: root.level.left || 0 }
            Bar { visible: root.two; of: root.level.right || 0 }
        }
    }
    MouseArea { anchors.fill: parent; onClicked: root.tapped() }
}
