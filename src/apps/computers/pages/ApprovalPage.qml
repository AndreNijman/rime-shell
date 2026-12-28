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
    Item { width: 1; height: root.theme.px(6) }
    ApprovalCard { width: parent.width; visible: root.item !== null; whole: true; item: root.item; onTold: (ok, m) => root.say(m, !ok) }
    Line { width: parent.width; visible: root.item === null; quiet: true; text: "This is no longer waiting for an answer." }
}
