import QtQuick
import Quickshell
import "../"
import "../../"
import "../../services"
import "../../services/earbuds/earbuds.js" as Buds
import "../../components"

Column {
    id: root
    width: parent ? parent.width : 0

    ServiceRef { service: Earbuds }
    SetGroup {
        SetSwitch {
            visible: Radios.bluetooth !== null
            label: "Bluetooth"; on: Radios.bluetoothOn
            onToggled: Radios.toggleBluetooth()
        }
        SetRow { visible: Radios.bluetooth === null; tappable: false; label: "Bluetooth"; fault: true; detail: "Rime found no Bluetooth in this phone" }
        SetSwitch {
            visible: Radios.bluetoothOn
            label: "Visible to other devices"
            detail: Radios.bluetooth ? "As " + Radios.bluetooth.name : ""
            on: Radios.bluetooth !== null && Radios.bluetooth.discoverable
            onToggled: Radios.bluetooth.discoverable = !Radios.bluetooth.discoverable
        }
    }
    // What has a page of its own.
    SetGroup {
        title: "Yours"
        visible: Earbuds.shown || WatchService.available
        SetRow {
            visible: Earbuds.shown
            label: Earbuds.name; arrow: true
            detail: !Earbuds.connected ? Earbuds.moving ? "Connecting" : Earbuds.elsewhere || Earbuds.problem
                  : Buds.batteries(Earbuds.state).map(b => b.part + " " + b.level + "%").join(", ")
            onTapped: PhoneSettings.page = "earbuds"
        }
        SetRow {
            visible: WatchService.available
            label: WatchService.paired ? WatchService.name || "Watch" : "Watch"; arrow: true
            detail: !WatchService.paired ? "None paired" : !WatchService.connected ? "Not connected"
                  : WatchService.battery < 0 ? "Connected" : WatchService.battery + "%" + (WatchService.charging ? ", charging" : "")
            onTapped: PhoneSettings.page = "watch"
        }
    }
    SetGroup {
        title: "Devices"; visible: Radios.bluetoothOn
        BluetoothSheet { headed: false; card: false; tones: PhoneLook.plain; width: parent.width }
    }
    SetGroup {
        id: computers
        title: "Computers"
        readonly property var app: DesktopEntries.byId("org.rimeos.Computers")
        SetRow {
            visible: computers.app !== null
            label: "Your computers"; detail: "Paired and controlled in Rime Computers"; arrow: true
            onTapped: MobileState.launch(computers.app, Qt.rect(0, 0, Phone.width, Phone.height))
        }
        SetNote { visible: computers.app === null; text: "Rime Computers is not installed." }
    }
}
