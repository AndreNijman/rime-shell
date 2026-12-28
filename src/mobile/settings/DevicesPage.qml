import QtQuick
import Quickshell
import "../"
import "../../"

Column {
    id: root
    readonly property ThemeSet theme: Phone.theme
    readonly property bool grows: Earbuds.connected

    EarbudsSettings { }
    SetGroup {
        Item { width: 1; height: root.theme.px(4) }
        BluetoothSheet { card: false; x: root.theme.px(18); width: parent.width - 2 * x; visible: Radios.bluetooth !== null }
        SetRow { visible: Radios.bluetooth === null; tappable: false; glyph: "󰂲"; label: "Bluetooth"; detail: "No Bluetooth device found" }
    }
    SetGroup {
        visible: Radios.bluetoothOn
        SetSwitch {
            glyph: "󰛐"; label: "Visible to other devices"
            detail: Radios.bluetooth ? "As " + Radios.bluetooth.name : ""
            on: Radios.bluetooth !== null && Radios.bluetooth.discoverable
            onToggled: Radios.bluetooth.discoverable = !Radios.bluetooth.discoverable
        }
    }
    WatchSettings {}
    SetGroup {
        title: "Computers"
        readonly property var app: DesktopEntries.byId("org.rimeos.Computers")
        id: computers
        SetRow {
            visible: computers.app !== null
            glyph: "󰌢"; label: "Your computers"; detail: "Pair and control them in Rime Computers"; arrow: true
            onTapped: MobileState.launch(computers.app, Qt.rect(0, 0, Phone.width, Phone.height))
        }
        SetNote { visible: computers.app === null; text: "Rime Computers is not installed." }
    }
}
