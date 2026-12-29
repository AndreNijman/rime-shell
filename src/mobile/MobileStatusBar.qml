import QtQuick
import Quickshell
import Quickshell.Wayland
import "../"

// The strip over an app. Pulled down, it is the shade.
PanelWindow {
    id: root

    screen: Phone.screen
    visible: Phone.here
    anchors { top: true; left: true; right: true }
    implicitHeight: Phone.statusHeight
    color: Strips.top
    Behavior on color { ColorAnimation { duration: Motion.state } }
    WlrLayershell.namespace: "rime-mobile-status"
    WlrLayershell.layer: WlrLayer.Top

    StatusRow { anchors.fill: parent; ink: Strips.topInk }
    ShadePull { anchors.fill: parent }
}
