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
    property var found: null            // null before anything was asked
    title: "Search"
    onAppChanged: field.input.forceActiveFocus()
    function look() {
        const text = field.text.trim()
        if (text === "") { root.found = null; return }
        CalendarService.ask("search", { text: text }, (ok, m) => { if (text === field.text.trim()) { root.found = ok ? m.events : []; if (!ok) root.say(m.why, true) } })
    }
    Timer { id: wait; interval: 180; onTriggered: root.look() }
    Item { width: 1; height: root.theme.px(14) }
    Repeater {
        id: hits
        model: root.found || []
        RuledRow {
            required property var modelData
            required property int index
            readonly property bool past: root.app !== null && modelData.end < root.app.now
            width: parent.width; leads: true; opens: false; under: index === hits.count - 1
            text: modelData.title || "Untitled"
            detail: root.app ? [Cal.days(modelData, root.app.today), Cal.when(modelData, Cal.first(modelData), Time.use24h), modelData.place].filter(w => w).join(", ") : ""
            onTapped: { root.app.rest(); root.app.go("EventPage", { ref: modelData.id, brief: modelData }) }
        }
    }
    Note { width: parent.width; visible: root.found !== null && root.found.length === 0; size: PhoneLook.text.row; text: "Nothing with those words in the last year or the next" }
    bar: Field { id: field; width: parent.width; hint: "Name, place or notes"; glyph: "search"; onTextChanged: wait.restart(); onAccepted: { wait.stop(); root.look(); root.app.rest() } }
}
