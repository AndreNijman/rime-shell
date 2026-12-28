import QtQuick
import Quickshell
import Quickshell.Wayland
import "../"
import "../services"

// The two side edges over an app. The compositor sends a touch to one window,
// so the pixels these catch are taken from the app: they are as narrow as a
// swipe allows, and stop above the keyboard. The stage has its own.
Scope {
    Variants {
        model: [true, false]
        PanelWindow {
            id: root
            required property bool modelData
            screen: Phone.screen
            visible: MobileState.view === "app" && !LockState.locked
                     && (root.modelData ? SettingsService.backLeft : SettingsService.backRight)
            anchors { top: true; bottom: true; left: root.modelData; right: !root.modelData }
            margins { top: Phone.statusHeight; bottom: Phone.navHeight + (OskService.open ? OskService.height : 0) }
            exclusionMode: ExclusionMode.Ignore
            implicitWidth: strip.width
            color: "transparent"
            mask: Region { item: strip.zone }
            WlrLayershell.namespace: "rime-mobile-back"
            // A full-screen app is drawn over the top layer.
            WlrLayershell.layer: MobileState.film ? WlrLayer.Overlay : WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            BackStrip { id: strip; atLeft: root.modelData; height: parent.height }
        }
    }
}
