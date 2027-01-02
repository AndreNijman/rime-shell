import QtQuick
import "../../services"
import "../../components"
import "../../"

// The bar's battery: the icon, the percentage beside it (always, or while
// pointed at) and, on a click, the battery pane (popups/BatteryPane.qml) with
// the level, the time left, the power profile and the way to the charge limit.
Item {
    id: root
    // Set to true to always show percentage beside the icon.
    // When false (default), percentage only shows on hover.
    property bool showPercentage: false

    implicitWidth:  status.implicitWidth
    implicitHeight: status.implicitHeight

    visible: ShellState.hasBattery

    Accessible.role: Accessible.Button
    Accessible.name: "Battery, " + status.pct + "%" + (status.charging ? ", charging" : "")
    Accessible.onPressAction: if (!LockState.sealed) root.toggle()

    function toggle() {
        var next = !Popups.batteryOpen
        Popups.closeAll()
        Popups.batteryOpen = next
    }

    BatteryStatus {
        id:               status
        anchors.centerIn: parent
        showPercentage:   parent.showPercentage
    }

    OpenPill { shown: Popups.batteryOpen; glyph: status.glyphItem }

    HoverHandler { id: hov }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggle()
    }

    BarTooltip {
        target: root
        text: KeybindService.hint("Battery", "battery-toggle")
        shown: hov.hovered && !Popups.batteryOpen
    }
}
