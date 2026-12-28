import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"

// The first page: a few apps worth having, then everything by kind. Search is
// at the bottom, and its best match is the nearest to the thumb.
AppPage {
    id: root
    property var app: null
    readonly property bool searching: field.text.trim() !== ""
    readonly property string catalog: Store.state.catalog
    property var home: ({ shelves: [], categories: [] })
    property var found: []
    property string foundFor: ""
    title: "Apps"
    backable: false
    fromTop: true
    fixed: root.searching

    function fill() { Store.ask("home", {}, (ok, m, e) => { if (ok) root.home = e }) }
    readonly property string filled: root.catalog + Store.state.count
    onFilledChanged: root.fill()
    Component.onCompleted: root.fill()
    Connections { target: root.app; function onSearched(text) { field.text = text } }

    // `searching` may not have caught up with the text yet.
    function look() { const t = field.text; if (t.trim() !== "") Store.ask("search", { text: t }, (ok, m, e) => { if (ok && t === field.text) { root.found = e.apps; root.foundFor = t; hits.positionViewAtBeginning() } }) }
    onSearchingChanged: if (!root.searching) { root.found = []; root.foundFor = "" }

    // Nothing to show yet, and why.
    Column {
        width: parent.width; spacing: root.theme.px(12); topPadding: root.theme.px(90)
        visible: Store.gone || root.catalog !== "ready"
        Text { anchors.horizontalCenter: parent.horizontalCenter; text: "󰀻"; color: Theme.textTertiary; font.family: Theme.fontIcon; font.pixelSize: root.theme.fs(64) }
        Line {
            width: parent.width; horizontalAlignment: Text.AlignHCenter; size: 18; strong: true
            text: Store.gone ? "Apps stopped working" : ({ loading: "Getting the list of apps", ask: "Get the list of apps?", offline: "Can’t reach Flathub" })[root.catalog] || ""
        }
        Line {
            width: parent.width; horizontalAlignment: Text.AlignHCenter; quiet: true
            text: Store.gone ? "" : ({ loading: "The first time, this takes a minute.", ask: "You’re on mobile data, and the list is about 60 MB.",
                                       offline: "The list of apps comes from there. Check the connection and try again." })[root.catalog] || ""
        }
        PillButton {
            visible: Store.gone || root.catalog !== "loading"; strong: true; anchors.horizontalCenter: parent.horizontalCenter
            label: Store.gone ? "Start again" : root.catalog === "ask" ? "Get it now" : "Try again"
            onTapped: if (Store.gone) Store.restart(); else Store.ask("refresh", {}, (ok, m) => { if (!ok) root.say(m, true) })
        }
    }

    Repeater {
        model: root.catalog === "ready" ? root.home.shelves : []
        delegate: Column {
            required property var modelData
            width: parent.width
            Heading { text: modelData.title }
            Repeater { model: modelData.apps; AppRow { required property var modelData; width: parent.width; app: modelData; onTapped: root.app.go("AppInfoPage", { card: modelData }) } }
        }
    }
    Heading { visible: root.catalog === "ready"; text: "Everything on Flathub" }
    Grid {
        id: kinds
        visible: root.catalog === "ready"
        width: parent.width; columns: 2; spacing: root.theme.px(8)
        Repeater {
            model: root.home.categories
            TouchButton {
                required property var modelData
                width: (kinds.width - kinds.spacing) / 2; height: root.theme.px(56); radius: root.theme.px(18)
                fill: Theme.surfaceRaised; leading: root.theme.px(16); label: modelData.title
                onTapped: root.app.go("ListPage", { title: modelData.title, category: modelData.id, count: modelData.count })
            }
        }
    }
    Heading { visible: android.visible; text: "Android" }
    Row2 {
        id: android
        visible: Store.android.there !== "absent"
        width: parent.width; glyph: "󰀲"; label: "Android apps"
        detail: Store.android.there === "setup" ? "Not set up yet" : Store.android.fdroid === "ready" ? Store.android.count + " from F-Droid" : "F-Droid, Google Play and APK files"
        onTapped: root.app.go("AndroidPage")
    }

    middle: [
        ListView {
            id: hits
            anchors { fill: parent; leftMargin: Phone.edge; rightMargin: Phone.edge; bottomMargin: root.theme.px(8) }
            clip: true
            verticalLayoutDirection: ListView.BottomToTop
            boundsBehavior: Flickable.StopAtBounds
            model: root.found
            delegate: AppRow { required property var modelData; width: hits.width; app: modelData; onTapped: { root.app.rest(); root.app.go("AppInfoPage", { card: modelData }) } }
        },
        Line {
            anchors { bottom: parent.bottom; bottomMargin: root.theme.px(40); horizontalCenter: parent.horizontalCenter }
            visible: root.found.length === 0 && root.foundFor !== "" && root.foundFor === field.text
            text: "No app matches that"; quiet: true
        }
    ]
    bar: [
        Field {
            id: field
            width: parent.width - yours.width - parent.spacing; hint: "Search apps"
            input.inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
            // Still: a blinking one draws twice a second.
            input.cursorDelegate: Rectangle { width: root.theme.px(2); color: Theme.active; visible: field.input.activeFocus }
            onTextChanged: root.look()
            onAccepted: if (root.found.length > 0) { root.app.rest(); root.app.go("AppInfoPage", { card: root.found[0] }) }
            TouchButton { anchors { right: parent.right; verticalCenter: parent.verticalCenter } visible: field.text !== ""; glyph: "󰅖"; name: "Clear"; onTapped: field.text = "" }
        },
        TouchButton {
            id: yours
            readonly property int waiting: Store.updates.length
            width: root.theme.px(54); height: width; glyph: "󰏔"; fill: Theme.surfaceHigh
            name: "Your apps" + (yours.waiting > 0 ? ", " + yours.waiting + " to update" : "")
            onTapped: root.app.go("YoursPage")
            Rectangle {
                visible: yours.waiting > 0
                anchors { right: parent.right; top: parent.top }
                width: root.theme.px(20); height: width; radius: width / 2; color: Theme.active
                Line { anchors.centerIn: parent; text: yours.waiting; size: 12; strong: true; color: Theme.onAccent }
            }
        }
    ]
}
