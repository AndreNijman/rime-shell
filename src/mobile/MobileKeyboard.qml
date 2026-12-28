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
    implicitHeight: pane.implicitHeight + root.theme.px(6) + (bar.visible ? bar.height : 0)
    color: PhoneLook.keyGround
    WlrLayershell.namespace: "rime-mobile-keyboard"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Binding { target: OskService; property: "height"; value: root.implicitHeight }
    onVisibleChanged: if (visible) pane.reset()
    Connections { target: OskService; function onFieldChanged() { pane.reset() } }

    SuggestionBar { id: bar; wiping: pane.wiping; visible: Suggest.offering; width: parent.width; height: implicitHeight }
    KeyboardPane {
        id: pane
        anchors { left: parent.left; right: parent.right; top: bar.visible ? bar.bottom : parent.top; topMargin: root.theme.px(4)
                  leftMargin: root.theme.px(3); rightMargin: root.theme.px(3) }
        height: implicitHeight
        purpose: OskService.purpose
        control: OskService.control
        headroom: bar.visible ? bar.height : 0
        secret: OskService.secret
        words: true
        onWipe: n => { Suggest.wipe(); OskService.wipe(n) }
        onUnwipe: OskService.unwipe(false)
        onPushedDown: OskService.hide()
        onTyped: t => Suggest.typed(t)
        onKey: (name, mods) => Suggest.key(name, mods)
    }
}
