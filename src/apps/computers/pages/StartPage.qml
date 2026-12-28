import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"

// Start an agent: which one, where, and what to do.
AppPage {
    id: root
    gap: root.theme.px(13)
    property var app: null
    property string computer: ""
    readonly property var offers: Link.start[root.computer] || ({ projects: [], agents: [] })
    readonly property var projects: root.offers.projects || []
    readonly property var agents: (root.offers.agents || []).filter(a => a.found)
    property string project: ""
    property string agent: ""
    property bool checkpoint: true
    property bool busy: false
    readonly property string at: root.project || (root.projects[0] || {}).root || ""
    readonly property string who: root.agent || (root.agents[0] || {}).agent || ""
    title: "Start an agent"
    onShownChanged: Link.ask("near", { computer: root.shown ? root.computer : "" })

    function start() {
        root.busy = true
        Link.ask("start", { computer: root.computer, project: root.at, agent: root.who, prompt: prompt.text, checkpoint: root.checkpoint }, (ok, m, e) => {
            root.busy = false
            if (!ok) return root.say(m, true)
            root.app.swap("SessionPage", { computer: root.computer, session: e.session.id, started: e.session.started })
        })
    }
    Line { width: parent.width; visible: root.projects.length === 0; quiet: true; text: "This computer has no projects open. Open a folder with an agent there once, and it shows here." }
    Repeater {
        model: root.projects.length
        delegate: SheetRow {
            required property int index
            readonly property var p: root.projects[index] || ({})
            width: parent.width; glyph: p.root === root.at ? "󰄬" : "󰉋"; strong: p.root === root.at
            label: p.name || ""; detail: p.root || ""
            onTapped: root.project = p.root
        }
    }
    Item { width: 1; height: root.theme.px(6) }
    Flow {
        width: parent.width; spacing: root.theme.px(8)
        Repeater {
            model: root.agents.length
            delegate: PillButton {
                required property int index
                readonly property var a: root.agents[index] || ({})
                label: a.name || ""; strong: a.agent === root.who
                onTapped: root.agent = a.agent
            }
        }
    }
    SheetRow { width: parent.width; glyph: root.checkpoint ? "󰄲" : "󰄱"; label: "Save a checkpoint first"; detail: "So its changes can be undone"; onTapped: root.checkpoint = !root.checkpoint }
    bar: [
        GrowField { id: prompt; width: parent.width - go.width - parent.spacing; hint: "What should it do?"; anchors.bottom: parent.bottom },
        PillButton { id: go; anchors.bottom: parent.bottom; strong: true; enabled: !root.busy && root.at !== "" && root.who !== ""; label: root.busy ? "Starting…" : "Start"; onTapped: root.start() }
    ]
}
