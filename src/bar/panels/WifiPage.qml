import QtQuick
import Quickshell
import "../"
import "../../"
import "../../services/network"
import "../icons.js" as Icons

// The networks in reach: join one, leave or forget the one in use, or name one
// that does not show itself. What it does is services/network/WifiLogic.qml.
PanelPage {
    id: root
    WifiLogic { id: net; looking: root.looking }
    readonly property bool there: net.present && net.wifiEnabled
    onShownChanged: if (!root.shown) hidden.open = false

    // By name, so that a scan does not build a line anew somebody is typing in.
    readonly property var _by: { const by = {}; for (const n of net.networks) by[n.ssid] = n; return by }
    readonly property var _names: (net.current ? [net.current.ssid] : []).concat(net.available.map(n => n.ssid))

    PanelHead {
        width: root.contentWidth
        text: "Wi-Fi"
        BarGlyphButton {
            icon: "reboot"; label: net.scanning ? "Looking for networks" : "Look for networks again"
            visible: root.there
            anchors.verticalCenter: parent.verticalCenter
            onActivated: net.scan(true)
        }
        BarGlyphButton {
            icon: "sliders"; label: "Edit saved networks"
            anchors.verticalCenter: parent.verticalCenter
            onActivated: { Popups.closeAll(); net.openSettings() }
        }
        PanelSwitch {
            label: "Wi-Fi"; checked: net.wifiEnabled; interactive: net.present
            anchors.verticalCenter: parent.verticalCenter
            onToggled: v => net.setWifiEnabled(v)
        }
    }

    PanelNote {
        width: root.contentWidth; big: true
        visible: text !== ""
        busy: root.there && net.networks.length === 0 && net.scanning
        text: !net.present ? "No Wi-Fi adapter found"
            : !net.wifiEnabled ? "Wi-Fi is off"
            : net.networks.length > 0 ? "" : net.scanning ? "Looking for networks" : "No networks found"
    }

    PanelList {
        id: list
        visible: root.there && net.networks.length > 0
        width: root.contentWidth
        most: Math.min(root.theme.px(400), root.room - root.theme.px(32) - hidden.height - 2 * root.gap)
        Repeater {
            model: ScriptModel { values: root._names }
            PanelRow {
                id: row
                required property string modelData
                readonly property var  it: root._by[row.modelData] || ({ ssid: row.modelData, signal: 0, secured: false, inUse: false, enterprise: false })
                readonly property bool forgetting: net.forgetSsid === row.modelData
                readonly property bool asking: !row.it.inUse && net.expandSsid === row.modelData
                readonly property bool bad: net.refused === row.modelData
                width: list.width
                label: row.modelData
                on: row.it.inUse
                act: !row.it.inUse
                busy: net.connectingTo === row.modelData
                open: row.forgetting || row.asking
                art: Icons.wifi(row.it.signal > 66 ? 3 : row.it.signal > 33 ? 2 : 1, false)
                warns: row.bad && !row.busy
                sub: row.busy ? "Connecting" : row.it.inUse ? "Connected"
                   : row.bad ? "Could not connect. Check the password"
                   : net.needsPassword[row.modelData] ? (row.it.enterprise ? "Needs a user name and password" : "Needs password")
                   : row.it.enterprise ? "Secured, with a user name" : row.it.secured ? "Secured" : "Open"
                spoken: row.label + ", " + row.sub + ", signal " + row.it.signal + "%"
                onActivated: {
                    if (row.busy) return
                    net.forgetSsid = ""; hidden.open = false
                    if (row.asking) net.expandSsid = ""
                    else net.connectFirst(row.modelData)
                }
                onDismissed: { net.expandSsid = ""; net.forgetSsid = "" }
                function join() {
                    if (secret.text === "" || row.it.enterprise && user.text === "") return
                    if (row.it.enterprise) net.connectEnterprise(row.modelData, user.text, secret.text)
                    else net.connectWithPassword(row.modelData, secret.text)
                    row.focusIt()
                }
                onAskingChanged: {
                    secret.forget()
                    if (!row.asking) user.forget()
                    else if (root.shown) Qt.callLater(() => { if (row.asking) (row.it.enterprise && user.text === "" ? user : secret).focusIt() })
                }

                tail: [
                    PanelButton {
                        visible: row.it.inUse
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Disconnect"; label: "Disconnect from " + row.modelData
                        onActivated: { net.disconnect(); root.panel.forceActiveFocus() }
                    },
                    BarGlyphButton {
                        id: forget
                        visible: row.it.inUse
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "trash"; label: "Forget " + row.modelData
                        onActivated: { const was = row.forgetting; net.expandSsid = ""; hidden.open = false; net.forgetSsid = was ? "" : row.modelData }
                    }
                ]

                PanelField { id: user; visible: row.asking && row.it.enterprise; width: parent.width; label: "User name"; spoken: "User name for " + row.modelData; onAccepted: secret.focusIt() }
                Row {
                    visible: row.asking
                    width: parent.width; spacing: root.theme.px(8)
                    PanelField { id: secret; width: parent.width - join.width - parent.spacing; label: "Password"; spoken: "Password for " + row.modelData; secret: true; onAccepted: row.join() }
                    PanelButton { id: join; anchors.verticalCenter: parent.verticalCenter; text: "Connect"; tone: "go"; interactive: secret.text !== "" && (!row.it.enterprise || user.text !== ""); onActivated: row.join() }
                }
                PanelAnswer {
                    visible: row.forgetting
                    width: parent.width
                    text: "Forget this network?"; yes: "Forget"; about: row.modelData
                    onCancelled: { net.forgetSsid = ""; forget.forceActiveFocus(Qt.TabFocusReason) }
                    onConfirmed: { net.forget(row.modelData); root.panel.forceActiveFocus() }
                }
            }
        }
    }

    PanelRow {
        id: hidden
        visible: root.there
        width: root.contentWidth
        icon: "plus"; label: "Other network"
        readonly property bool bad: net.refused !== "" && root._by[net.refused] === undefined
        busy: net.connectingTo !== "" && root._by[net.connectingTo] === undefined
        warns: hidden.bad && !hidden.busy
        sub: hidden.busy ? "Connecting" : hidden.bad ? "Could not connect. Check the name and password" : "One that does not show its name"
        onActivated: { hidden.open = !hidden.open; if (hidden.open) { net.expandSsid = ""; net.forgetSsid = ""; name.focusIt() } }
        onDismissed: hidden.open = false
        onOpenChanged: if (!hidden.open) { name.forget(); key.forget() }
        function join() {
            if (name.text === "" || key.text !== "" && key.text.length < 8) return
            net.connectHidden(name.text, key.text)
            hidden.open = false; hidden.focusIt()
        }
        PanelField { id: name; width: parent.width; label: "Network name"; maximumLength: 32; onAccepted: key.focusIt() }
        Row {
            width: parent.width; spacing: root.theme.px(8)
            PanelField { id: key; width: parent.width - joinHidden.width - parent.spacing; label: "Password"; spoken: "Password for the other network"; hint: "Password, if it has one"; secret: true; onAccepted: hidden.join() }
            PanelButton { id: joinHidden; anchors.verticalCenter: parent.verticalCenter; text: "Connect"; tone: "go"; interactive: name.text !== "" && (key.text === "" || key.text.length >= 8); onActivated: hidden.join() }
        }
    }
}
