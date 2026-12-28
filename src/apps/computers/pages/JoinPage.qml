import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"

// This phone as one of the Rime computers: six digits the computer shows. The
// phone's own Rime Remote does the pairing and keeps it.
AppPage {
    id: root
    gap: root.theme.px(13)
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
            if (!ok) return root.say(m, true)
            root.app.back()
        })
    }
    Card {
        width: parent.width
        Line { width: parent.width; strong: true; text: "On " + root.c.name + ", run" }
        Rectangle {
            width: parent.width; height: cmd.height + root.theme.px(24); radius: root.theme.px(14); color: PhoneLook.pageRaised
            Line { id: cmd; x: root.theme.px(14); y: root.theme.px(12); width: parent.width - 2 * x; mono: true; size: 12; text: "rime remote computers add --show-code" }
        }
        Line { width: parent.width; quiet: true; text: "It shows six digits for two minutes. They work once, so a wrong digit means a new code. Both have to be on the same network." }
    }
    Item { width: 1; height: root.theme.px(6) }
    Field {
        id: code; width: parent.width; hint: "Six digits"
        input.inputMethodHints: Qt.ImhDigitsOnly | Qt.ImhNoPredictiveText | Qt.ImhSensitiveData
        input.maximumLength: 7
        onAccepted: root.join()
    }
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
