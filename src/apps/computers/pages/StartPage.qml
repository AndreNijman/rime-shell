import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"

// Start an agent: which one, where, and what to do.
AppPage {
    id: root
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
    Line { width: parent.width; visible: root.projects.length === 0; quiet: true; topPadding: root.theme.px(6); text: "This computer has no projects open. Open a folder with an agent there once, and it shows here." }
    Section { width: parent.width; above: 12; visible: root.projects.length > 0; text: "Folder" }
    Group {
        id: folders
        width: parent.width
        Repeater {
            model: root.projects.length
            delegate: Row2 {
                required property int index
                readonly property var p: root.projects[index] || ({})
                width: folders.width; opens: false; mark: p.root === root.at ? "check" : ""
                label: p.name || ""; detail: p.root || ""
                onTapped: root.project = p.root
            }
        }
    }
    Section { width: parent.width; visible: root.agents.length > 0; text: "Agent" }
    Group {
        id: agents
        width: parent.width
        Repeater {
            model: root.agents.length
            delegate: Row2 {
                required property int index
                readonly property var a: root.agents[index] || ({})
                width: agents.width; opens: false; mark: a.agent === root.who ? "check" : ""; label: a.name || ""
                onTapped: root.agent = a.agent
            }
        }
    }
    Item { width: 1; height: root.theme.px(26) }
    Group {
        width: parent.width
        SwitchRow { width: parent.width; on: root.checkpoint; label: "Save a checkpoint first"; detail: "So its changes can be undone"; onTapped: root.checkpoint = !root.checkpoint }
    }
    bar: [
        GrowField { id: prompt; width: parent.width - go.width - parent.spacing; hint: "What should it do?"; anchors.bottom: parent.bottom },
        PillButton { id: go; anchors.bottom: parent.bottom; strong: true; enabled: !root.busy && root.at !== "" && root.who !== ""; label: root.busy ? "Starting…" : "Start"; onTapped: root.start() }
    ]
}
