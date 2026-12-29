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
    visible: Phone.here && !LockState.locked && (OskService.open || up.value > 0)
    // It comes up from the bottom edge and goes back there. The app has its new
    // size from the start, and is given the old one only once the keys are gone.
    Glide { id: up; role: "homeBack"; epsilon: 0.002 }
    Connections {
        target: OskService
        function onOpenChanged() { if (LockState.locked) up.hold(0); else up.run(OskService.open ? 1 : 0) }
    }
    anchors { bottom: true; left: true; right: true }
    implicitHeight: pane.implicitHeight + root.theme.px(6) + (bar.visible ? bar.height : 0)
    color: "transparent"
    surfaceFormat.opaque: false
    WlrLayershell.namespace: "rime-mobile-keyboard"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    Binding { target: OskService; property: "height"; value: root.implicitHeight }
    Binding { target: OskService; property: "drawn"; value: root.visible }
    property bool smiles: false
    onVisibleChanged: { root.smiles = false; if (visible) pane.reset(); else up.hold(0) }
    mask: Region { item: OskService.open ? whole : none }
    Item { id: none }
    Item { id: whole; anchors.fill: parent }
    Connections { target: OskService; function onFieldChanged() { root.smiles = false; pane.reset() } }

    // An app has given up this place while the keys are on their way: its own
    // colour goes on behind them, or there would be black.
    Rectangle { anchors.fill: parent; visible: MobileState.view === "app" && !MobileState.stageUp; color: Strips.bottom }
    Rectangle {
        id: board
        width: parent.width; height: parent.height; y: height * (1 - Math.min(1, up.value))
        color: PhoneLook.keyGround
        SuggestionBar { id: bar; wiping: pane.wiping; smiles: root.smiles; onTurned: root.smiles = !root.smiles; visible: Suggest.offering; width: parent.width; height: implicitHeight }
        Loader {
            anchors.fill: pane
            active: root.smiles && bar.visible
            sourceComponent: EmojiPane {
                onTyped: t => Suggest.smile(t)
                onErase: Suggest.key("BackSpace", [])
                onLetters: root.smiles = false
            }
        }
        KeyboardPane {
            id: pane
            visible: !(root.smiles && bar.visible)
            sunk: board.y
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
}
