import QtQuick
import Quickshell
import Quickshell.Wayland
import "../"
import "../services"

// An alarm or a timer ringing while the phone is in use. The lock draws the
// same card itself.
PanelWindow {
    id: root
    screen: Phone.screen
    visible: card.shown && !LockState.locked
    anchors.bottom: true
    margins.bottom: Phone.navHeight + Phone.theme.px(8) + (OskService.open ? OskService.height : 0)
    exclusionMode: ExclusionMode.Ignore
    implicitWidth: Phone.width - 2 * Phone.theme.px(12); implicitHeight: Math.max(1, card.height)
    color: "transparent"
    WlrLayershell.namespace: "rime-mobile-alarm"
    WlrLayershell.layer: WlrLayer.Overlay
    AlarmCard { id: card; width: parent.width }
}
