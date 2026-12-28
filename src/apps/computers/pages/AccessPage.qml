import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"

// The rest of what there is to a computer: lock it, take back what its agents
// were given for good, and remove it.
AppPage {
    id: root
    gap: root.theme.px(13)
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
    property bool sure: false
    title: root.c.name
    subtitle: root.up ? (root.c.relay ? "Connected through the relay" : "Connected directly") : "Not connected"
    onShownChanged: { root.sure = false; if (root.shown) Link.ask("look_here"); Link.ask("near", { computer: root.shown ? root.computer : "" }) }

    Line { width: parent.width; quiet: true; size: 14; visible: root.grants.length + (root.asks.system || []).length > 0; text: "Its agents may always do these. Tap one to take it back." }
    Repeater {
        model: root.grants.length
        delegate: SheetRow {
            required property int index
            readonly property var g: root.grants[index] || ({ project: "" })
            width: parent.width; glyph: "󰄬"; label: g.key || ""; detail: g.project
            onTapped: Link.ask("revoke", { computer: root.computer, project: g.project, key: g.key }, root.told)
        }
    }
    Repeater {
        model: (root.asks.system || []).length
        delegate: SheetRow {
            required property int index
            readonly property var g: root.asks.system[index] || ({ what: [] })
            width: parent.width; glyph: "󰒃"; ink: Theme.warning
            label: g.everything ? "Anything, as administrator" : (g.what || []).join(", "); detail: g.agent || ""
            onTapped: Link.ask("revoke_system", { computer: root.computer, grant: g.id }, root.told)
        }
    }
    // Only once this phone's Rime Remote has said that it is not paired.
    SheetRow { width: parent.width; visible: root.c.joined === false; glyph: "󰒗"; label: "Share with " + root.c.name; detail: "Earbuds, copies and files between the two"
               onTapped: root.app.go("JoinPage", { computer: root.computer }) }
    SheetRow { width: parent.width; visible: root.c.can.lock === true; enabled: root.up; opacity: enabled ? 1 : 0.4; glyph: "󰌾"; label: "Lock " + root.c.name; detail: "It can only be unlocked at its keyboard"
               onTapped: Link.ask("lock_computer", { computer: root.computer }, root.told) }
    SheetRow {
        width: parent.width; glyph: "󰆴"; ink: Theme.danger
        label: root.sure ? "Tap again to remove it" : "Remove from this phone"
        detail: root.sure ? "This phone’s key for it is destroyed" : ""
        onTapped: {
            if (!root.sure) { root.sure = true; return }
            Link.ask("forget", { computer: root.computer }, (ok, m) => ok ? root.app.home() : root.say(m, true))
        }
    }
}
