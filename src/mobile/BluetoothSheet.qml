import QtQuick
import Quickshell
import Quickshell.Bluetooth
import "../"
import "../services"

// Bluetooth devices. It looks for new ones only while it is open.
Column {
    id: root
    property var tones: PhoneLook.paper      // or PhoneLook.panel
    property bool headed: true               // its name and its switch, above the list
    readonly property ThemeSet theme: Phone.theme
    spacing: root.theme.px(6)
    property bool card: true            // the earbuds in use, above the list

    readonly property var devices: {
        if (!Radios.bluetoothOn) return []
        return Radios.bluetooth.devices.values.filter(d => d.name && d.name !== d.address && !(buds.visible && d.address === Earbuds.address)
                                                         && !(watch.visible && d.name === WatchService.name))
            .sort((a, b) => (b.connected - a.connected) || (b.paired - a.paired) || a.name.localeCompare(b.name))
    }
    function pick(d) {
        if (d.connected) d.disconnect()
        else if (d.address === Earbuds.address) Earbuds.useHere()
        else if (d.paired) d.connect()
        else Radios.pair(d)
    }
    function look() { if (Radios.bluetoothOn) Radios.bluetooth.discovering = true }
    Component.onCompleted: root.look()
    Component.onDestruction: if (Radios.bluetoothOn) Radios.bluetooth.discovering = false
    Connections { target: Radios; function onBluetoothOnChanged() { root.look() } }

    SheetTitle { visible: root.headed; tones: root.tones; width: parent.width; text: "Bluetooth"; switchable: true; on: Radios.bluetoothOn; onToggled: Radios.toggleBluetooth() }
    EarbudsCard { tones: root.tones; id: buds; width: parent.width; bottomPadding: root.theme.px(8); visible: root.card && Earbuds.shown }
    WatchCard { tones: root.tones; id: watch; width: parent.width; visible: root.card && WatchService.available && WatchService.paired }
    Text {
        visible: root.devices.length === 0 && !buds.visible && !watch.visible
        topPadding: root.tones.flat ? root.theme.px(14) : 0; bottomPadding: topPadding
        text: Radios.bluetoothOn ? "Looking for devices" : "Bluetooth is off"
        color: root.tones.second; font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.small)
    }
    ListView {
        width: parent.width
        interactive: !root.tones.flat
        height: root.tones.flat ? contentHeight : Math.min(contentHeight, Phone.height * 0.5 - (buds.visible ? Math.min(buds.height, Phone.height * 0.3) : 0) - (watch.visible ? watch.height : 0))
        clip: interactive
        model: ScriptModel { values: root.devices }
        delegate: SheetRow {
            tones: root.tones
            required property var modelData
            width: ListView.view.width
            strong: modelData.connected
            glyph: "󰂯"
            label: modelData.name
            detail: modelData.connected ? "Connected" + (modelData.batteryAvailable ? ", " + Math.round(modelData.battery * 100) + "%" : "")
                  : modelData.pairing ? "Pairing" : modelData.paired ? "Paired, hold to forget" : "Tap to pair"
            onTapped: root.pick(modelData)
            onHeld: if (modelData.paired) modelData.forget()
        }
    }
}
