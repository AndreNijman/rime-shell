import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../format.js" as Format

// One request, whole. The answers come after everything there is to read.
AppPage {
    id: root
    property var app: null
    property string computer: ""
    property string approval: ""
    readonly property var item: Format.waiting(Link.computers, Link.asks).find(w => w.computer === root.computer && w.ask.id === root.approval) || null
    title: root.item ? Format.question(root.item.ask.tool) : "Answered"
    subtitle: root.item ? "On " + root.item.machine : ""
    ApprovalCard { width: parent.width; visible: root.item !== null; whole: true; block: root.item !== null && root.item.up; item: root.item; onTold: (ok, m) => ok ? root.app.back() : root.say(m, true) }
    Line { width: parent.width; visible: root.item === null; quiet: true; text: "This is no longer waiting for an answer." }
}
