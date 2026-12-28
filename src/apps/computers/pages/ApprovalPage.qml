import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../format.js" as Format

// One request, whole. The answers come after everything there is to read.
AppPage {
    id: root
    gap: root.theme.px(13)
    property var app: null
    property string computer: ""
    property string approval: ""
    readonly property var item: Format.waiting(Link.computers, Link.asks).find(w => w.computer === root.computer && w.ask.id === root.approval) || null
    title: "Allow this?"
    ApprovalCard { width: parent.width; visible: root.item !== null; whole: true; item: root.item; onTold: (ok, m) => root.say(m, !ok) }
    Line { width: parent.width; visible: root.item === null; text: "This is no longer waiting for an answer."; quiet: true; horizontalAlignment: Text.AlignHCenter; topPadding: root.theme.px(80) }
}
