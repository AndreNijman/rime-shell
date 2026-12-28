import QtQuick
import Quickshell
import Quickshell.Wayland
import "../"

// What the side keys did, for a moment.
PanelWindow {
    id: root
    readonly property ThemeSet theme: Phone.theme
    screen: Phone.screen
    visible: MobileVolume.showing && !LockState.locked && !MobileState.shadeOpen
    anchors.top: true
    margins.top: Phone.statusHeight + root.theme.px(8)
    exclusionMode: ExclusionMode.Ignore
    implicitWidth: Phone.width - 2 * Phone.edge; implicitHeight: root.theme.px(52)
    color: "transparent"
    WlrLayershell.namespace: "rime-mobile-volume"
    WlrLayershell.layer: WlrLayer.Overlay
    TouchSlider {
        anchors.fill: parent
        glyph: MobileVolume.glyph; name: "Volume"; value: MobileVolume.value
        onMoved: v => { MobileVolume.set(v); MobileVolume.stay() }
        onGlyphTapped: MobileVolume.toggleMute()
    }
}
