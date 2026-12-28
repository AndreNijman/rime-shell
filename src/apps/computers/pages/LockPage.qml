import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"

// The passcode: chosen the first time, asked for after that. It opens this
// phone's keys, which are sealed with it and useless without it.
AppPage {
    id: root
    gap: root.theme.px(13)
    property var app: null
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
        if (root.first && code.text.length < 8) return root.say("Use at least 8 characters.", true)
        if (root.first && code.text !== again.text) return root.say(again.text === "" ? "Type it a second time." : "The two are not the same.", true)
        if (code.text === "") return
        root.busy = true
        const secret = code.text
        Link.ask(root.first ? "create" : "unlock", { passcode: secret }, (ok, message) => {
            root.busy = false; code.text = ""; again.text = ""
            root.told(ok, message)
        })
    }

    Card {
        width: parent.width
        visible: root.gone
        Line { width: parent.width; strong: true; text: "The part that talks to your computers stopped" }
        Line { width: parent.width; quiet: true; text: "Nothing you were doing is still waiting to happen." }
        PillButton { width: parent.width; strong: true; label: "Start it again"; onTapped: Link.restart() }
    }
    Line {
        width: parent.width; visible: root.first; quiet: true
        text: "It keeps the keys to your computers sealed on this phone. If you forget it, the only way on is to pair again."
        bottomPadding: root.theme.px(8)
    }
    Field {
        id: code
        width: parent.width; visible: !root.gone; secret: true
        hint: root.first ? "Passcode, 8 or more characters" : "Passcode"
        onAccepted: root.first ? again.input.forceActiveFocus() : root.go()
    }
    Item { width: 1; height: root.theme.px(4) }
    Field { id: again; width: parent.width; visible: root.first; secret: true; hint: "The same again"; onAccepted: root.go() }
    Card {
        width: parent.width; visible: root.erasing && !root.first && !root.gone
        Line { width: parent.width; strong: true; text: "Start again without the passcode?" }
        Line { width: parent.width; quiet: true; text: "This phone forgets every computer. Remove it on each one too, then pair again." }
        Row {
            width: parent.width; spacing: root.theme.px(8)
            PillButton { width: (parent.width - parent.spacing) / 2; label: "Keep them"; onTapped: root.erasing = false }
            PillButton { width: (parent.width - parent.spacing) / 2; danger: true; label: "Forget them"; onTapped: { root.erasing = false; Link.ask("erase", {}, root.told) } }
        }
    }
    bar: [
        PillButton { visible: !root.first && !root.gone && !root.erasing; label: "Forgot it"; onTapped: root.erasing = true },
        PillButton {
            visible: !root.gone; strong: true
            width: parent.width - (parent.children[0].visible ? parent.children[0].width + parent.spacing : 0)
            enabled: !root.busy && code.text !== ""
            label: root.busy ? "Checking…" : root.first ? "Set passcode" : "Unlock"
            onTapped: root.go()
        }
    ]
}
