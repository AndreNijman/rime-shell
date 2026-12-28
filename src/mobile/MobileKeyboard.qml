import QtQuick
import Quickshell
import Quickshell.Wayland
import "../"

// The keyboard's window: over everything but the lock, taking its height from
// the app, never taking the keyboard focus it types into.
PanelWindow {
    id: root
    readonly property ThemeSet theme: Phone.theme
    screen: Phone.screen
    visible: OskService.open && !LockState.locked
    anchors { bottom: true; left: true; right: true }
    implicitHeight: pane.implicitHeight + root.theme.px(6)
    color: Theme.surfaceBase
    WlrLayershell.namespace: "rime-mobile-keyboard"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Binding { target: OskService; property: "height"; value: root.implicitHeight }
    onVisibleChanged: if (visible) pane.reset()
    Connections { target: OskService; function onFieldChanged() { pane.reset() } }

    KeyboardPane {
        id: pane
        anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: root.theme.px(4)
                  leftMargin: root.theme.px(3); rightMargin: root.theme.px(3) }
        height: implicitHeight
        purpose: OskService.purpose
        control: OskService.control
        onPushedDown: OskService.hide()
        onTyped: t => OskService.type(t)
        onKey: (name, mods) => OskService.key(name, mods)
    }
}
