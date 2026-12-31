import QtQuick
import Quickshell.Widgets
import "../../"
import "../../services"

// The wallpaper in a rounded frame, for the small previews on a page. What is
// put inside is drawn over it and cut to the same corners.
ClippingRectangle {
    id: root
    readonly property ThemeSet theme: ThemeSet { scale: Theme.factorForSize(Screen.width, Screen.height) }
    property string source: WallpaperService.currentWall
    property real   drawnWidth: root.width

    width: parent ? parent.width : 0
    height: theme.px(132)
    radius: theme.px(10)
    color: SettingsLook.chip
    Accessible.ignored: true

    Image {
        anchors.fill: parent
        source: root.source !== "" ? "file://" + root.source : ""
        sourceSize.width: Math.ceil(root.drawnWidth)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }
}
