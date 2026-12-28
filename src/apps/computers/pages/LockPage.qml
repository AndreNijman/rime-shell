import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"

// The passcode: chosen the first time, asked for after that. It opens this
// phone's keys, which are sealed with it and useless without it.
AppPage {
    id: root
    gap: root.theme.px(PhoneLook.gap)
    property var app: null
    readonly property int out: root.side - root.theme.px(PhoneLook.edge)       // from the words to the edge of a card
    readonly property bool first: Link.vault === "none"
    readonly property bool gone: Link.vault === "gone"
    property bool busy: false
    property bool erasing: false
    title: "Computers"
    subtitle: gone ? "" : first ? "Choose a passcode" : "Locked"
    backable: false
    onShownChanged: if (shown && !gone) code.input.forceActiveFocus()

    function go() {
        if (root.busy) return
        if (root.first && code.text.length < 8) return wrong.say("Use at least 8 characters.")
        if (root.first && code.text !== again.text) return wrong.say(again.text === "" ? "Type it a second time." : "The two are not the same.")
        if (code.text === "") return
        root.busy = true
        const secret = code.text
        Link.ask(root.first ? "create" : "unlock", { passcode: secret }, (ok, message) => {
            root.busy = false; code.text = ""; again.text = ""
            if (!ok) wrong.say(message)
        })
    }

    Line { width: parent.width; visible: root.gone; text: "The part that talks to your computers stopped." }
    Note { width: parent.width; visible: root.gone; text: "Nothing you were doing is still waiting to happen." }
    Line {
        width: parent.width; visible: root.first; quiet: true
        text: "It keeps the keys to your computers sealed on this phone. If you forget it, the only way on is to pair again."
        bottomPadding: root.theme.px(PhoneLook.gap)
    }
    Field {
        id: code
        onTextChanged: if (text !== "") wrong.why = ""
        x: -root.out; width: parent.width + 2 * root.out; visible: !root.gone; secret: true
        hint: root.first ? "Passcode, 8 or more characters" : "Passcode"
        onAccepted: root.first ? again.input.forceActiveFocus() : root.go()
    }
    Field { id: again; x: -root.out; width: parent.width + 2 * root.out; visible: root.first; secret: true; hint: "The same again"; onAccepted: root.go() }
    Wrong { id: wrong; topPadding: 0; visible: why !== "" && !root.gone; of: again }
    Card {
        width: parent.width; visible: root.erasing && !root.first && !root.gone
        Line { width: parent.width; size: PhoneLook.text.heading; text: "Start again without the passcode?" }
        Note { width: parent.width; text: "This phone forgets every computer. Remove it on each one too, then pair again." }
        Row {
            width: parent.width; spacing: root.theme.px(PhoneLook.gap)
            PillButton { width: (parent.width - parent.spacing) / 2; label: "Keep them"; onTapped: root.erasing = false }
            PillButton { width: (parent.width - parent.spacing) / 2; danger: true; label: "Forget them"; onTapped: { root.erasing = false; Link.ask("erase", {}, root.told) } }
        }
    }
    bar: [
        PillButton { visible: root.gone; width: parent.width; strong: true; label: "Start it again"; onTapped: Link.restart() },
        PillButton { id: forgot; visible: !root.first && !root.gone && !root.erasing; label: "Forgot it"; onTapped: root.erasing = true },
        PillButton {
            visible: !root.gone; strong: true
            width: parent.width - (forgot.visible ? forgot.width + parent.spacing : 0)
            enabled: !root.busy && code.text !== ""
            label: root.busy ? "Checking…" : root.first ? "Set passcode" : "Unlock"
            onTapped: root.go()
        }
    ]
}
