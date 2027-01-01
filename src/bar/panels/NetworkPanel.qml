import QtQuick
import "../"
import "../state"
import "../../"

// Wi-Fi, Bluetooth, VPN and hotspot: one panel with a row of tabs. Going from
// one to the other the row stays and only its marker moves.
BarPanel {
    id: root
    panelWidth: root.theme.px(380)
    property Item _keep: null
    focusItem: root._keep || tabs.cell(root.key)

    PanelTabs {
        id: tabs
        width: root.contentWidth
        pages: true
        options: [{ key: "wifi", label: "Wi-Fi" }, { key: "bluetooth", label: "Bluetooth" }, { key: "vpn", label: "VPN" }, { key: "hotspot", label: "Hotspot" }]
        current: root.key
        onPicked: key => {
            root._keep = tabs.cell(key)      // the keys stay on the tab
            BarState.asked = root.screenName
            Popups.networkPage = key
            root._keep = null
        }
    }
    PanelPages {
        width: root.contentWidth
        panel: root
        room: root.maxHeight - root.pad.top - root.pad.bottom - tabs.height - root.gap
        current: root.key
        pages: [{ key: "wifi", file: "WifiPage.qml" }, { key: "bluetooth", file: "BluetoothPage.qml" }, { key: "vpn", file: "VpnPage.qml" }, { key: "hotspot", file: "HotspotPage.qml" }]
    }
}
