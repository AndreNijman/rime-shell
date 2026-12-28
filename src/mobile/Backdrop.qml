import QtQuick
import "../"
import "../services"

// The wallpaper as home and the lock have it. Rime's own comes ready made, sharp
// for the lock and soft for home, one picture and nothing over it. Any other is
// dimmed, and darker (or lighter, by the palette) behind the clock at the top
// and the icons' names at the bottom: over pure white the clock still stands out
// 4.5 to 1.
Item {
    id: root
    // How far it gives way to one flat colour, 0 to 1: behind the PIN, the drawer,
    // the cards. At 1 the picture is not drawn at all.
    property real flat: 0
    property bool soft: false
    readonly property bool ready: PhoneLook.own
    Item {
        anchors.fill: parent
        visible: root.flat < 1
        Rectangle { anchors.fill: parent; color: PhoneLook.backdrop; visible: picture.status !== Image.Ready }
        Image {
            id: picture
            anchors.fill: parent
            source: PhoneLook.layer(root.soft ? "soft" : "")
            sourceSize: root.ready && root.soft ? undefined : Qt.size(Phone.width, Phone.height)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
        Rectangle { anchors.fill: parent; visible: !root.ready; color: Theme.background; opacity: 0.35 }
        Rectangle {
            visible: !root.ready
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: parent.height * 0.36
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(Theme.background, 0.5) }
                GradientStop { position: 0.5; color: Qt.alpha(Theme.background, 0.47) }
                GradientStop { position: 1; color: Qt.alpha(Theme.background, 0) }
            }
        }
        Rectangle {
            visible: !root.ready
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: parent.height * 0.6
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(Theme.background, 0) }
                GradientStop { position: 0.6; color: Qt.alpha(Theme.background, 0.75) }
            }
        }
    }
    Rectangle { anchors.fill: parent; visible: root.flat > 0; color: PhoneLook.backdrop; opacity: root.flat }
}
