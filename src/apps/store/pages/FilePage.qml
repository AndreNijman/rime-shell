import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../words.js" as Words

// An Android app out of a file: what it is, who signed it, what it may use, and
// whether it can go on this phone. Nothing is installed before the button is
// pressed.
AppPage {
    id: root
    property var app: null
    property string path: ""
    property var info: null
    property string wrong: ""
    property bool done: false
    readonly property bool ready: Store.android.there === "ready"
    readonly property bool known: Store.android.there !== undefined && !(Store.state.catalog === "loading" && Store.android.there === "absent")
    readonly property var card: root.info || ({ kind: "android", id: "", name: "", summary: "", icon: "", fit: "", "with": "" })
    readonly property string now: Words.standing(root.card, Store.state)
    readonly property bool going: root.now === "job" || root.now === "failed"
    readonly property var here: root.info ? root.info.here : null
    title: root.info ? root.info.name : ""
    large: false

    function look() {
        root.wrong = ""
        Store.ask("open", { path: root.path }, (ok, m, e) => { root.info = ok ? e.app : null; root.wrong = ok ? "" : m })
    }
    onReadyChanged: if (root.ready) root.look()
    Component.onCompleted: if (root.ready) root.look()
    Component.onDestruction: if (root.info) Store.ask("close", { file: root.info.file })
    // Installed, or the version in the way removed: look again at what is here.
    property string act: ""
    onNowChanged: {
        const job = Words.jobOf(root.card, Store.state)
        if (job) { root.act = job.act; return }
        if (root.act === "install" && root.now === "here") root.done = true
        else if (root.act === "remove") root.look()
        root.act = ""
    }
    function open() {
        const e = Store.entry(root.card)
        if (e) e.execute(); else root.say("It has no icon to open. It works from inside other apps.")
    }

    Column {
        width: parent.width; visible: root.info === null; spacing: root.theme.px(PhoneLook.tight)
        Line { width: parent.width; size: PhoneLook.text.heading; text: !root.ready ? "Android isn’t on this phone yet" : root.wrong !== "" ? "This file can’t be installed" : "Reading the file"; Accessible.role: Accessible.Heading; Accessible.name: text }
        Line { width: parent.width; visible: text !== ""; quiet: true; size: PhoneLook.text.small; text: !root.ready ? "This file is an Android app. Setting Android up downloads it, and takes a few minutes." : root.wrong }
    }
    AppHead { visible: root.info !== null; app: root.info; name: root.title; about: root.info ? root.info["from"] : "" }

    Card {
        id: stop
        width: parent.width; visible: root.info !== null && root.info.problem !== "" && !root.done; block: true
        Line { width: parent.width; on: stop.inks; size: PhoneLook.text.card; text: "It can’t go on this phone"; Accessible.role: Accessible.Heading; Accessible.name: text }
        Line { width: parent.width; on: stop.inks; size: PhoneLook.text.small; text: root.info ? root.info.problem : ""; Accessible.role: Accessible.StaticText; Accessible.name: text }
        Item { width: 1; height: root.theme.px(PhoneLook.tight); visible: other.visible }
        PillButton { id: other; visible: root.info !== null && root.info.clash && !root.going; on: stop.inks; strong: true; width: parent.width; label: "Remove the one that is here"; onTapped: sure.open = true }
    }
    Item { width: 1; height: root.theme.px(PhoneLook.gap); visible: stop.visible }
    Facts {
        x: -root.side; width: root.width
        facts: root.info === null ? [] : [
            { label: "Version", value: root.info.version },
            { label: "Size", value: Words.size(root.info.size) },
            { label: "On this phone", value: root.here && !root.done ? (root.here.same ? "The same version" : root.here.version || "Another version") : "" }
        ]
    }
    Item { width: 1; height: root.theme.px(PhoneLook.gap); visible: root.info !== null }
    Group {
        width: parent.width; visible: root.info !== null
        Row2 { width: parent.width; leads: false; label: root.info ? "Signed by " + root.info.signer : ""; detail: root.info ? Words.signed(root.info) : "" }
        Row2 { width: parent.width; leads: false; visible: root.info !== null && root.info.data > 0; label: "Its extra data stays out"; detail: root.info ? "The file has " + Words.size(root.info.data) + " of it. Rime can’t put that in place yet, so the app may not work." : "" }
    }
    Uses { width: parent.width; reach: root.info ? root.info.reach : null }

    AskSheet {
        id: sure
        parent: root
        Line { width: parent.width; size: PhoneLook.text.card; text: "Remove " + root.title + "?" }
        Line { width: parent.width; quiet: true; size: PhoneLook.text.small; text: "Android deletes everything that version kept on this phone. Then you can install this one." }
        Item { width: 1; height: 1 }
        PillButton { width: parent.width; danger: true; label: "Remove"; onTapped: { sure.open = false; Store.act("remove", root.card, { data: true }) } }
        PillButton { width: parent.width; outlined: true; label: "Keep it"; onTapped: sure.open = false }
    }
    bar: [
        PillButton { visible: !root.ready; width: parent.width; strong: true; label: "Set up Android"; onTapped: Store.ask("android_setup") },
        Going { width: parent.width; app: root.card; visible: root.info !== null && root.going },
        PillButton {
            visible: root.info !== null && root.info.problem === "" && !root.going && !root.done; width: parent.width; strong: true
            label: !root.here ? "Install" : root.here.same ? "Install again" : "Update"
            onTapped: Store.act("install", root.card, { file: root.info.file })
        },
        PillButton { visible: root.done && !root.going; width: parent.width; strong: true; label: "Open"; onTapped: root.open() }
    ]
}
