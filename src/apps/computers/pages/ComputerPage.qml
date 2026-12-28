import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../format.js" as Format

// One computer: what it is asking, its agents, and what else it can do.
AppPage {
    id: root
    gap: root.theme.px(13)
    property var app: null
    property string computer: ""
    readonly property var c: Link.computer(root.computer) || ({ name: "", phase: "off", can: {}, status: {} })
    readonly property bool up: root.c.phase === "up"
    readonly property var asks: Link.asks[root.computer] || ({ approvals: [], requests: [], grants: {}, system: [] })
    readonly property var waiting: Format.waiting([root.c], Link.asks)
    readonly property var sessions: Format.sorted(Link.sessions[root.computer])
    readonly property int access: Object.keys(root.asks.grants || {}).length + (root.asks.system || []).length
    property real now: Date.now()
    title: root.c.name
    subtitle: Format.computerLine(root.c)
    onShownChanged: Link.ask("near", { computer: root.shown ? root.computer : "" })
    Timer { interval: 30000; repeat: true; running: root.shown; onTriggered: root.now = Date.now() }
    Connections { target: Link; function onSessionsChanged() { root.now = Date.now() } }

    Card {
        width: parent.width; visible: !root.up && root.c.phase !== "connecting"
        Line { width: parent.width; strong: true; text: root.c.phase === "refused" ? "This computer no longer accepts this phone" : "Can’t reach " + root.c.name }
        Line { width: parent.width; quiet: true; visible: text !== ""
               text: root.c.phase === "refused" ? "It was removed there, or its Rime was set up again. Remove it here and pair again." : root.c.detail || "" }
        Row {
            width: parent.width; spacing: root.theme.px(8)
            PillButton { width: (parent.width - parent.spacing) / 2; label: "Remove"; onTapped: root.app.go("AccessPage", { computer: root.computer }) }
            PillButton { width: (parent.width - parent.spacing) / 2; strong: true; label: "Try now"; onTapped: Link.ask("retry", { computer: root.computer }) }
        }
    }
    Line { width: parent.width; visible: root.up && root.sessions.length === 0; quiet: true; horizontalAlignment: Text.AlignHCenter; text: "No agents have run here yet."; topPadding: root.theme.px(24); bottomPadding: root.theme.px(24) }
    Group {
        id: agents
        width: parent.width
        Repeater {
            model: root.sessions.length
            delegate: Row2 {
                required property int index
                readonly property var s: root.sessions[index] || ({ name: "", tone: "subtext" })
                width: agents.width
                glyph: s.agent === "Command" ? "󰆍" : "󰚩"
                label: s.name; detail: Format.sessionLine(s, root.now); badge: s.needs && s.live ? 1 : 0
                dim: !s.live || !root.up
                detailInk: s.live && s.tone !== "subtext" && !s.paused ? Theme[s.tone] : PhoneLook.pageSecond
                onTapped: root.app.go("SessionPage", { computer: root.computer, session: s.id, started: s.started })
            }
        }
    }
    Repeater {
        model: (root.asks.requests || []).length
        delegate: Card {
            id: card
            required property int index
            readonly property var r: root.asks.requests[index] || ({})
            width: parent.width
            Line { width: parent.width; strong: true; text: card.r.effect || "" }
            Line { width: parent.width; quiet: true; text: (card.r.agent || "Something") + " needs an administrator for this" + (card.r.reason ? ": " + card.r.reason : ".") }
            Line { width: parent.width; size: 14; color: Theme.warning; text: "Only someone at " + root.c.name + " can answer it." }
        }
    }
    Repeater {
        model: root.waiting.length
        delegate: ApprovalCard {
            required property int index
            width: parent.width
            item: root.waiting[index] || null
            onOpened: root.app.go("ApprovalPage", { computer: root.computer, approval: item.ask.id })
            onTold: (ok, m) => root.say(m, !ok)
        }
    }
    bar: [
        TouchButton { id: padButton; width: root.theme.px(52); height: width; glyph: "󰟸"; name: "Use this phone as its touchpad"; fill: PhoneLook.pageRaised
                      enabled: root.up && root.c.can.touchpad === true; onTapped: root.app.go("PadPage", { computer: root.computer }) },
        TouchButton { id: moreButton; width: root.theme.px(52); height: width; glyph: "󰒓"; name: "More about this computer"; fill: PhoneLook.pageRaised
                      onTapped: root.app.go("AccessPage", { computer: root.computer }) },
        PillButton { width: parent.width - 2 * padButton.width - 2 * parent.spacing; strong: true; enabled: root.up; label: "Start an agent"
                     onTapped: root.app.go("StartPage", { computer: root.computer }) }
    ]
}
