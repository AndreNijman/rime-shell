import QtQuick
import Quickshell
import Quickshell.Wayland
import "../"
import "state"

// Hears where the pointer rests, for a panel that opens there. A compositor may
// tell a window only as it is mapped: the panels' own window is kept, so with a
// still hand it would hear nothing from the second time on. This one is new
// every time and gone as soon as one output has heard.
PanelWindow {
    id: root
    required property var bar             // BarWindow
    screen: root.bar.screen
    objectName: "barAim"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.AllButtons
        onEntered: BarState.aim(root.bar.screenName, mouseX, mouseY)
        onPositionChanged: e => BarState.aim(root.bar.screenName, e.x, e.y)
        onClicked: Popups.closeAll()
    }
}
