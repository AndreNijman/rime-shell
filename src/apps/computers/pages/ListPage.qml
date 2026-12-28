import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../format.js" as Format

// The first page: every computer, and above the thumb whatever an agent on
// any of them is waiting to be allowed to do.
AppPage {
    id: root
    gap: root.theme.px(13)
    property var app: null
    readonly property var waiting: Format.waiting(Link.computers, Link.asks)
    readonly property int online: Link.computers.filter(c => c.phase === "up").length
    title: "Computers"
    subtitle: Link.computers.length === 0 ? "" : root.online + " online"
    backable: false

    Column {
        width: parent.width; spacing: root.theme.px(10); visible: Link.computers.length === 0
        topPadding: root.theme.px(20); bottomPadding: root.theme.px(20)
        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "󰍺"; color: Theme.textTertiary; font.family: Theme.fontIcon; font.pixelSize: root.theme.fs(64) }
        Line { width: parent.width; horizontalAlignment: Text.AlignHCenter; size: 18; strong: true; text: "No computers yet" }
        Line { width: parent.width; horizontalAlignment: Text.AlignHCenter; quiet: true; text: "Pair one to watch its agents, answer them, use its terminal, or make this phone its touchpad." }
    }
    Group {
        id: all
        width: parent.width
        Repeater {
            model: Link.computers.length
            delegate: Row2 {
                required property int index
                readonly property var c: Link.computers[index] || ({ name: "", status: {} })
                width: all.width
                glyph: "󰍹";
                label: c.name; detail: Format.computerLine(c); badge: c.needs || 0
                dim: c.phase !== "up"
                detailInk: c.phase === "refused" ? Theme.danger : PhoneLook.pageSecond
                onTapped: root.app.go("ComputerPage", { computer: c.id })
            }
        }
    }
    Repeater {
        model: root.waiting.length
        delegate: ApprovalCard {
            required property int index
            width: parent.width
            item: root.waiting[index] || null
            onOpened: root.app.go("ApprovalPage", { computer: item.computer, approval: item.ask.id })
            onTold: (ok, m) => root.say(m, !ok)
        }
    }
    bar: [
        PillButton { width: parent.width - more.width - parent.spacing; strong: Link.computers.length === 0; label: "Pair a computer"; onTapped: root.app.go("PairPage") },
        TouchButton { id: more; width: root.theme.px(52); height: width; glyph: "󰒓"; name: "Settings"; fill: PhoneLook.pageRaised; onTapped: root.app.go("SettingsPage") }
    ]
}
