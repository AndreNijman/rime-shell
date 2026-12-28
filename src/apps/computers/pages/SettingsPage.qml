import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"

AppPage {
    id: root
    gap: root.theme.px(13)
    property var app: null
    title: "Settings"
    function change() {
        if (fresh.text !== again.text) return root.say("The two new ones are not the same.", true)
        Link.ask("passcode", { old: old.text, "new": fresh.text }, (ok, m) => {
            root.told(ok, m)
            old.text = ""; fresh.text = ""; again.text = ""
            if (ok) root.changing = false
        })
    }
    property bool changing: false
    Line { width: parent.width; quiet: true; size: 14; text: "Touchpad speed" }
    TouchSlider {
        width: parent.width; name: "Touchpad speed"; glyph: "󰟸"
        value: (Prefs.padSpeed - 0.5) / 2; onMoved: v => Prefs.padSpeed = Math.round((0.5 + 2 * v) * 20) / 20
    }
    SheetRow { width: parent.width; glyph: Prefs.padNatural ? "󰄲" : "󰄱"; label: "Natural scrolling"; detail: "What is under your fingers moves with them"; onTapped: Prefs.padNatural = !Prefs.padNatural }
    SheetRow { width: parent.width; visible: !root.changing; glyph: "󰌋"; label: "Change the passcode"; onTapped: root.changing = true }
    Card {
        width: parent.width; visible: root.changing
        Field { id: old; width: parent.width; secret: true; hint: "The passcode now" }
        Field { id: fresh; width: parent.width; secret: true; hint: "The new one, 8 or more characters" }
        Field { id: again; width: parent.width; secret: true; hint: "The new one again"; onAccepted: root.change() }
        Row {
            width: parent.width; spacing: root.theme.px(8)
            PillButton { width: (parent.width - parent.spacing) / 2; label: "Keep it"; onTapped: root.changing = false }
            PillButton { width: (parent.width - parent.spacing) / 2; strong: true; label: "Change"; enabled: old.text !== "" && fresh.text !== ""; onTapped: root.change() }
        }
    }
    bar: [ PillButton { width: parent.width; label: "Lock now"; onTapped: Link.ask("lock") } ]
}
