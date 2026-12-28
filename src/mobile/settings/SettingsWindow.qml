import QtQuick
import Quickshell
import "../"
import "../../"

// Rime Settings' window. Built when it is asked for and gone when it is closed,
// so nothing on its pages scans, polls or listens in between.
LazyLoader {
    id: root
    active: PhoneSettings.open

    FloatingWindow {
        title: "Settings"
        implicitWidth: Phone.width
        implicitHeight: Phone.height - Phone.statusHeight - Phone.navHeight
        color: Theme.background
        // Thrown away in the switcher, or closed by the compositor.
        onVisibleChanged: if (!visible) Qt.callLater(PhoneSettings.closed)

        SettingsView { anchors.fill: parent }
    }
}
