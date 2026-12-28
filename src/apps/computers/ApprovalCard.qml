import QtQuick
import "../kit"
import "../../"
import "../../mobile"

// One thing an agent wants to do, and the two answers. What it would run is
// shown as it is. When there is more than fits, the card says so and the only
// way to allow it is to open it and see the whole.
Card {
    id: root
    property var item: null             // Format.waiting()'s entry
    property bool whole: false
    readonly property var ask: root.item ? root.item.ask : ({})
    readonly property bool cut: !root.whole && args.truncated
    // A card that has just arrived, or just changed, under a finger already
    // on its way down is not answered by it.
    property bool settled: false
    signal opened()
    signal told(bool ok, string message)

    readonly property string _key: root.item ? root.item.key : ""
    on_KeyChanged: { root.settled = false; wait.restart() }
    Component.onCompleted: wait.restart()
    Timer { id: wait; interval: 700; onTriggered: root.settled = true }

    function answer(verb) {
        if (!root.settled || root.ask.deciding) return
        Link.ask(verb, { computer: root.item.computer, approval: root.ask.id, fingerprint: root.ask.fingerprint }, (ok, m) => root.told(ok, m))
    }

    Row {
        width: parent.width; spacing: Phone.theme.px(8)
        Rectangle { width: Phone.theme.px(10); height: width; radius: width / 2; color: Theme.attention; anchors.verticalCenter: parent.verticalCenter }
        Line { width: parent.width - x; text: root.item ? "An agent on " + root.item.machine + " is asking" : ""; size: 14; quiet: true; elide: Text.ElideRight; wrapMode: Text.NoWrap }
    }
    Line { width: parent.width; text: root.ask.tool || ""; size: 18; strong: true; mono: true; wrapMode: Text.WrapAnywhere }
    Rectangle {
        width: parent.width; height: args.height + Phone.theme.px(20)
        visible: args.text !== ""
        radius: Phone.theme.px(14); color: PhoneLook.pageRaised
        Line {
            id: args
            x: Phone.theme.px(12); y: Phone.theme.px(10); width: parent.width - 2 * x
            text: root.ask.args || ""; size: 13; mono: true; wrapMode: Text.WrapAnywhere
            maximumLineCount: root.whole ? 100000 : 7; elide: root.whole ? Text.ElideNone : Text.ElideRight
        }
    }
    Line { width: parent.width; visible: text !== ""; text: root.ask.summary ? "The agent says: " + root.ask.summary : ""; quiet: true; size: 14; maximumLineCount: root.whole ? 1000 : 3; elide: Text.ElideRight }
    Line { width: parent.width; visible: root.whole && text !== ""; text: (root.ask.scopes || []).length ? "Needs: " + root.ask.scopes.join(", ") : ""; quiet: true; size: 14 }
    Line { width: parent.width; visible: root.whole && text !== ""; text: (root.ask.reasons || []).join("\n"); quiet: true; size: 14 }
    Item { width: 1; height: Phone.theme.px(2) }
    Row {
        width: parent.width; spacing: Phone.theme.px(8)
        enabled: root.settled && !root.ask.deciding && root.item !== null && root.item.up
        PillButton {
            width: (parent.width - parent.spacing) / 2
            label: root.ask.deciding === "deny" ? "Denying…" : "Don’t allow"
            onTapped: root.answer("deny")
        }
        PillButton {
            width: (parent.width - parent.spacing) / 2; strong: true
            label: root.cut ? "Read all of it" : root.ask.deciding === "allow" ? "Allowing…" : "Allow once"
            onTapped: root.cut ? root.opened() : root.answer("approve")
        }
    }
}
