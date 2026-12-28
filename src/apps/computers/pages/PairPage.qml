import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"

// Pairing: the computer shows a code, a person brings it here.
AppPage {
    id: root
    gap: root.theme.px(13)
    property var app: null
    title: "Pair a computer"
    function pair() {
        Link.ask("pair", { code: code.text.trim() }, (ok, m, e) => {
            if (!ok) return root.say(m, true)
            code.text = ""
            // The other half of having it: a second code, which can wait.
            if (e.computer) root.app.swap("JoinPage", { computer: e.computer })
            else root.app.back()
        })
    }
    Card {
        width: parent.width
        Line { width: parent.width; strong: true; text: "On the computer, run" }
        Rectangle {
            width: parent.width; height: cmd.height + root.theme.px(24); radius: root.theme.px(14); color: PhoneLook.pageRaised
            Line { id: cmd; x: root.theme.px(14); y: root.theme.px(12); width: parent.width - 2 * x; mono: true; size: 14; text: "rime remote pair --text" }
        }
        Line { width: parent.width; quiet: true; text: "It prints one line that starts with apex-remote: and works for three minutes. Copy it to this phone and paste it below. Pair only with a code you made yourself." }
    }
    Item { width: 1; height: root.theme.px(6) }
    Field {
        id: code; width: parent.width; hint: "Pairing code"
        input.inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText | Qt.ImhSensitiveData
        onAccepted: root.pair()
    }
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
