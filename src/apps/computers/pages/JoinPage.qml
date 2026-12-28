import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../format.js" as Format

// This phone as one of the Rime computers: six digits the computer shows. The
// phone's own Rime Remote does the pairing and keeps it.
AppPage {
    id: root
    property var app: null
    property string computer: ""
    readonly property var c: Link.computer(root.computer) || ({ name: "the computer" })
    readonly property string digits: code.text.replace(/[^0-9]/g, "")
    title: "Share with " + root.c.name
    subtitle: "Earbuds, copies and files between the two"
    function join() {
        if (root.digits.length !== 6 || Link.joining) return
        Link.ask("join", { computer: root.computer, code: root.digits }, (ok, m) => {
            code.text = ""
            if (!ok) return wrong.say(Format.joinRefused(m, root.c.name))
            root.app.back()
        })
    }
    ToRun { width: parent.width; topPadding: root.theme.px(6); lead: "On " + root.c.name + ", run"; command: "rime remote computers add --show-code"; size: 15
            after: "It shows six digits for two minutes. They work once, so a wrong digit means a new code. Both have to be on the same network." }
    Item { width: 1; height: root.theme.px(20) }
    Field {
        id: code; width: parent.width; hint: "Six digits"
        input.inputMethodHints: Qt.ImhDigitsOnly | Qt.ImhNoPredictiveText | Qt.ImhSensitiveData
        input.maximumLength: 7
        onAccepted: root.join()
    }
    Wrong { id: wrong; of: code }
    bar: [
        PillButton { id: later; label: "Not now"; onTapped: root.app.back() },
        PillButton {
            width: parent.width - later.width - parent.spacing; strong: true
            enabled: root.digits.length === 6 && !Link.joining
            label: Link.joining ? "Pairing…" : "Pair"
            onTapped: root.join()
        }
    ]
}
