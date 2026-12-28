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
    signal seek()                       // the search field was tapped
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
    // A second line only where it says something: what an update brings, or that
    // the app is Android's.
    function about(a) {
        const u = root.updates.find(u => u.id === a.id)
        return u && u.version ? "Version " + u.version : a.kind === "android" ? "Android app" : ""
    }

    Column {
        width: parent.width; visible: root.here.length === 0; topPadding: root.theme.px(10); spacing: root.theme.px(6)
        Line { width: parent.width; size: PhoneLook.text.strong; weight: 700; text: "Nothing added yet" }
        Line { width: parent.width; quiet: true; size: PhoneLook.text.entry; text: "Apps you get from here show up on this page. The ones that came with Rime are updated with it." }
    }
    Section {
        width: parent.width; visible: root.updates.length > 0 || root.busy; above: 20
        text: root.updates.length === 1 ? "1 update" : root.updates.length + " updates"
        action: root.busy ? "Cancel" : root.updates.length > 1 || root.old.length === 0 ? "Update all" : ""
        onTapped: if (root.busy) Store.state.jobs.filter(j => j.act === "update").forEach(j => Store.act("cancel", j)); else root.updateAll()
    }
    Column {
        width: parent.width; visible: root.everything !== null; spacing: root.theme.px(8); topPadding: root.theme.px(8); bottomPadding: root.theme.px(12)
        Line { width: parent.width; quiet: root.everything !== null && root.everything.step !== "failed"; color: quiet ? PhoneLook.pageSecond : PhoneLook.appAccent; text: Words.step(root.everything) }
        Progress { width: parent.width; visible: root.everything !== null && root.everything.step !== "failed"; value: root.everything ? root.everything.done : 0 }
        Line { width: parent.width; visible: text !== ""; size: PhoneLook.text.plain; text: root.everything ? root.everything.error : "" }
        PillButton { visible: root.everything !== null && root.everything.step === "failed"; plain: true; label: "OK"; onTapped: Store.act("cancel", root.everything) }
    }
    Group {
        id: olds
        width: parent.width
        Repeater {
            model: root.old
            AppRow { required property var modelData; width: olds.width; app: modelData; held: root.everything !== null; detail: root.about(modelData); onTapped: root.show(modelData) }
        }
        Row2 { width: parent.width; visible: root.parts !== null; leads: false; label: root.parts ? root.parts.name : ""; detail: "Used by several apps" }
    }
    Section { width: parent.width; visible: root.fresh.length > 0; text: "Up to date"; above: root.updates.length > 0 ? 34 : 20 }
    Group {
        id: news
        width: parent.width
        Repeater {
            model: root.fresh
            AppRow { required property var modelData; width: news.width; app: modelData; mark: Words.standing(modelData, Store.state) === "here" ? "" : Words.mark(modelData, Store.state)
                     detail: root.about(modelData); onTapped: root.show(modelData) }
        }
    }
    Item { width: 1; height: root.theme.px(14) }
    PillButton {
        visible: root.updates.length === 0 && !root.busy; plain: true; enabled: !root.checking; label: root.checking ? "Looking" : "Look for updates"
        onTapped: { root.checking = true; Store.ask("refresh", {}, (ok, m) => { root.checking = false; root.say(ok ? (Store.updates.length === 0 ? "Everything is up to date" : "") : m, !ok) }) }
    }
    Note { width: parent.width; visible: Store.state.free > 0; text: Words.size(Store.state.free) + " free" }

    // Only looks like one: what is typed goes to Find's.
    bar: Field {
        visible: !Store.gone && Store.state.catalog === "ready"
        width: parent.width; hint: "Search apps"; glyph: "search"; input.visible: false
        MouseArea { anchors.fill: parent; onClicked: root.seek(); Accessible.role: Accessible.Button; Accessible.name: "Search apps"; Accessible.onPressAction: root.seek() }
    }
}
