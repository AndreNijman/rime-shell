import QtQuick
import Quickshell
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"

// Android apps: Android itself first, then where its apps come from.
AppPage {
    id: root
    property var app: null
    readonly property var a: Store.android
    readonly property bool ready: root.a.there === "ready"
    title: "Android apps"
    fromTop: root.a.fdroid === "ready"

    Card {
        width: parent.width; visible: !root.ready
        Line { width: parent.width; strong: true; text: "Android isn’t on this phone yet" }
        Line { width: parent.width; quiet: true; text: "It runs beside Rime and only starts when you open an Android app. Setting it up downloads it. Choose GAPPS there if you want Google Play." }
    }
    Card {
        width: parent.width; visible: root.ready && root.a.offered && root.a.fdroid !== "ready"
        Line { width: parent.width; strong: true; text: "F-Droid" }
        Line { width: parent.width; quiet: true; text: "Thousands of free, open-source Android apps, with no account. Its list is a download of about 25 MB." }
        Line { width: parent.width; visible: text !== ""; text: root.a.why || ""; color: Theme.danger }
        PillButton {
            width: parent.width; strong: true; enabled: root.a.fdroid !== "loading"
            label: root.a.fdroid === "loading" ? "Getting its list" : root.a.fdroid === "offline" ? "Try again" : "Use F-Droid"
            onTapped: Store.ask("fdroid", { on: true })
        }
    }
    Repeater {
        model: root.ready && root.a.fdroid === "ready" ? root.a.categories : []
        Row2 { required property var modelData; width: parent.width; glyph: "󰀲"; label: modelData.title; end: modelData.count
               onTapped: root.app.go("ListPage", { title: modelData.title, category: modelData.id, source: "android", count: modelData.count }) }
    }
    Row2 {
        width: parent.width; visible: root.ready; glyph: "󰊭"; label: "Google Play"
        detail: root.a.play ? "Opens in Android" : "Not in the Android on this phone"; dim: !root.a.play
        onTapped: { const e = Store.entry({ kind: "android", id: "com.android.vending" }); if (e) e.execute(); else root.say("Android was set up without Google Play.", true) }
    }
    Line { width: parent.width; visible: root.ready; quiet: true; size: 14; text: "An APK file from somewhere else installs when you open it in Files." }
    TouchButton { visible: root.a.fdroid === "ready"; label: "Stop using F-Droid"; leading: 0; ink: Theme.accentText; onTapped: Store.ask("fdroid", { on: false }) }

    bar: PillButton { visible: !root.ready; width: parent.width; strong: true; label: "Set up Android"; onTapped: Store.ask("android_setup") }
}
