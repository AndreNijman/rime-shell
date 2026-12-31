import QtQuick
import Quickshell
import "../"
import "../../"
import "../../services/network"

// Every tunnel there is, one switch each, and the switch that ends them all.
// What it does is services/network/VpnLogic.qml.
PanelPage {
    id: root
    VpnLogic { id: vpn; looking: root.looking }
    waiting: !root.asked
    property bool asked: false           // the list has been read once
    Connections { target: vpn; function onLoadingChanged() { if (!vpn.loading) root.asked = true } }
    readonly property var _by: { const by = {}; for (const c of vpn.connections) by[c.name] = c; return by }
    // One NetworkManager brought up that is not WireGuard: shown, not switched.
    readonly property bool foreign: ShellState.vpnActive && ShellState.vpnName !== "" && ShellState.vpnName !== "sing-box" && root._by[ShellState.vpnName] === undefined && !vpn.loading

    PanelHead {
        width: root.contentWidth
        text: "VPN"
        BarGlyphButton {
            icon: "reboot"; label: "Read the list again"
            anchors.verticalCenter: parent.verticalCenter
            onActivated: if (!vpn.loading) vpn.refresh()
        }
    }
    PanelList {
        id: list
        width: root.contentWidth
        most: Math.min(root.theme.px(400), root.room - root.theme.px(32) - kill.height - 2 * root.gap)
        Repeater {
            model: ScriptModel { values: vpn.connections.map(c => c.name) }
            PanelRow {
                id: row
                required property string modelData
                readonly property var it: root._by[row.modelData] || ({ active: false, busy: false })
                width: list.width
                icon: "vpn"; label: row.modelData
                on: row.it.active; busy: row.it.busy; act: false
                sub: row.busy ? (row.it.active ? "Disconnecting" : "Connecting") : row.it.active ? "Connected" : "Off"
                tail: PanelSwitch {
                    anchors.verticalCenter: parent.verticalCenter
                    label: row.modelData; checked: row.it.active !== row.it.busy; interactive: !row.it.busy
                    onToggled: v => { if (v) vpn.connect(row.modelData); else vpn.disconnect(row.modelData) }
                }
            }
        }
        PanelRow {
            width: list.width
            visible: root.foreign
            icon: "vpn"; label: ShellState.vpnName; sub: "Connected outside this list"
            on: true; act: false
        }
        PanelRow {
            id: box
            width: list.width
            icon: "globe"; label: "sing-box"
            on: vpn.sbActive; busy: vpn.sbBusy; act: false
            sub: vpn.sbBusy ? (vpn.sbActive ? "Disconnecting" : "Connecting")
               : vpn.sbActive ? "Connected" + (vpn.sbEgress !== "" ? ", " + vpn.sbEgress : "") : "VLESS and Reality tunnel, off"
            tail: PanelSwitch {
                anchors.verticalCenter: parent.verticalCenter
                label: "sing-box"; checked: vpn.sbActive !== vpn.sbBusy; interactive: !vpn.sbBusy
                onToggled: v => { if (v) vpn.sbConnect(); else vpn.sbDisconnect() }
            }
        }
    }
    PanelNote {
        width: root.contentWidth
        visible: vpn.connections.length === 0
        text: !root.asked ? "Looking for connections" : "No WireGuard connections are saved."
    }
    PanelOption {
        id: kill
        width: root.contentWidth
        label: "Kill switch"
        sub: "Ends every VPN at once. It does not block the network."
        checked: vpn.killSwitch
        onToggled: vpn.toggleKillSwitch()
    }
}
