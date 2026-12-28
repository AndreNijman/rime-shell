import QtQuick
import Quickshell
import Quickshell.Wayland
import "../"

// The strip over an app. Pulled down, it is the shade.
PanelWindow {
    id: root

    screen: Phone.screen
    anchors { top: true; left: true; right: true }
    implicitHeight: Phone.statusHeight
    color: Theme.surfaceBase
    WlrLayershell.namespace: "rime-mobile-status"
    WlrLayershell.layer: WlrLayer.Top

    StatusRow { anchors.fill: parent }
    ShadePull { anchors.fill: parent }
}
