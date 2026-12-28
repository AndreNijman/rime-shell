import QtQuick
import "../"
import "../services"

// The wallpaper as home and the lock have it: dimmed, and darker (or lighter, by
// the palette) at the bottom, under the icons' names.
Item {
    id: root
    property real dim: 0.35
    Rectangle { anchors.fill: parent; color: Theme.background }
    Image {
        anchors.fill: parent
        source: WallpaperService.currentWall !== "" ? "file://" + WallpaperService.currentWall : ""
        sourceSize: Qt.size(Phone.width, Phone.height)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }
    Rectangle { anchors.fill: parent; color: Theme.background; opacity: root.dim }
    Rectangle {
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: parent.height * 0.6
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.alpha(Theme.background, 0) }
            GradientStop { position: 0.6; color: Qt.alpha(Theme.background, 0.75) }
        }
    }
}
