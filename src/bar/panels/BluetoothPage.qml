import QtQuick
import Quickshell
import Quickshell.Bluetooth
import "../"
import "../../"
import "../../popups"
import "../../services"
import "../../services/network"
import "../../services/earbuds"
import "../icons.js" as Icons
import "art.js" as Art

// The devices: connect, pair (with a PIN where one is asked for), remove, and
// earbuds' own settings. What it does is services/network/BluetoothLogic.qml.
PanelPage {
    id: root
    BluetoothLogic { id: bt; looking: root.looking }
    waiting: root.there && !bt.asked && bt.allDevices.length === 0
    readonly property bool there: bt.present && bt.btPowered
    onShownChanged: if (!root.shown) { bt.pairingMac = ""; bt.removeMac = "" }

    readonly property var _by: { const by = {}; for (const d of bt.allDevices) by[d.mac] = d; return by }
    readonly property var _macs: bt.paired.filter(d => d.connected).concat(bt.paired.filter(d => !d.connected), bt.available).map(d => d.mac)
    readonly property var _charge: {
        const by = {}
        for (const d of Bluetooth.devices.values) if (d.batteryAvailable) by[d.address] = Math.round(d.battery * 100)
        return by
    }
    function _art(kind) {
        return kind === "speaker" ? Art.ART.speaker : kind === "mouse" ? Art.ART.mouse : kind === "watch" ? Art.ART.watch
             : Icons.icon({ headphone: "headphones", keyboard: "keyboard", phone: "phone", laptop: "screen", tv: "screen", gamepad: "game" }[kind] || "bluetooth")
    }

    PanelHead {
        width: root.contentWidth
        text: "Bluetooth"
        BarGlyphButton {
            icon: "sliders"; label: "Bluetooth manager"
            anchors.verticalCenter: parent.verticalCenter
            onActivated: { Popups.closeAll(); bt.openSettings() }
        }
        PanelSwitch {
            label: "Bluetooth"; checked: bt.btPowered && bt.present; interactive: bt.present
            anchors.verticalCenter: parent.verticalCenter
            onToggled: v => bt.setPower(v)
        }
    }
    PanelNote {
        width: root.contentWidth; big: true
        visible: text !== ""
        text: !bt.present ? "No Bluetooth adapter found" : !bt.btPowered ? "Bluetooth is off" : bt.allDevices.length === 0 && !bt.scanning ? (bt.asked ? "No devices yet" : "Looking for devices") : ""
    }

    PanelList {
        id: list
        visible: root.there && bt.allDevices.length + buds.height > 0
        width: root.contentWidth
        most: Math.min(root.theme.px(440), root.room - root.theme.px(32) - find.height - 2 * root.gap)

        BarCard {
            id: buds
            visible: ears.visible
            width: list.width
            height: visible ? implicitHeight : 0
            EarbudsPanel { id: ears; width: parent.width; looking: root.shown }
        }
        Repeater {
            model: ScriptModel { values: root._macs }
            PanelRow {
                id: row
                required property string modelData
                readonly property var  it: root._by[row.modelData] || ({ mac: row.modelData, name: row.modelData, paired: false, connected: false, iconType: "default" })
                readonly property bool typing: bt.pairingMac === row.modelData
                readonly property bool removing: bt.removeMac === row.modelData
                readonly property var  charge: root._charge[row.modelData]
                width: list.width
                label: row.it.name
                on: row.it.connected
                art: root._art(row.it.iconType)
                busy: bt.actionMac === row.modelData || bt.removingMac === row.modelData || Earbuds.moving && Earbuds.address === row.modelData
                open: row.typing || row.removing
                sub: bt.removingMac === row.modelData ? "Removing" : row.busy ? (row.it.connected ? "Disconnecting" : row.it.paired ? "Connecting" : "Pairing")
                   : row.it.connected ? "Connected" + (row.charge !== undefined ? ", " + row.charge + "%" : "")
                   : row.it.paired ? "Not connected" : "New"
                function press() {
                    if (row.busy) return
                    bt.removeMac = ""; bt.pairingMac = ""
                    if (row.it.connected) bt.disconnect(row.modelData)
                    else if (row.it.paired) bt.connect(row.modelData)
                    else bt.pair(row.modelData, "")
                }
                readonly property string _verb: row.it.connected ? "Disconnect" : row.it.paired ? "Connect" : "Pair"
                spoken: row.label + ", " + row.sub + ". " + row._verb
                onActivated: row.press()
                onDismissed: { bt.pairingMac = ""; bt.removeMac = "" }
                onTypingChanged: { pin.forget(); if (row.typing) Qt.callLater(() => { if (row.typing) pin.focusIt() }) }

                tail: [
                    PanelButton {
                        visible: !row.busy
                        anchors.verticalCenter: parent.verticalCenter
                        text: row._verb; label: row._verb + " " + row.label
                        onActivated: { row.press(); row.focusIt() }
                    },
                    BarGlyphButton {
                        visible: !row.it.paired
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "lock"; label: "Pair " + row.label + " with a PIN"
                        onActivated: { bt.removeMac = ""; bt.pairingMac = row.typing ? "" : row.modelData }
                    },
                    BarGlyphButton {
                        id: remove
                        visible: row.it.paired
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "trash"; label: "Remove " + row.label
                        onActivated: { bt.pairingMac = ""; bt.removeMac = row.removing ? "" : row.modelData }
                    }
                ]
                Row {
                    visible: row.typing
                    width: parent.width; spacing: root.theme.px(8)
                    function go() { bt.pair(row.modelData, pin.text); row.focusIt() }
                    PanelField { id: pin; width: parent.width - pairIt.width - parent.spacing; label: "PIN"; hint: "PIN shown on the device"; maximumLength: 8; onAccepted: parent.go() }
                    PanelButton { id: pairIt; anchors.verticalCenter: parent.verticalCenter; text: "Pair"; label: "Pair " + row.label; tone: "go"; onActivated: parent.go() }
                }
                PanelAnswer {
                    visible: row.removing
                    width: parent.width
                    text: "Remove this device?"; yes: "Remove"; about: row.label
                    onCancelled: { bt.removeMac = ""; remove.forceActiveFocus(Qt.TabFocusReason) }
                    onConfirmed: { bt.remove(row.modelData); row.focusIt() }
                }
            }
        }
    }
    PanelRow {
        id: find
        visible: root.there
        width: root.contentWidth
        icon: "plus"
        label: bt.scanning ? "Looking for devices" : "Pair a new device"
        sub: bt.scanning ? "Press to stop" : "Make it visible first"
        busy: bt.scanning
        onActivated: bt.startScan()
    }
}
