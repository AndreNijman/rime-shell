import QtQuick
import "../../../"
import "../../"
import "../../../components/config"

// Firewall in the new look (SettingsLook). It only reads: every change is a
// command that a person runs in a terminal, as in the classic look.
Column {
    id: root
    width: parent ? parent.width : 0
    readonly property string unit: FirewallService.unit
    readonly property bool known: ["active", "activating", "inactive", "failed"].indexOf(root.unit) >= 0
    readonly property bool off: root.unit === "inactive" || root.unit === "failed"

    CfgSection {
        title: ""
        StatusHero {
            art:  !FirewallService.checked || FirewallService.enforcing || root.unit === "activating" ? "wall" : "warn"
            tint: !FirewallService.checked || root.unit === "activating" ? "" : FirewallService.enforcing ? "ok" : "bad"
            title: !FirewallService.checked ? "Checking…"
                 : root.unit === "active" ? "Incoming connections are blocked"
                 : root.unit === "activating" ? "The firewall is starting"
                 : root.unit === "inactive" ? "The firewall is off"
                 : root.unit === "failed" ? "The firewall did not start"
                 : root.unit === "absent" ? "This computer has no firewall" : "The firewall could not be read"
            detail: !FirewallService.checked ? "Reading the rules in force."
                  : root.unit === "active" ? "Only what is listed on this page can be reached from the network."
                  : root.off || root.unit === "absent" ? "Everything on this computer that listens can be reached from the network."
                  : root.unit === "activating" ? "" : FirewallService.statusLine
            CfgButton {
                label: FirewallService.busy ? "Checking…" : "Check again"
                art: "up"
                turning: FirewallService.busy
                enabled: !FirewallService.busy
                onClicked: FirewallService.refresh()
            }
        }
        CfgRow {
            shown: FirewallService.checked && root.off
            label: "Turn it on"
            description: "Rime ships with it on. This needs your password, so run it in a terminal."
            LookCommand { command: FirewallService.startCommand }
        }
        CfgRow {
            label: "See the live rules"
            description: "Run this in a terminal."
            LookCommand { command: FirewallService.readCommand }
        }
    }

    CfgSection {
        title: "Always open"
        shown: FirewallService.alwaysAllowed !== ""
        CfgRow {
            label: SettingsLook.says(FirewallService.alwaysAllowed)
            plainText: true
            description: "Part of the firewall itself. Closing ssh could lock you out of a computer you are working on from afar."
        }
        CfgRow {
            shown: FirewallService.hotspotLine !== ""
            label: "Hotspot"
            description: "This computer shares its connection on " + (FirewallService.status.hotspotLinks || []).join(", ")
                + ". Devices there can ask it for an address and look up names, nothing else."
        }
    }

    CfgSection {
        title: "Opened by you"
        shown: FirewallService.checked
        note: FirewallService.exceptions.length > 0 ? "To close one again, run its command in a terminal." : ""
        CfgRow {
            visible: FirewallService.exceptions.length === 0
            label: FirewallService.status.ok ? "Nothing" : "Not known"
            description: !FirewallService.status.ok ? "The firewall did not say what is open, so this is unknown and not nothing."
                : FirewallService.enforcing ? "You have not opened anything." : "And nothing is blocked while the firewall is off."
        }
        Repeater {
            model: FirewallService.exceptions
            delegate: CfgRow {
                required property var modelData
                label: modelData.name
                plainText: true
                art: modelData.rejected ? "warn" : "link"
                tone: modelData.rejected ? "warn" : ""
                description: modelData.rejected ? "Could not be applied: " + modelData.detail + ". Remove it to clear this."
                                                : modelData.proto + " " + modelData.port
                LookCommand { command: FirewallService.denyCommand(modelData.name) }
            }
        }
    }

    CfgSection {
        title: "Can be opened"
        shown: FirewallService.openable.length > 0
        note: "Named after what they do, so you can still tell in six months. Each one opens on every network."
        Repeater {
            model: FirewallService.openable
            delegate: CfgRow {
                required property var modelData
                label: modelData.name
                plainText: true
                description: SettingsLook.says(modelData.description)
                LookCommand { command: FirewallService.allowCommand(modelData.name) }
            }
        }
    }
}
