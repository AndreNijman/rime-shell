import QtQuick
import Quickshell.Networking
import Quickshell.Bluetooth

// What the network is doing, for a bar's indicators: Network.qml's readings,
// shared with the new bar (bar/BarRight.qml). Live D-Bus properties, so there
// is nothing to poll.
QtObject {
    id: root

    // Strongest signal among connected wifi networks, as a percentage; 0 when
    // nothing is associated. Quickshell reports signalStrength as 0..1.
    readonly property int strength: {
        let best = 0
        for (const dev of Networking.devices.values) {
            if (dev.type !== DeviceType.Wifi || !dev.connected)
                continue
            for (const net of dev.networks.values) {
                if (!net.connected)
                    continue
                const s = Math.round((net.signalStrength ?? 0) * 100)
                if (s > best)
                    best = s
            }
        }
        return best
    }

    readonly property bool wired: {
        for (const dev of Networking.devices.values)
            if (dev.type === DeviceType.Wired && dev.connected)
                return true
        return false
    }

    readonly property bool limited: {
        const c = Networking.connectivity
        return c === NetworkConnectivity.Limited
            || c === NetworkConnectivity.Portal
            || c === NetworkConnectivity.None
    }
    readonly property bool offline: Networking.connectivity === NetworkConnectivity.None

    // BlueZ is already exposed as a live Quickshell model.
    readonly property bool bluetoothPresent: Bluetooth.defaultAdapter !== null
    readonly property bool bluetoothConnected: {
        for (const device of Bluetooth.devices.values)
            if (device.connected)
                return true
        return false
    }

    // NetworkManager can answer "is this connection actually usable" rather than
    // merely "is it associated", but only while connectivity checking is on.
    Component.onCompleted: {
        if (Networking.canCheckConnectivity)
            Networking.connectivityCheckEnabled = true
    }
}
