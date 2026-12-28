import QtQuick
import "../kit"
import "../../"
import "../../mobile"
import "words.js" as Words

// One app in a list: a tap opens its page, and the button at the end does what
// comes next. Getting something big is asked for on the page, which says how
// big.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property var app: null
    property string detail: root.app ? root.app.summary : ""
    property string mark: root.app ? Words.mark(root.app, Store.state) : ""
    property bool leads: false          // an arrow in place of the button
    property alias first: ground.first
    property alias last: ground.last
    readonly property bool wide: root.app !== null && root.app.fit === "wide"
    readonly property string now: Words.standing(root.app, Store.state)
    property bool asking: false
    signal tapped()

    function next() {
        if (root.now === "update") return Store.act("update", root.app)
        if (root.now === "") {
            root.asking = true
            return Store.get(root.app, () => { root.asking = false }, () => root.tapped())
        }
        const e = Store.entry(root.app)
        if (e) e.execute(); else root.tapped()
    }

    height: root.theme.px(76)
    Accessible.role: Accessible.Button
    Accessible.name: (root.app ? root.app.name : "") + (root.app && root.app.kind === "android" ? ", Android app" : "") + (root.mark !== "" ? ", " + root.mark : "")
    Accessible.description: root.detail
    Accessible.onPressAction: root.tapped()

    RowGround { id: ground; pressed: area.pressed && area.containsMouse; inset: root.theme.px(80) }
    AppArt { id: art; app: root.app; width: root.theme.px(52); height: width; anchors { left: parent.left; leftMargin: root.theme.px(14); verticalCenter: parent.verticalCenter } }
    Column {
        anchors { left: art.right; leftMargin: root.theme.px(14); right: end.left; rightMargin: root.theme.px(10); verticalCenter: parent.verticalCenter }
        Line { width: parent.width; text: root.app ? root.app.name : ""; elide: Text.ElideRight; wrapMode: Text.NoWrap }
        Line { width: parent.width; visible: text !== "" && !root.wide; text: root.detail; size: 14; quiet: true; elide: Text.ElideRight; wrapMode: Text.NoWrap }
        Line { width: parent.width; visible: root.wide; text: Words.fit("wide"); size: 14; quiet: true; color: PhoneLook.pageWaiting; elide: Text.ElideRight; wrapMode: Text.NoWrap }
    }
    MouseArea { id: area; anchors.fill: parent; onClicked: root.tapped() }
    Row {
        id: end
        anchors { right: parent.right; rightMargin: root.theme.px(14); verticalCenter: parent.verticalCenter }
        Line { visible: root.now === "job" || root.now === "failed"; text: root.mark; size: 14; quiet: true; color: root.now === "failed" ? Theme.danger : PhoneLook.pageSecond; wrapMode: Text.NoWrap }
        PillButton {
            visible: !root.leads && root.now !== "job" && root.now !== "failed"; small: true; enabled: !root.asking
            label: ({ update: "Update", here: "Open", own: "Open" })[root.now] || "Get"
            name: label + " " + (root.app ? root.app.name : "")
            onTapped: root.next()
        }
        Chevron { visible: root.leads && root.now !== "job" && root.now !== "failed" }
    }
}
