import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../words.js" as Words

// Yours: what is on the phone that did not come with Rime, the old of it first.
AppPage {
    id: root
    property var app: null
    property bool checking: false
    title: "Yours"
    backable: false
    function cards(kind, all) { return Object.keys(all || {}).map(id => Object.assign({ kind: kind, id: id, summary: "", fit: "", "with": "" }, all[id])) }
    readonly property var everything: Store.state.jobs.find(j => j.id === "" && j.kind === "flathub") || null
    readonly property var here: root.cards("flathub", Store.state.installed).concat(root.cards("android", Store.android.installed)).sort((a, b) => a.name.localeCompare(b.name))
    readonly property var updates: Store.updates
    readonly property var old: root.here.filter(a => Words.waits(a, Store.state))
    readonly property var fresh: root.here.filter(a => !Words.waits(a, Store.state))
    readonly property var parts: root.updates.find(u => u.id === "") || null
    readonly property bool busy: Store.state.jobs.some(j => j.act === "update" && j.step !== "failed")

    function updateAll() {
        if (Store.state.updates.length > 0) Store.ask("update", { kind: "flathub", id: "", name: "Updates" })
        for (const u of Store.android.updates || []) Store.ask("update", { kind: "android", id: u.id, name: u.name })
    }
    function show(a) { root.app.go("AppInfoPage", { card: { kind: a.kind, id: a.id, name: a.name, icon: a.icon, summary: "", fit: "", "with": "" } }) }
    function about(a) { return [a.version || "", Words.size(a.size)].filter(t => t !== "").join(", ") || (a.kind === "android" ? "Android app" : "") }

    Card {
        width: parent.width; visible: root.here.length === 0
        Line { width: parent.width; size: 21; strong: true; text: "Nothing added yet" }
        Line { width: parent.width; quiet: true; size: 15; text: "Apps you get from here show up on this page. The ones that came with Rime are updated with it." }
    }
    Card {
        width: parent.width; visible: root.everything !== null
        Line { width: parent.width; strong: true; text: Words.step(root.everything) }
        Progress { width: parent.width; visible: root.everything !== null && root.everything.step !== "failed"; value: root.everything ? root.everything.done : 0 }
        Line { width: parent.width; visible: text !== ""; size: 15; color: Theme.danger; text: root.everything ? root.everything.error : "" }
    }
    Group {
        id: olds
        width: parent.width
        Repeater {
            model: root.old
            AppRow { required property var modelData; width: olds.width; app: modelData; detail: root.about(modelData); onTapped: root.show(modelData) }
        }
        Row2 { width: parent.width; visible: root.parts !== null; leads: false; glyph: "box"; column: 52; label: root.parts ? root.parts.name : ""; detail: "Used by several apps, updated with the rest" }
    }
    Section { width: parent.width; visible: root.fresh.length > 0 && root.updates.length > 0; text: "Up to date" }
    Group {
        id: news
        width: parent.width
        Repeater {
            model: root.fresh
            AppRow { required property var modelData; width: news.width; app: modelData; leads: true; mark: Words.standing(modelData, Store.state) === "here" ? "" : Words.mark(modelData, Store.state)
                     detail: root.about(modelData); onTapped: root.show(modelData) }
        }
    }
    Note { width: parent.width; visible: Store.state.free > 0; text: Words.size(Store.state.free) + " free" }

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
