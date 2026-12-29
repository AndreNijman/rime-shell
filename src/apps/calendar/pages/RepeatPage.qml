import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../../../services"
import "../calendar.js" as Cal

AppPage {
    id: root
    property var app: null
    readonly property var d: root.app ? root.app.draft : null
    title: "Repeat"
    Item { width: 1; height: root.theme.px(14) }
    Repeater {
        model: root.d ? (root.d.repeats || root.d.repeat === "custom" ? ["custom"] : []).concat(Object.keys(Cal.REPEATS)) : []
        RuledRow {
            required property string modelData
            readonly property bool on: root.d !== null && root.d.repeat === modelData
            width: parent.width; tall: 64; leads: true; opens: false
            text: modelData === "custom" ? root.d.repeats || "As it is" : Cal.REPEATS[modelData]
            Accessible.checked: on
            onTapped: root.app.set({ repeat: modelData, until: modelData === "" ? "" : root.d.until })
            Symbol { visible: parent.parent.on; anchors { right: parent.right; verticalCenter: parent.verticalCenter } glyph: "check" }
        }
    }
    RuledRow {
        width: parent.width; under: true; visible: root.d !== null && root.d.repeat !== ""
        WordChoice {
            anchors.verticalCenter: parent.verticalCenter
            at: root.d !== null && root.d.until !== ""
            words: [{ id: false, label: "For ever" }, { id: true, label: root.d && root.d.until ? "Until " + Cal.repeat({ repeat: "daily", until: root.d.until }, root.app.today).split(" until ")[1] : "Until a day" }]
            onChosen: id => { if (id) root.app.go("DayPage", { what: "until" }); else root.app.set({ until: "" }) }
        }
    }
    bar: PillButton { width: parent.width; strong: true; label: "Done"; onTapped: root.back() }
}
