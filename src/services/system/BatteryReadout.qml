import QtQuick
import Quickshell.Services.UPower

// What the battery says, in words: for the classic pane (popups/BatteryPane.qml)
// and the new top bar's panel (bar/panels/BatteryPanel.qml).
Item {
    id: root
    visible: false

    readonly property var bat: UPower.displayDevice
    readonly property bool ready: root.bat && root.bat.ready
    readonly property int pct: root.ready ? Math.round(root.bat.percentage * 100) : 0
    // Not `state`: that is Item's own (a string), and shadowing it with an int
    // is a load error waiting for a stricter Qt or qmllint.
    readonly property int batState: root.ready ? root.bat.state : UPowerDeviceState.Unknown

    // "3 h 20 min", "45 min", or "" when UPower has no estimate (0).
    function span(s) {
        if (!s || s <= 0) return ""
        const m = Math.round(s / 60)
        const h = Math.floor(m / 60)
        const r = m % 60
        if (h <= 0) return r + " min"
        return r === 0 ? h + " h" : h + " h " + r + " min"
    }
    readonly property string statusText: root.ready ? root.statusFor(root.batState) : "No battery information"
    // What the battery is doing, for a UPower state; the time estimates come
    // from the device.
    function statusFor(st) {
        switch (st) {
        case UPowerDeviceState.FullyCharged:
            return "Fully charged"
        case UPowerDeviceState.Charging: {
            const t = root.span(root.bat.timeToFull)
            return t !== "" ? "Charging, full in " + t : "Charging"
        }
        case UPowerDeviceState.PendingCharge:
            return "Plugged in, not charging"
        case UPowerDeviceState.Discharging: {
            const t = root.span(root.bat.timeToEmpty)
            return t !== "" ? "On battery, " + t + " left" : "On battery"
        }
        case UPowerDeviceState.PendingDischarge:
            return "Not charging"
        case UPowerDeviceState.Empty:
            return "Battery empty"
        default:
            // Unknown: UPower has a battery but cannot say what it is doing.
            return "Charging state unknown"
        }
    }
}
