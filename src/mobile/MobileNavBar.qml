import QtQuick
import Quickshell
import Quickshell.Wayland
import "../"

// The strip under an app. On the overlay layer, so a full-screen app can still
// be left. Over that there is only the pill, faintly.
PanelWindow {
    screen: Phone.screen
    visible: Phone.here
    anchors { bottom: true; left: true; right: true }
    implicitHeight: Phone.navHeight
    // Said from the start: a window made opaque stays so, and the strip would be black over a film.
    surfaceFormat.opaque: false
    // At home the dock runs down behind the pill, with the wallpaper beside it. An
    // app's own colour gives way to those as it is lifted off.
    readonly property color fill: OskService.open ? PhoneLook.keyGround : MobileState.launching !== null && MobileState.view === "app" ? PhoneLook.page
                                  : MobileState.view !== "app" || MobileState.film ? "transparent"
                                  : Qt.alpha(tinted, Math.max(0, 1 - 30 * (1 - MobileState.full)))
    property color tinted: Strips.bottom
    Behavior on tinted { ColorAnimation { duration: Motion.state } }
    color: fill
    WlrLayershell.namespace: "rime-mobile-nav"
    WlrLayershell.layer: WlrLayer.Overlay

    mask: Region { item: strip.zone }

    // The stage draws the pill wherever it is not an app that is in front.
    GestureStrip { id: strip; anchors.fill: parent; opacity: MobileState.view === "app" || OskService.open ? 1 : 0; inApp: MobileState.view === "app"
                   ink: OskService.open || MobileState.launching !== null ? PhoneLook.ink
                        : MobileState.film || MobileState.full < 0.9 ? PhoneLook.overPicture : Strips.bottomInk
                   faint: MobileState.film && !OskService.open }
}
