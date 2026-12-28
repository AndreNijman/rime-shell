import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../format.js" as Format

// The first page: whatever an agent on any computer is waiting to be allowed
// to do, then the computers.
AppPage {
    id: root
    property var app: null
    readonly property var waiting: Format.waiting(Link.computers, Link.asks)
    readonly property var online: Link.computers.filter(c => c.phase === "up")
    readonly property var away: Link.computers.filter(c => c.phase !== "up")
    readonly property bool none: Link.computers.length === 0
    title: "Computers"
    backable: false

    component Computers: Group {
        id: all
        property var list: []
        width: parent.width
        Repeater {
            model: all.list.length
            delegate: Row2 {
                required property int index
                readonly property var c: all.list[index] || ({ name: "", status: {} })
                width: all.width
                label: c.name; detail: Format.computerLine(c); badge: c.needs || 0
                onTapped: root.app.go("ComputerPage", { computer: c.id })
            }
        }
    }

    Questions {
        width: parent.width; shown: root.shown; list: root.waiting
        onOpened: item => root.app.go("ApprovalPage", { computer: item.computer, approval: item.ask.id })
        onTold: (ok, m) => { if (!ok) root.say(m, true) }        // allowed or not, it leaves
    }
    Line { width: parent.width; visible: root.none; quiet: true; text: "None paired yet. Pair one to watch its agents, answer them, use its terminal, or make this phone its touchpad." }
    Section { width: parent.width; visible: root.online.length > 0; text: "Online"; above: root.waiting.length > 0 ? PhoneLook.section - PhoneLook.gap : 0 }
    Computers { visible: root.online.length > 0; list: root.online }
    Section { width: parent.width; visible: root.away.length > 0; text: "Away"; above: root.online.length > 0 ? PhoneLook.section : root.waiting.length > 0 ? PhoneLook.section - PhoneLook.gap : 0 }
    Computers { visible: root.away.length > 0; list: root.away }
    Item { width: 1; height: root.theme.px(root.none ? PhoneLook.pad : PhoneLook.gap) }
    Group {
        width: parent.width
        Row2 { width: parent.width; visible: !root.none; label: "Pair a computer"; onTapped: root.app.go("PairPage") }
        Row2 { width: parent.width; label: "Settings"; onTapped: root.app.go("SettingsPage") }
    }
    bar: [ PillButton { visible: root.none; width: parent.width; strong: true; label: "Pair a computer"; onTapped: root.app.go("PairPage") } ]
}
