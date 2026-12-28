import QtQuick
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Services.UPower
import "../"
import "../services"

// The status bar's contents: the time on the left, what is on or wrong on the
// right, the middle left clear for the camera. Drawn by the bar over an app, by
// the stage over everything else and by the lock screen.
Item {
    id: root

    readonly property ThemeSet theme: Phone.theme
    property bool showClock: true
    height: Phone.statusHeight

    readonly property var wifi: {
        for (const d of Networking.devices.values)
            if (d.type === DeviceType.Wifi)
                for (const n of d.networks.values)
                    if (n.connected) return n
        return null
    }
    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: root.battery !== null && root.battery.ready && root.battery.isLaptopBattery
    readonly property int percent: root.hasBattery ? Math.round(root.battery.percentage * 100) : 0
    readonly property bool charging: root.hasBattery && (root.battery.state === UPowerDeviceState.Charging
                                                         || root.battery.state === UPowerDeviceState.FullyCharged)

    function wifiGlyph(s) { return s > 0.75 ? "󰤨" : s > 0.5 ? "󰤥" : s > 0.25 ? "󰤢" : "󰤟" }
    function batteryGlyph(p) {
        const steps = ["󰁺", "󰁻", "󰁼", "󰁽", "󰁾", "󰁿", "󰂀", "󰂁", "󰂂", "󰁹"]
        return steps[Math.max(0, Math.min(9, Math.ceil(p / 10) - 1))]
    }

    component Glyph: Text {
        color: Theme.textPrimary
        font.family: Theme.fontIcon; font.pixelSize: root.theme.fs(16)
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    }

    Text {
        visible: root.showClock
        anchors { left: parent.left; leftMargin: root.theme.px(26); verticalCenter: parent.verticalCenter }
        text: Time.clock(false, false)
        color: Theme.textPrimary
        font.family: Theme.fontUi; font.pixelSize: root.theme.fs(15); font.weight: Font.DemiBold
        font.features: { "tnum": 1 }
    }
    Row {
        anchors { right: parent.right; rightMargin: root.theme.px(24); verticalCenter: parent.verticalCenter }
        height: parent.height
        spacing: root.theme.px(6)
        Glyph { visible: NotificationService.unread > 0; text: "󰂚"; color: Theme.active }
        Glyph { visible: ShellState.dnd; text: "󰂛" }
        Glyph { visible: ShellState.airplane; text: "󰀝" }
        Glyph {
            visible: !ShellState.airplane && Bluetooth.defaultAdapter !== null && Bluetooth.defaultAdapter.enabled
            text: "󰂯"
        }
        Glyph {
            visible: root.wifi !== null || (Networking.wifiEnabled && !ShellState.airplane)
            text: root.wifi ? root.wifiGlyph(root.wifi.signalStrength) : "󰤭"
        }
        Glyph {
            visible: root.hasBattery
            text: root.charging ? "󰂄" : root.batteryGlyph(root.percent)
            color: root.percent <= 15 && !root.charging ? Theme.danger : Theme.textPrimary
        }
        Text {
            visible: root.hasBattery
            anchors.verticalCenter: parent.verticalCenter
            text: root.percent + "%"; color: Theme.textPrimary
            font.family: Theme.fontUi; font.pixelSize: root.theme.fs(13); font.features: { "tnum": 1 }
        }
    }
}
