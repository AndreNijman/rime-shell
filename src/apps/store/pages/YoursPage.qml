import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../words.js" as Words

// What is on the phone that did not come with Rime, and what of it is old.
AppPage {
    id: root
    property var app: null
    property bool checking: false
    title: "Your apps"
    subtitle: Words.size(Store.state.free) + " free"
    readonly property var flathub: Object.keys(Store.state.installed).map(id => Object.assign({ kind: "flathub", id: id, summary: "", fit: "", "with": "" }, Store.state.installed[id]))
    readonly property var droid: Object.keys(Store.android.installed || {}).map(id => Object.assign({ kind: "android", id: id, summary: "", fit: "", "with": "" }, Store.android.installed[id]))
    readonly property var here: root.flathub.concat(root.droid).sort((a, b) => a.name.localeCompare(b.name))
    readonly property var updates: Store.updates
    readonly property var everything: Store.state.jobs.find(j => j.id === "" && j.kind === "flathub") || null
    readonly property bool busy: Store.state.jobs.some(j => j.act === "update" && j.step !== "failed")

    function updateAll() {
        if (Store.state.updates.length > 0) Store.ask("update", { kind: "flathub", id: "", name: "Updates" })
        for (const u of Store.android.updates || []) Store.ask("update", { kind: "android", id: u.id, name: u.name })
    }

    Column {
        width: parent.width; visible: root.here.length === 0; spacing: root.theme.px(10); topPadding: root.theme.px(20); bottomPadding: root.theme.px(20)
        Line { width: parent.width; horizontalAlignment: Text.AlignHCenter; size: 18; strong: true; text: "Nothing added yet" }
        Line { width: parent.width; horizontalAlignment: Text.AlignHCenter; quiet: true; text: "Apps you get from here show up on this page. The ones that came with Rime are updated with it." }
    }
    Repeater {
        model: root.here
        AppRow { required property var modelData; width: parent.width; app: modelData; detail: [modelData.version || "", Words.size(modelData.size)].filter(t => t !== "").join(", ") || (modelData.kind === "android" ? "Android app" : "")
                 mark: Words.standing(modelData, Store.state) === "here" ? "" : Words.mark(modelData, Store.state)
                 onTapped: root.app.go("AppInfoPage", { card: { kind: modelData.kind, id: modelData.id, name: modelData.name, icon: modelData.icon, summary: "", fit: "", "with": "" } }) }
    }
    Card {
        width: parent.width; visible: root.updates.length > 0 || root.everything !== null
        Line { width: parent.width; strong: true; text: root.everything ? Words.step(root.everything) : root.updates.length + (root.updates.length === 1 ? " update" : " updates") }
        Progress { width: parent.width; visible: root.everything !== null && root.everything.step !== "failed"; value: root.everything ? root.everything.done : 0 }
        Line { width: parent.width; visible: text !== ""; color: Theme.danger; text: root.everything ? root.everything.error : "" }
        Line { width: parent.width; quiet: true; size: 14; maximumLineCount: 3; elide: Text.ElideRight; text: root.updates.map(u => u.name).join(", ") }
    }
    bar: [
        PillButton {
            visible: root.updates.length > 0 || root.busy; width: parent.width; strong: !root.busy
            label: root.busy ? "Cancel" : "Update " + (root.updates.length === 1 && root.updates[0].id !== "" ? root.updates[0].name : "all")
            onTapped: if (root.busy) Store.state.jobs.filter(j => j.act === "update").forEach(j => Store.act("cancel", j)); else root.updateAll()
        },
        PillButton {
            visible: root.updates.length === 0 && !root.busy; width: parent.width; enabled: !root.checking; label: root.checking ? "Looking" : "Look for updates"
            onTapped: { root.checking = true; Store.ask("refresh", {}, (ok, m) => { root.checking = false; root.say(ok ? (Store.updates.length === 0 ? "Everything is up to date" : "") : m, !ok) }) }
        }
    ]
}
