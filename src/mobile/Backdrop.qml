import QtQuick
import "../"
import "../services"

// The wallpaper as home and the lock have it. Rime's own comes ready darkened,
// one picture and nothing over it, its sky still blue. Any other is dimmed, and
// darker (or lighter, by the palette) behind the clock at the top and the icons'
// names at the bottom: over pure white the clock still stands out 4.5 to 1.
Item {
    id: root
    // How far it steps back, 0 to 1: behind the PIN, the drawer, the cards.
    property real deep: 0
    readonly property string wall: WallpaperService.currentWall
    readonly property bool ready: root.wall.endsWith("/src/mobile/wallpaper.jpg") && Theme.background.hslLightness < 0.5
    Rectangle { anchors.fill: parent; color: Theme.background }
    Image {
        anchors.fill: parent
        source: root.wall === "" ? "" : "file://" + (root.ready ? root.wall.replace(/\.jpg$/, "-dark.jpg") : root.wall)
        sourceSize: Qt.size(Phone.width, Phone.height)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }
    Rectangle {
        anchors.fill: parent
        visible: opacity > 0
        color: Theme.background
        opacity: root.ready ? 0.55 * root.deep : 0.35 + 0.35 * root.deep
    }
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
