import QtQuick
import "../kit"
import "../../"
import "../../mobile"
import "words.js" as Words

// One app in a list: a tap opens its page, and the word at the end does what
// comes next. Getting something big is asked for on the page, which says how
// big.
Item {
    id: root
    readonly property ThemeSet theme: Phone.theme
    property var app: null
    property string detail: root.app ? root.app.summary : ""
    property string mark: root.app ? Words.mark(root.app, Store.state) : ""
    property bool cover: false          // under its own picture: the name as a page's is
    property bool held: false           // being seen to with others: nothing to press
    property alias first: ground.first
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

    height: Math.max(root.theme.px(80), words.height + root.theme.px(24))
    Accessible.role: Accessible.Button
    Accessible.name: (root.app ? root.app.name : "") + (root.app && root.app.kind === "android" ? ", Android app" : "") + (root.mark !== "" ? ", " + root.mark : "")
    Accessible.description: root.detail
    Accessible.onPressAction: root.tapped()

    RowGround { id: ground; pressed: area.pressed && area.containsMouse; inset: root.theme.px(72) }
    AppArt { id: art; app: root.app; width: root.theme.px(56); height: width; anchors.verticalCenter: parent.verticalCenter }
    Column {
        id: words
        anchors { left: art.right; leftMargin: root.theme.px(16); right: end.left; rightMargin: root.theme.px(12); verticalCenter: parent.verticalCenter }
        spacing: root.theme.px(1)
        Line { width: parent.width; text: root.app ? root.app.name : ""; title: root.cover; size: root.cover ? PhoneLook.text.cover : PhoneLook.text.row; lineHeight: root.cover ? 1.05 : 1; elide: Text.ElideRight; maximumLineCount: 2 }
        Cut { width: parent.width; visible: full !== ""; full: root.wide ? Words.fit("wide") : root.detail; size: root.cover ? 15 : 14.5; quiet: true }
    }
    MouseArea { id: area; x: -root.theme.px(PhoneLook.margin); width: parent.width - 2 * x; height: parent.height; onClicked: root.tapped() }
    Row {
        id: end
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        Line { visible: root.now === "job" || root.now === "failed"; text: root.mark; size: PhoneLook.text.detail; quiet: true; color: root.now === "failed" ? PhoneLook.appAccent : PhoneLook.pageSecond; wrapMode: Text.NoWrap }
        PillButton {
            visible: root.now !== "job" && root.now !== "failed" && !root.held; plain: true; enabled: !root.asking
            label: ({ update: "Update", here: "Open", own: "Open" })[root.now] || "Get"
            name: label + " " + (root.app ? root.app.name : "")
            onTapped: root.next()
        }
    }
}
