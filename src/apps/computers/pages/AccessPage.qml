import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"

// The rest of what there is to a computer: lock it, take back what its agents
// were given for good, and remove it.
AppPage {
    id: root
    property var app: null
    property string computer: ""
    readonly property var c: Link.computer(root.computer) || ({ name: "", can: {}, phase: "off" })
    readonly property bool up: root.c.phase === "up"
    readonly property var asks: Link.asks[root.computer] || ({ grants: {}, system: [] })
    readonly property var grants: {
        const out = []
        const g = root.asks.grants || {}
        for (const p in g) for (const k of g[p]) out.push({ project: p, key: k })
        return out
    }
    readonly property var system: root.asks.system || []
    property bool sure: false
    title: "Manage " + root.c.name
    subtitle: root.up ? (root.c.relay ? "Connected through the relay" : "Connected directly") : "Not connected"
    onShownChanged: { root.sure = false; if (root.shown) Link.ask("look_here"); Link.ask("near", { computer: root.shown ? root.computer : "" }) }

    component Back: PillButton {
        property string what: ""
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        small: true; label: "Take back"; name: "Take back " + what
    }
    Section { width: parent.width; above: 0; visible: root.grants.length + root.system.length > 0; text: "Its agents may always" }
    Group {
        id: always
        width: parent.width
        Repeater {
            model: root.grants.length
            delegate: Row2 {
                required property int index
                readonly property var g: root.grants[index] || ({ project: "" })
                width: always.width; leads: false; label: g.key || ""; detail: g.project
                ending: Back { what: g.key || ""; onTapped: Link.ask("revoke", { computer: root.computer, project: g.project, key: g.key }, root.told) }
            }
        }
        Repeater {
            model: root.system.length
            delegate: Row2 {
                required property int index
                readonly property var g: root.system[index] || ({ what: [] })
                width: always.width; leads: false
                label: g.everything ? "Anything, as administrator" : (g.what || []).join(", "); detail: g.agent || ""
                ending: Back { what: label; onTapped: Link.ask("revoke_system", { computer: root.computer, grant: g.id }, root.told) }
            }
        }
    }
    Item { width: 1; height: root.theme.px(always.implicitHeight > 0 ? PhoneLook.section : 0) }
    Group {
        width: parent.width
        // Only once this phone's Rime Remote has said that it is not paired.
        Row2 { width: parent.width; visible: root.c.joined === false; label: "Share with " + root.c.name; detail: "Earbuds, copies and files between the two"
               onTapped: root.app.go("JoinPage", { computer: root.computer }) }
        Row2 { width: parent.width; visible: root.c.can.lock === true; enabled: root.up; dim: !root.up; opens: false; label: "Lock " + root.c.name; detail: "It can only be unlocked at its keyboard"
               onTapped: Link.ask("lock_computer", { computer: root.computer }, root.told) }
        Row2 {
            width: parent.width; opens: false
            label: root.sure ? "Tap again to remove it" : "Remove from this phone"
            detail: root.sure ? "This phone’s key for it is destroyed" : ""
            onTapped: {
                if (!root.sure) { root.sure = true; return }
                Link.ask("forget", { computer: root.computer }, (ok, m) => ok ? root.app.home() : root.say(m, true))
            }
        }
    }
}
