import QtQuick
import Quickshell.Io
import Quickshell.Networking
import "../"
import "../../"
import "system.js" as Sys

Column {
    id: root
    readonly property ThemeSet theme: Phone.theme

    SetGroup {
        // The networks themselves: the same list quick settings opens.
        Item { width: 1; height: root.theme.px(4) }
        WifiSheet { x: root.theme.px(18); width: parent.width - 2 * x; visible: Radios.wifi !== null }
        SetRow { visible: Radios.wifi === null; tappable: false; glyph: "󰤭"; label: "Wi-Fi"; detail: "No Wi-Fi device found" }
    }

    SetGroup {
        SetSwitch {
            glyph: "󰀝"; label: "Airplane mode"; detail: "Turns every radio off"
            on: ShellState.airplane
            onToggled: Radios.toggleAirplane()
        }
    }

    SetGroup {
        title: "Mobile network"
        SetRow {
            tappable: false; glyph: "󰒢"
            label: root.modem === null ? "Looking for a modem" : root.modem.line
            detail: root.modem === null ? "" : root.modem.detail
        }
        SetSwitch {
            visible: root.modem !== null && root.modem.found
            glyph: "󰓅"; label: "Mobile data"; on: root.dataOn
            onToggled: { root.problem = ""; setData.ask(["nmcli", "radio", "wwan", root.dataOn ? "off" : "on"]) }
        }
    }

    SetGroup {
        title: "VPN"
        Repeater {
            model: root.vpns
            SetSwitch {
                required property var modelData
                glyph: "󰦝"; label: modelData.name; on: modelData.active
                enabled: !turn.running
                detail: turn.running && turn.uuid === modelData.uuid ? (modelData.active ? "Disconnecting" : "Connecting") : ""
                onToggled: { root.problem = ""; turn.uuid = modelData.uuid; turn.ask(["nmcli", "connection", modelData.active ? "down" : "up", modelData.uuid]) }
            }
        }
        SetNote { visible: root.vpns.length === 0; text: "No VPN is set up. One added with nmcli shows here." }
        SetNote { wrong: true; text: root.problem }
    }

    property var modem: null
    property bool dataOn: false
    property var vpns: []
    property string problem: ""
    function look() {
        askModem.ask(["mmcli", "-m", "any", "-J"])
        askData.ask(["nmcli", "radio", "wwan"])
        askVpns.ask(["nmcli", "-t", "-f", "UUID,TYPE,ACTIVE,NAME", "connection", "show"])
    }
    Ask { id: askModem; onAnswered: (code, out) => root.modem = Sys.modem(out, code) }
    Ask { id: askData; onAnswered: (code, out) => root.dataOn = code === 0 && out.trim() === "enabled" }
    Ask { id: askVpns; onAnswered: (code, out) => { if (code === 0) root.vpns = Sys.vpns(out) } }
    Ask { id: setData; onAnswered: code => { if (code !== 0) root.problem = "Mobile data did not change"; root.look() } }
    Ask { id: turn; property string uuid: ""; onAnswered: code => { if (code !== 0) root.problem = "The VPN did not change (nmcli ended with " + code + ")"; root.look() } }
    // Asked when the page opens and when NetworkManager says something changed;
    // nothing is asked on a timer.
    Component.onCompleted: root.look()
    Process {
        running: true
        command: ["nmcli", "monitor"]
        stdout: SplitParser { onRead: soon.restart() }
    }
    Timer { id: soon; interval: 300; onTriggered: root.look() }
}
