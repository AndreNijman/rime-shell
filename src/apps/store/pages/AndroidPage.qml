import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../words.js" as Words

// Where Android apps come from: Google Play, and the repositories whose apps
// are in this store's own lists.
AppPage {
    id: root
    property var app: null
    readonly property var a: Store.android
    readonly property bool ready: root.a.there === "ready"
    readonly property var repos: root.a.repos || []
    readonly property bool wanted: root.ready && root.repos.some(r => r.on && r.list === "ask")
    title: "Android apps"

    Column {
        width: parent.width; visible: !root.ready; spacing: root.theme.px(PhoneLook.tight)
        Line { width: parent.width; size: PhoneLook.text.heading; text: "Android isn’t on this phone yet" }
        Line { width: parent.width; quiet: true; size: PhoneLook.text.small; text: "It runs beside Rime and only starts when you open an Android app. Setting it up downloads it. Choose GAPPS there if you want Google Play." }
    }
    Group {
        width: parent.width; visible: root.ready
        Row2 {
            width: parent.width; label: "Google Play"; dim: !root.a.play; leads: root.a.play === true
            detail: root.a.play ? "Opens in Android" : "Not in the Android on this phone"
            onTapped: { const e = Store.entry({ kind: "android", id: "com.android.vending" }); if (e) e.execute() }
        }
    }
    Section { width: parent.width; visible: root.ready; text: "Repositories" }
    Group {
        id: list
        width: parent.width; visible: root.ready
        Repeater {
            model: root.repos.length
            SwitchRow {
                required property int index
                readonly property var r: root.repos[index] || ({})
                width: list.width; visible: r.own === false;
                on: r.on === true; label: r.name || ""; detail: Words.repo(r)
                onTapped: Store.ask("repo", { id: r.id, on: !r.on }, root.told)
            }
        }
        Repeater {
            model: root.repos.filter(r => r.own)
            Row2 { required property var modelData; width: list.width; label: modelData.name; detail: Words.repo(modelData); onTapped: root.app.go("RepoPage", { repo: modelData.id }) }
        }
        Row2 { width: parent.width; label: "Add a repository"; onTapped: root.app.go("AddRepoPage") }
    }
    Note { width: parent.width; topPadding: root.theme.px(PhoneLook.edge); visible: root.ready
           text: "Their apps are in Find with all the others. To install one from an APK file, open the file." }

    bar: [
        PillButton { visible: !root.ready; width: parent.width; strong: true; label: "Set up Android"; onTapped: Store.ask("android_setup") },
        PillButton { visible: root.wanted; width: parent.width; strong: true; label: "Get the lists"; onTapped: Store.ask("refresh", {}, root.told) }
    ]
}
