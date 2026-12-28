import QtQuick
import "../../kit"
import "../"
import "../../clock"
import "../../../"
import "../../../mobile"
import "../../../services"
import "../calendar.js" as Cal

// When it starts or ends, on two wheels.
AppPage {
    id: root
    property var app: null
    property string what: "start"
    readonly property var d: root.app ? root.app.draft : null
    readonly property bool h24: Time.use24h
    title: "Time"
    onAppChanged: root.put()
    // The wheels to where the time is.
    function put() { const m = Cal.minutes(root.app.draft[root.what]); hour.set(Math.floor(m / 60)); minute.set(m % 60); root.live = true }
    property bool live: false
    function turned() {
        if (!root.live || !root.d) return
        const m = hour.value * 60 + minute.value
        if (m === Cal.minutes(root.d[root.what])) return
        root.app.set(root.what === "start" ? Cal.starts(root.d, Cal.at(Cal.first(root.d), m)) : Cal.ends(root.d, m))
    }
    Item { width: 1; height: root.theme.px(6) }
    WordChoice {
        at: root.what; size: 23
        words: root.d ? [{ id: "start", label: "Starts " + Cal.clock(root.d.start, root.h24) }, { id: "end", label: "Ends " + Cal.clock(root.d.end, root.h24) }] : []
        onChosen: id => { root.live = false; root.what = id; root.put() }
    }
    Item { width: 1; height: root.theme.px(30) }
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: root.theme.px(6)
        Wheel { id: hour; many: 24; name: "Hour"; words: i => root.h24 ? String(i).padStart(2, "0") : String(i % 12 || 12); onValueChanged: root.turned() }
        TallDigits { anchors.verticalCenter: parent.verticalCenter; height: root.theme.px(62); wide: height * 0.48; stroke: height * 0.11; gap: height * 0.075; text: ":"; ink: PhoneLook.pageInk }
        Wheel { id: minute; many: 60; name: "Minute"; onValueChanged: root.turned() }
        PillButton { visible: !root.h24; anchors.verticalCenter: parent.verticalCenter; width: root.theme.px(72); label: hour.value < 12 ? "AM" : "PM"; onTapped: hour.set((hour.value + 12) % 24) }
    }
    bar: PillButton { width: parent.width; strong: true; label: "Done"; onTapped: root.back() }
}
