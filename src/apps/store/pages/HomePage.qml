import QtQuick
import Quickshell
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../words.js" as Words

// Find: a pick, a few apps worth having, then everything by kind. Search is
// at the bottom, and its best match is the nearest to the thumb.
AppPage {
    id: root
    property var app: null
    readonly property bool searching: field.text.trim() !== ""
    readonly property bool typing: field.input.activeFocus
    readonly property string catalog: Store.state.catalog
    property var home: ({ shelves: [], categories: [] })
    property var found: []
    property string foundFor: ""
    // Chosen when the page is filled, so that it does not change under a finger.
    property var pick: null
    title: "Find"
    backable: false
    fixed: root.searching
    bare: root.searching

    function fill() { Store.ask("home", {}, (ok, m, e) => { if (ok) { root.pick = Words.pick(e.shelves, Store.state, Number(Quickshell.env("RIME_APPS_NOW")) || Date.now() / 1000); root.home = e } }) }
    readonly property string filled: root.catalog + Store.state.count
    onFilledChanged: root.fill()
    Component.onCompleted: root.fill()
    Connections { target: root.app; function onSearched(text) { field.text = text } }

    // `searching` may not have caught up with the text yet.
    function look() { const t = field.text; if (t.trim() !== "") Store.ask("search", { text: t }, (ok, m, e) => { if (ok && t === field.text) { root.found = e.apps; root.foundFor = t; hits.positionViewAtBeginning() } }) }
    onSearchingChanged: if (!root.searching) { root.found = []; root.foundFor = "" }
    function show(card) { root.app.rest(); root.app.go("AppInfoPage", { card: card }) }

    // Nothing to show yet, and why.
    Card {
        width: parent.width
        visible: Store.gone || root.catalog !== "ready"
        Line {
            width: parent.width; size: 21; strong: true
            text: Store.gone ? "Apps stopped working" : ({ loading: "Getting the list of apps", ask: "Get the list of apps?", offline: "Can’t reach Flathub" })[root.catalog] || ""
        }
        Line {
            width: parent.width; quiet: true; size: 15; visible: text !== ""; bottomPadding: root.theme.px(4)
            text: Store.gone ? "" : ({ loading: "The first time, this takes a minute.", ask: "You’re on mobile data, and the list is about 60 MB.",
                                       offline: "The list of apps comes from there. Check the connection and try again." })[root.catalog] || ""
        }
        PillButton {
            visible: Store.gone || root.catalog !== "loading"; strong: true; width: parent.width
            label: Store.gone ? "Start again" : root.catalog === "ask" ? "Get it now" : "Try again"
            onTapped: if (Store.gone) Store.restart(); else Store.ask("refresh", {}, (ok, m) => { if (!ok) root.say(m, true) })
        }
    }

    PickCard { width: parent.width; visible: root.catalog === "ready" && root.pick !== null; app: root.pick; onTapped: root.show(root.pick) }
    Repeater {
        model: root.catalog === "ready" ? Words.without(root.home.shelves, root.pick) : []
        delegate: Column {
            id: shelf
            required property var modelData
            width: parent.width; spacing: root.gap
            Section { width: parent.width; text: shelf.modelData.title }
            Group {
                width: parent.width
                Repeater { model: shelf.modelData.apps; AppRow { required property var modelData; width: shelf.width; app: modelData; onTapped: root.show(modelData) } }
            }
        }
    }
    Section { width: parent.width; visible: root.catalog === "ready"; text: "Everything on Flathub" }
    Group {
        id: kinds
        width: parent.width; visible: root.catalog === "ready"
        Repeater {
            model: root.home.categories
            Row2 {
                required property var modelData
                width: kinds.width; glyph: Words.kindGlyph(modelData.id); label: modelData.title; end: modelData.count
                onTapped: root.app.go("ListPage", { title: modelData.title, category: modelData.id, count: modelData.count })
            }
        }
    }
    Section { width: parent.width; visible: android.visible; text: "Android" }
    Group {
        id: android
        width: parent.width; visible: Store.android.there !== "absent"
        Row2 {
            width: parent.width; glyph: "android"; label: "Android apps"
            detail: Store.android.there === "setup" ? "Not set up yet" : Store.android.fdroid === "ready" ? Store.android.count + " from F-Droid" : "F-Droid, Google Play and APK files"
            onTapped: root.app.go("AndroidPage")
        }
    }

    middle: [
        AppList {
            id: hits
            // Only as tall as what was found, against the field.
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: root.side; rightMargin: root.side }
            height: Math.min(contentHeight, parent.height - root.theme.px(10))
            verticalLayoutDirection: ListView.BottomToTop
            model: root.found
            onPicked: app => root.show(app)
        },
        Note {
            anchors { bottom: parent.bottom; bottomMargin: root.theme.px(24); horizontalCenter: parent.horizontalCenter }
            visible: root.found.length === 0 && root.foundFor !== "" && root.foundFor === field.text
            text: "No app matches that"
        }
    ]
    bar: Field {
        id: field
        visible: root.catalog === "ready"
        width: parent.width; hint: "Search apps"; glyph: "search"; spare: root.theme.px(52)
        input.inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
        onTextChanged: root.look()
        onAccepted: if (root.found.length > 0) root.show(root.found[0])
        PillButton { anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: height; visible: field.text !== ""; plain: true; ink: PhoneLook.pageSecond; glyph: "x"; name: "Clear"; onTapped: field.text = "" }
    }
}
