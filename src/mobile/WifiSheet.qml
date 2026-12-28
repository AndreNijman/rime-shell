import QtQuick
import Quickshell
import Quickshell.Networking
import "../"

// The networks in reach. It scans only while it is open.
Column {
    id: root
    property var tones: PhoneLook.paper      // or PhoneLook.panel
    property bool headed: true               // its name and its switch, above the list
    readonly property ThemeSet theme: Phone.theme
    property var asking: null       // the network whose password is being typed
    property string problem: ""
    spacing: root.theme.px(6)

    readonly property var networks: {
        if (!Radios.wifiOn) return []
        return Radios.wifi.networks.values.filter(n => n.name !== "")
            .sort((a, b) => (b.connected - a.connected) || (b.known - a.known) || b.signalStrength - a.signalStrength)
    }
    function locked(n) { return n.security !== WifiSecurityType.Open && n.security !== WifiSecurityType.Owe }
    function pick(n) {
        root.problem = ""
        if (n.connected) { n.disconnect(); return }
        if (n.known || !root.locked(n)) { root.asking = null; root.watching = n; n.connect(); return }
        root.asking = n
        psk.text = ""
        psk.forceActiveFocus()
    }
    function join() {
        if (!root.asking || psk.text.length < 8) return
        root.watching = root.asking
        root.asking.connectWithPsk(psk.text)
        psk.text = ""
        root.asking = null
    }
    property var watching: null
    Connections {
        target: root.watching
        ignoreUnknownSignals: true
        function onConnectionFailed(reason) {
            const n = root.watching
            root.problem = "Could not join " + n.name + ": " + ConnectionFailReason.toString(reason)
            if (reason === ConnectionFailReason.NoSecrets || reason === ConnectionFailReason.WifiAuthTimeout) root.asking = n
        }
    }

    // `scannerEnabled` is a switch on the device: put back when this closes.
    Component.onCompleted: if (Radios.wifi) Radios.wifi.scannerEnabled = true
    Component.onDestruction: if (Radios.wifi) Radios.wifi.scannerEnabled = false

    SheetTitle { visible: root.headed; tones: root.tones; width: parent.width; text: "Wi-Fi"; switchable: true; on: Radios.wifiOn; onToggled: Radios.toggleWifi() }
    Text {
        visible: text !== ""
        width: parent.width; wrapMode: Text.Wrap
        text: root.problem !== "" ? root.problem : !Radios.wifiOn ? "Wi-Fi is off" : root.networks.length === 0 ? "Looking for networks" : ""
        color: root.problem !== "" ? (root.tones.flat ? root.tones.strong : Theme.danger) : root.tones.second
        font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.small)
    }

    Column {
        width: parent.width
        visible: root.asking !== null
        spacing: root.theme.px(10)
        Text {
            text: root.asking ? "Password for " + root.asking.name : ""; textFormat: Text.PlainText
            color: root.tones.ink; font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.plain)
        }
        Rectangle {
            width: parent.width; height: root.theme.px(52); radius: root.theme.px(root.tones.flat ? PhoneLook.corner.control : PhoneLook.corner.row); color: root.tones.off
            border.width: psk.activeFocus ? root.theme.px(2) : 0; border.color: root.tones.on
            TextInput {
                id: psk
                anchors { fill: parent; leftMargin: root.theme.px(16); rightMargin: root.theme.px(16) }
                verticalAlignment: TextInput.AlignVCenter; clip: true
                echoMode: TextInput.Password
                inputMethodHints: Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
                color: root.tones.ink; selectionColor: root.tones.on; selectedTextColor: root.tones.inkOn
                font.family: PhoneLook.font; font.pixelSize: root.theme.fs(PhoneLook.text.entry)
                Accessible.role: Accessible.EditableText
                Accessible.name: "Wi-Fi password"
                Accessible.passwordEdit: true
                onAccepted: root.join()
            }
        }
        Row {
            anchors.right: parent.right
            spacing: root.theme.px(8)
            TouchButton { label: "Cancel"; ink: root.tones.ink; radius: join.radius; onTapped: root.asking = null }
            TouchButton { id: join; label: "Join"; radius: root.tones.flat ? root.theme.px(PhoneLook.corner.control) : height / 2; enabled: psk.text.length >= 8; fill: root.tones.on; ink: root.tones.inkOn; onTapped: root.join() }
        }
    }

    ListView {
        visible: root.asking === null
        width: parent.width
        interactive: !root.tones.flat
        height: root.tones.flat ? contentHeight : Math.min(contentHeight, Phone.height * 0.5)
        clip: true
        model: ScriptModel { values: root.networks }
        delegate: SheetRow {
            tones: root.tones
            required property var modelData
            width: ListView.view.width
            strong: modelData.connected
            glyph: strip.wifiGlyph(modelData.signalStrength)
            label: modelData.name
            detail: modelData.connected ? "Connected" : modelData.stateChanging ? "Connecting"
                  : modelData.known ? "Saved, hold to forget" : root.locked(modelData) ? "Needs a password" : "Open"
            onTapped: root.pick(modelData)
            onHeld: if (modelData.known) modelData.forget()
        }
    }
    StatusRow { id: strip; visible: false }
}
