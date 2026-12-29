import QtQuick
import "../../kit"
import "../"
import "../../../"
import "../../../mobile"
import "../photos.js" as Pics

// Every picture and film on the phone, and the search through them.
AppPage {
    id: root
    property var app: null
    property bool seeking: false
    property real below: 0              // what the tabs cover of it
    title: "Photos"
    backable: false
    list: grid
    readonly property bool moving: grid.moving
    function end() { field.text = ""; root.seeking = false; root.app.rest() }
    function seek() { root.seeking = true; field.input.forceActiveFocus() }
    Connections { target: root.app; function onShows(i) { grid.bring(i); root.app.look(grid, i) } }

    middle: Grid {
        id: grid
        anchors.fill: parent
        library: root.app ? root.app.library : null; app: root.app; spare: root.seeking ? root.height - field.y : root.below
        header: Item {
            width: grid.width; height: name.height
            PageTitle { id: name; page: root; x: root.side; width: parent.width - 2 * x }
        }
    }
    // Nothing to show, and why.
    Column {
        parent: root; visible: root.app !== null && root.app.library.ready && root.app.library.count === 0
        x: root.side; y: root.theme.px(130); width: parent.width - 2 * x; spacing: root.theme.px(PhoneLook.tight)
        Line { width: parent.width; size: PhoneLook.text.heading; text: field.text !== "" ? "Nothing on the phone fits that" : "No pictures yet" }
        Line { width: parent.width; quiet: true; size: PhoneLook.text.small; text: field.text !== "" ? "Google Photos can look for what is in a picture, or who." : "What you take with Camera shows up here." }
        Item { width: 1; height: root.theme.px(PhoneLook.gap) }
        PillButton { visible: field.text !== ""; small: true; outlined: true; label: "Search Google Photos"; onTapped: root.app.backup.open("https://photos.google.com/search/" + encodeURIComponent(field.text)) }
    }
    PillButton {
        parent: root; visible: !root.seeking && !(root.app && root.app.choosing)
        x: parent.width - width - root.theme.px(PhoneLook.edge); y: root.theme.px(PhoneLook.tight); width: height; height: root.theme.px(52); outlined: true; fill: PhoneLook.page
        glyph: "search"; name: "Search"; onTapped: root.seek()
    }
    Row {
        parent: root; visible: root.seeking && field.text === ""
        y: field.y - height - root.theme.px(PhoneLook.gap); x: root.theme.px(PhoneLook.edge); spacing: root.theme.px(PhoneLook.tight)
        Repeater { model: ["Films", "Raw", "Screenshots", "Today"]; PillButton { required property string modelData; small: true; label: modelData; onTapped: field.text = modelData } }
    }
    Field {
        id: field
        parent: root; visible: root.seeking
        x: root.theme.px(PhoneLook.edge); width: parent.width - 2 * x
        anchors { bottom: parent.bottom; bottomMargin: root.theme.px(PhoneLook.tight) }
        hint: "A day, a name, a folder"; search: true
        input.inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase
        onTextChanged: root.app.library.filter = Pics.search(field.text, new Date())
        onAccepted: root.app.rest()
    }
}
