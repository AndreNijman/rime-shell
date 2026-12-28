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
    readonly property bool offering: root.ready && root.a.offered && root.a.fdroid !== "ready"
    title: "Android apps"

    Column {
        width: parent.width; visible: !root.ready; topPadding: root.theme.px(10); spacing: root.theme.px(6)
        Line { width: parent.width; size: PhoneLook.text.strong; weight: 700; text: "Android isn’t on this phone yet" }
        Line { width: parent.width; quiet: true; size: PhoneLook.text.entry; text: "It runs beside Rime and only starts when you open an Android app. Setting it up downloads it. Choose GAPPS there if you want Google Play." }
    }
    Column {
        width: parent.width; visible: root.offering; topPadding: root.theme.px(10); bottomPadding: root.theme.px(20); spacing: root.theme.px(6)
        Line { width: parent.width; size: PhoneLook.text.strong; weight: 700; text: "F-Droid" }
        Line { width: parent.width; quiet: true; size: PhoneLook.text.entry; text: "Thousands of free, open-source Android apps, with no account. Its list is a download of about 25 MB." }
        Line { width: parent.width; visible: text !== ""; size: PhoneLook.text.entry; text: root.a.why || ""; color: PhoneLook.appAccent }
    }
    Section { width: parent.width; visible: kinds.visible; text: "From F-Droid"; above: 20 }
    Group {
        id: kinds
        width: parent.width; visible: root.ready && root.a.fdroid === "ready"
        Repeater {
            model: root.a.categories || []
            Row2 { required property var modelData; width: kinds.width; label: modelData.title; end: modelData.count
                   onTapped: root.app.go("ListPage", { title: modelData.title, category: modelData.id, source: "android", count: modelData.count }) }
        }
    }
    Item { width: 1; height: root.theme.px(26); visible: kinds.visible }
    Group {
        width: parent.width; visible: root.ready
        Row2 {
            width: parent.width; label: "Google Play"; dim: !root.a.play; leads: root.a.play === true
            detail: root.a.play ? "Opens in Android" : "Not in the Android on this phone"
            onTapped: { const e = Store.entry({ kind: "android", id: "com.android.vending" }); if (e) e.execute() }
        }
    }
    PillButton { visible: kinds.visible; plain: true; label: "Stop using F-Droid"; onTapped: Store.ask("fdroid", { on: false }) }
    Note { width: parent.width; topPadding: root.theme.px(kinds.visible ? 4 : 18); visible: root.ready
           text: (kinds.visible ? "Apps from it stay on the phone. " : "") + "An APK file from somewhere else installs when you open it in Files." }

    bar: [
        PillButton { visible: !root.ready; width: parent.width; strong: true; label: "Set up Android"; onTapped: Store.ask("android_setup") },
        PillButton {
            visible: root.offering; width: parent.width; strong: true; enabled: root.a.fdroid !== "loading"
            label: root.a.fdroid === "loading" ? "Getting its list" : root.a.fdroid === "offline" ? "Try again" : "Use F-Droid"
            onTapped: Store.ask("fdroid", { on: true })
        }
    ]
}
