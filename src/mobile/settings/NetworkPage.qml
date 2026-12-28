import QtQuick
import "../"
import "../../"

Column {
    width: parent ? parent.width : 0
    SetGroup {
        SetSwitch {
            visible: Radios.wifi !== null
            label: "Wi-Fi"; on: Radios.wifiOn
            onToggled: Radios.toggleWifi()
        }
        SetRow { visible: Radios.wifi === null; tappable: false; label: "Wi-Fi"; fault: true; detail: "Rime found no Wi-Fi in this phone" }
    }
    // The networks themselves: the same list Controls opens.
    SetGroup { title: "Networks"; visible: Radios.wifi !== null; WifiSheet { headed: false; tones: PhoneLook.plain; width: parent.width } }
}
