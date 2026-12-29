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
    visible: Phone.here && card.here && !LockState.locked
    anchors.bottom: true
    exclusionMode: ExclusionMode.Ignore
    implicitWidth: Phone.width - 2 * Phone.theme.px(12); implicitHeight: Math.max(1, card.height + card.under)
    color: "transparent"
    WlrLayershell.namespace: "rime-mobile-alarm"
    WlrLayershell.layer: WlrLayer.Overlay
    mask: Region { item: rest }
    Item { id: rest; width: parent.width; height: card.shown ? card.height : 0 }
    AlarmCard { id: card; width: parent.width; under: Phone.navHeight + Phone.theme.px(8) + (OskService.open ? OskService.height : 0) }
}
