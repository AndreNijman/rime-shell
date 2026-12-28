import QtQuick
import "../kit"
import "../../"
import "../../mobile"
import "format.js" as Format

// One thing an agent wants to do, and the two answers. What it would run is
// shown as it is, and the question is worded here, never by the agent. When
// there is more than fits, the block says so and the only way to allow it is to
// open it and see the whole.
Card {
    id: root
    property var item: null             // Format.waiting()'s entry
    property bool named: true         // say which computer asks
    property bool whole: false
    readonly property var ask: root.item ? root.item.ask : ({})
    readonly property bool cut: !root.whole && args.truncated
    // A block that has just arrived, or just changed, under a finger already
    // on its way down is not answered by it.
    property bool settled: false
    signal opened()
    signal told(bool ok, string message)

    // It is not where it was, or not what it was.
    function unsettle() { root.settled = false; wait.restart() }
    Behavior on color { ColorAnimation { duration: Motion.softLeave } }

    readonly property string _key: root.item ? root.item.key : ""
    on_KeyChanged: root.unsettle()
    Component.onCompleted: wait.restart()
    Timer { id: wait; interval: 700; onTriggered: root.settled = true }

    function answer(verb) {
        if (!root.settled || root.ask.deciding) return
        Link.ask(verb, { computer: root.item.computer, approval: root.ask.id, fingerprint: root.ask.fingerprint }, (ok, m) => root.told(ok, m))
    }

    Line { width: parent.width; visible: !root.whole && root.named; text: root.item ? root.item.machine : ""; size: PhoneLook.text.small; quiet: true; on: root.inks; elide: Text.ElideRight; wrapMode: Text.NoWrap }
    Line { width: parent.width; visible: !root.whole; text: Format.question(root.ask.tool); size: PhoneLook.text.card; on: root.inks; wrapMode: Text.Wrap }
    Line {
        id: args
        width: parent.width; visible: text !== ""
        text: root.ask.args || ""; size: PhoneLook.text.small; mono: true; on: root.inks; wrapMode: Text.WrapAnywhere
        maximumLineCount: root.whole ? 100000 : 7; elide: root.whole ? Text.ElideNone : Text.ElideRight
    }
    Note { width: parent.width; on: root.inks; visible: text !== ""; text: root.ask.summary ? "The agent says: " + root.ask.summary : ""; maximumLineCount: root.whole ? 1000 : 3; elide: Text.ElideRight }
    Note { width: parent.width; on: root.inks; visible: root.whole; text: "Tool: " + (root.ask.tool || "") }
    Note { width: parent.width; on: root.inks; visible: root.whole && text !== ""; text: (root.ask.scopes || []).length ? "Needs: " + root.ask.scopes.join(", ") : "" }
    Note { width: parent.width; on: root.inks; visible: root.whole && text !== ""; text: (root.ask.reasons || []).join("\n") }
    Item { width: 1; height: Phone.theme.px(PhoneLook.tight) }
    // It comes back softly, and goes at once.
    component Answer: PillButton {
        id: one
        width: (parent.width - parent.spacing) / 2
        Behavior on opacity { enabled: one.enabled; NumberAnimation { duration: Motion.softLeave } }
        Behavior on fill { enabled: one.enabled; ColorAnimation { duration: Motion.softLeave } }
        Behavior on ink { enabled: one.enabled; ColorAnimation { duration: Motion.softLeave } }
    }
    Row {
        width: parent.width; spacing: Phone.theme.px(PhoneLook.gap)
        enabled: root.settled && !root.ask.deciding && root.item !== null && root.item.up
        Answer {
            on: root.inks
            label: root.ask.deciding === "deny" ? "Denying…" : "Don’t allow"
            onTapped: root.answer("deny")
        }
        Answer {
            on: root.inks; strong: true
            label: root.cut ? "Read all of it" : root.ask.deciding === "allow" ? "Allowing…" : "Allow once"
            onTapped: root.cut ? root.opened() : root.answer("approve")
        }
    }
}
