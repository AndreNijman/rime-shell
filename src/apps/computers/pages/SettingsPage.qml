import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"

AppPage {
    id: root
    property var app: null
    readonly property int out: root.side - root.theme.px(PhoneLook.edge)       // from the words to the edge of a card
    title: "Settings"
    function change() {
        if (fresh.text !== again.text) return wrong.say("The two new ones are not the same.")
        Link.ask("passcode", { old: old.text, "new": fresh.text }, (ok, m) => {
            old.text = ""; fresh.text = ""; again.text = ""
            if (!ok) return wrong.say(m)
            root.changing = false; root.say(m)
        })
    }
    property bool changing: false
    Section { width: parent.width; above: 0; text: "Touchpad" }
    Card {
        width: parent.width; spacing: root.theme.px(PhoneLook.edge)
        Line { width: parent.width; text: "Speed" }
        TouchSlider {
            width: parent.width; name: "Touchpad speed"
            fill: PhoneLook.pageButton; ink: PhoneLook.pageInk; track: PhoneLook.pageHigh
            value: (Prefs.padSpeed - 0.5) / 2; onMoved: v => Prefs.padSpeed = Math.round((0.5 + 2 * v) * 20) / 20
        }
    }
    Item { width: 1; height: root.theme.px(PhoneLook.gap) }
    Group {
        width: parent.width
        SwitchRow { width: parent.width; on: Prefs.padNatural; label: "Natural scrolling"; detail: "What is under your fingers moves with them"; onTapped: Prefs.padNatural = !Prefs.padNatural }
    }
    Section { width: parent.width; text: "Passcode" }
    Group {
        width: parent.width; visible: !root.changing
        Row2 { width: parent.width; opens: false; label: "Change the passcode"; onTapped: root.changing = true }
    }
    Column {
        width: parent.width; visible: root.changing; spacing: root.theme.px(PhoneLook.gap)
        Field { id: old; onTextChanged: if (text !== "") wrong.why = ""; x: -root.out; width: parent.width + 2 * root.out; secret: true; hint: "The passcode now" }
        Field { id: fresh; x: -root.out; width: parent.width + 2 * root.out; secret: true; hint: "The new one, 8 or more characters" }
        Field { id: again; x: -root.out; width: parent.width + 2 * root.out; secret: true; hint: "The new one again"; onAccepted: root.change() }
        Wrong { id: wrong; topPadding: 0; of: again }
        Row {
            width: parent.width; spacing: root.theme.px(PhoneLook.gap)
            PillButton { width: (parent.width - parent.spacing) / 2; label: "Keep it"; onTapped: root.changing = false }
            PillButton { width: (parent.width - parent.spacing) / 2; strong: true; label: "Change"; enabled: old.text !== "" && fresh.text !== ""; onTapped: root.change() }
        }
    }
    bar: [ PillButton { width: parent.width; label: "Lock now"; onTapped: Link.ask("lock") } ]
}
