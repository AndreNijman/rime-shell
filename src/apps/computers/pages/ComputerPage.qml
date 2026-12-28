import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../format.js" as Format

// One computer: what it is asking, what this phone can be to it, its agents.
AppPage {
    id: root
    property var app: null
    property string computer: ""
    readonly property var c: Link.computer(root.computer) || ({ name: "", phase: "off", can: {}, status: {} })
    readonly property bool up: root.c.phase === "up"
    readonly property var asks: Link.asks[root.computer] || ({ approvals: [], requests: [], grants: {}, system: [] })
    readonly property var waiting: Format.waiting([root.c], Link.asks)
    readonly property var sessions: Format.sorted(Link.sessions[root.computer])
    readonly property var latest: root.up ? Format.latest(root.sessions) : null
    property real now: Date.now()
    title: root.c.name
    subtitle: root.up ? Format.upper(Format.condition(root.c).join(", ")) : Format.computerLine(root.c)
    onShownChanged: Link.ask("near", { computer: root.shown ? root.computer : "" })
    Timer { interval: 30000; repeat: true; running: root.shown; onTriggered: root.now = Date.now() }
    Connections { target: Link; function onSessionsChanged() { root.now = Date.now() } }

    Line {
        width: parent.width; visible: text !== ""; quiet: true; bottomPadding: root.theme.px(PhoneLook.pad)
        text: root.c.phase === "refused" ? "It was removed there, or its Rime was set up again. Remove it here, then pair it again." : root.up || root.c.phase === "connecting" ? "" : root.c.detail || ""
    }
    Questions {
        width: parent.width; shown: root.shown; named: false; list: root.waiting
        onOpened: item => root.app.go("ApprovalPage", { computer: item.computer, approval: item.ask.id })
        onTold: (ok, m) => { if (!ok) root.say(m, true) }        // allowed or not, it leaves
    }
    Column {
        width: parent.width; spacing: root.theme.px(PhoneLook.gap); bottomPadding: (root.asks.requests || []).length > 0 ? spacing : 0
        Repeater {
            model: (root.asks.requests || []).length
            delegate: Card {
                id: card
                required property int index
                readonly property var r: root.asks.requests[index] || ({})
                width: parent.width
                Line { width: parent.width; size: PhoneLook.text.small; quiet: true; text: (card.r.agent || "Something") + " needs an administrator" }
                Line { width: parent.width; size: PhoneLook.text.card; text: (card.r.effect || "Something") + "?" }
                Note { width: parent.width; visible: text !== ""; text: card.r.reason ? "The agent says: " + card.r.reason : "" }
                Line { width: parent.width; size: PhoneLook.text.small; text: "Only someone at " + root.c.name + " can answer this." }
            }
        }
    }
    Group {
        width: parent.width
        Row2 { width: parent.width; label: "Touchpad"; detail: root.up && root.c.can.touchpad !== true ? "Not on this computer" : ""
               enabled: root.up && root.c.can.touchpad === true; dim: !enabled; opens: enabled; onTapped: root.app.go("PadPage", { computer: root.computer }) }
        Row2 { width: parent.width; label: "Terminal"; detail: root.latest ? root.latest.name : root.up ? "No agent running" : ""
               enabled: root.latest !== null; dim: !enabled; opens: enabled
               onTapped: root.app.go("TermPage", { computer: root.computer, session: root.latest.id, started: root.latest.started }) }
        Row2 { width: parent.width; label: "Manage " + root.c.name; onTapped: root.app.go("AccessPage", { computer: root.computer }) }
    }
    Section { width: parent.width; text: "Agents"; visible: root.up || root.sessions.length > 0 }
    Note { width: parent.width; visible: root.up && root.sessions.length === 0; text: "None have run here yet." }
    Group {
        id: agents
        width: parent.width
        Repeater {
            model: root.sessions.length
            delegate: Row2 {
                required property int index
                readonly property var s: root.sessions[index] || ({ name: "" })
                width: agents.width
                label: s.name; detail: Format.sessionLine(s, root.now)
                dim: !s.live || !root.up
                onTapped: root.app.go("SessionPage", { computer: root.computer, session: s.id, started: s.started })
            }
        }
    }
    bar: [
        PillButton { visible: root.up; width: parent.width; strong: true; glyph: "plus"; name: label; label: "Start an agent"; onTapped: root.app.go("StartPage", { computer: root.computer }) },
        PillButton { visible: !root.up && root.c.phase !== "connecting" && root.c.phase !== "refused"; width: parent.width; strong: true; label: "Try now"; onTapped: Link.ask("retry", { computer: root.computer }) }
    ]
}
