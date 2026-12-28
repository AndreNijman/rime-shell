import QtQuick
import Quickshell
import Quickshell.Wayland
import "../"

// The strip under an app. On the overlay layer, so a full-screen app can still
// be left.
PanelWindow {
    screen: Phone.screen
    anchors { bottom: true; left: true; right: true }
    implicitHeight: Phone.navHeight
    color: Theme.surfaceBase
    WlrLayershell.namespace: "rime-mobile-nav"
    WlrLayershell.layer: WlrLayer.Overlay

    GestureStrip { anchors.fill: parent }
}
