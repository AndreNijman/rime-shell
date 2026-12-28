import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"

// Pairing: the computer shows a code, a person brings it here.
AppPage {
    id: root
    property var app: null
    readonly property int out: root.side - root.theme.px(PhoneLook.edge)       // from the words to the edge of a card
    title: "Pair a computer"
    function pair() {
        Link.ask("pair", { code: code.text.trim() }, (ok, m, e) => {
            if (!ok) return wrong.say(m)
            code.text = ""
            // The other half of having it: a second code, which can wait.
            if (e.computer) root.app.swap("JoinPage", { computer: e.computer })
            else root.app.back()
        })
    }
    ToRun { width: parent.width; lead: "On the computer, run"; command: "rime remote pair --text"
            after: "It prints one line that starts with apex-remote: and works for three minutes. Copy it to this phone and paste it below. Pair only with a code you made yourself." }
    Item { width: 1; height: root.theme.px(PhoneLook.gap) }
    Field {
        id: code; x: -root.out; width: parent.width + 2 * root.out; hint: "Pairing code"
        input.inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText | Qt.ImhSensitiveData
        onAccepted: root.pair()
    }
    Wrong { id: wrong; of: code }
    bar: [
        PillButton { id: paste; label: "Paste"; onTapped: { code.input.selectAll(); code.input.paste() } },
        PillButton {
            width: parent.width - paste.width - parent.spacing; strong: true
            enabled: code.text.trim() !== "" && !Link.pairing
            label: Link.pairing ? "Pairing…" : "Pair"
            onTapped: root.pair()
        }
    ]
}
