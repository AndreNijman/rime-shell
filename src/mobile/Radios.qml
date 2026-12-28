pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Bluetooth
import "../"

// Wi-Fi, Bluetooth and airplane mode, as the quick settings switch them.
Singleton {
    id: root

    readonly property var wifi: {
        for (const d of Networking.devices.values)
            if (d.type === DeviceType.Wifi) return d
        return null
    }
    readonly property var network: {
        if (root.wifi)
            for (const n of root.wifi.networks.values)
                if (n.connected) return n
        return null
    }
    readonly property bool wifiOn: root.wifi !== null && Networking.wifiEnabled
    function toggleWifi() { Networking.wifiEnabled = !Networking.wifiEnabled }

    readonly property var bluetooth: Bluetooth.defaultAdapter
    readonly property bool bluetoothOn: root.bluetooth !== null && root.bluetooth.enabled
    readonly property var headset: {
        if (root.bluetoothOn)
            for (const d of root.bluetooth.devices.values)
                if (d.connected) return d
        return null
    }
    function toggleBluetooth() { if (root.bluetooth) root.bluetooth.enabled = !root.bluetooth.enabled }

    // Airplane mode is every radio blocked, as the desktop's tile reads it; the
    // switch says so only when rfkill did it.
    function toggleAirplane() {
        if (_rfkill.running) return
        _rfkill.wanted = !ShellState.airplane
        _rfkill.command = ["rfkill", _rfkill.wanted ? "block" : "unblock", "all"]
        _rfkill.running = true
    }
    readonly property Process _rfkill: Process {
        property bool wanted: false
        onExited: code => {
            if (code === 0) ShellState.airplane = wanted
            else console.warn("rime-mobile: rfkill failed (" + code + "); airplane mode is unchanged")
        }
    }
    readonly property Process _read: Process {
        running: true
        command: ["sh", "-c", "rfkill -rno SOFT list 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                const soft = text.trim().split("\n").filter(l => l !== "")
                ShellState.airplane = soft.length > 0 && soft.every(l => l === "blocked")
            }
        }
    }

    // Pairing alone neither starts the audio nor lets the device come back by
    // itself: BlueZ turns away one it does not trust. So once it is paired it is
    // trusted and connected, whether or not the sheet is still open.
    property var _pairing: null
    function pair(device) { root._pairing = device; device.pair() }
    readonly property Connections _paired: Connections {
        target: root._pairing
        function onPairedChanged() {
            const d = root._pairing
            if (!d || !d.paired) return
            root._pairing = null
            d.trusted = true
            d.connect()
        }
    }
}
