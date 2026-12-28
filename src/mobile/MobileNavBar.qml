import QtQuick
import Quickshell
import Quickshell.Wayland
import "../"

// The strip under an app. On the overlay layer, so a full-screen app can still
// be left. Over that there is only the pill, faintly.
PanelWindow {
    screen: Phone.screen
    anchors { bottom: true; left: true; right: true }
    implicitHeight: Phone.navHeight
    // Said from the start: a window made opaque stays so, and the strip would be black over a film.
    surfaceFormat.opaque: false
    color: MobileState.film && !OskService.open ? "transparent" : Theme.surfaceBase
    WlrLayershell.namespace: "rime-mobile-nav"
    WlrLayershell.layer: WlrLayer.Overlay

    mask: Region { item: strip.zone }

    GestureStrip { id: strip; anchors.fill: parent; inApp: MobileState.view === "app"; faint: MobileState.film && !OskService.open }
}
