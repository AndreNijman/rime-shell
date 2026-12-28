pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.UPower

// The battery as the status bar and the shade show it.
Singleton {
    id: root
    readonly property var _of: UPower.displayDevice
    readonly property bool present: root._of !== null && root._of.ready && root._of.isLaptopBattery
    readonly property int percent: root.present ? Math.round(root._of.percentage * 100) : 0
    readonly property bool full: root.present && root._of.state === UPowerDeviceState.FullyCharged
    // Whether the charger is there, not the battery's own state: with the cable in
    // and the phone in use the current swings around nothing, and the state too.
    // Nor is plugged in charging: on a weak port a phone in use runs down. The
    // level going down is what tells.
    readonly property bool plugged: root.present && (root.full || root._of.state === UPowerDeviceState.Charging || !UPower.onBattery)
    readonly property bool charging: root.plugged && !root._losing
    property bool _losing: false
    property int _was: -1
    onPluggedChanged: root._losing = false
    onPercentChanged: {
        if (root._was >= 0 && root.present && root.percent !== root._was) root._losing = root.plugged && root.percent < root._was
        root._was = root.present ? root.percent : -1
    }
}
