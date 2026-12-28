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
    property bool cover: false          // under its own picture: no card, a larger name
    property bool held: false           // being seen to with others: nothing to press
    property alias first: ground.first
    readonly property bool wide: root.app !== null && root.app.fit === "wide"
    readonly property bool android: root.app !== null && root.app.kind === "android"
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

    height: Math.max(root.theme.px(84), words.height + 2 * root.theme.px(PhoneLook.edge))
    Accessible.role: Accessible.Button
    Accessible.name: (root.app ? root.app.name : "") + (root.android ? ", Android app" : "") + (root.mark !== "" ? ", " + root.mark : "")
    Accessible.description: root.detail
    Accessible.onPressAction: root.tapped()

    RowGround { id: ground; visible: !root.cover; pressed: area.pressed && area.containsMouse; inset: words.x }
    AppArt { id: art; x: root.cover ? 0 : ground.end; app: root.app; width: root.theme.px(56); height: width; anchors.verticalCenter: parent.verticalCenter }
    Column {
        id: words
        anchors { left: art.right; leftMargin: root.theme.px(16); right: end.left; rightMargin: root.theme.px(PhoneLook.gap); verticalCenter: parent.verticalCenter }
        Row {
            width: parent.width; spacing: root.theme.px(8)
            Line { id: name; width: Math.min(implicitWidth, parent.width - (tag.visible ? tag.width + parent.spacing : 0)); text: root.app ? root.app.name : ""
                   size: root.cover ? PhoneLook.text.card : PhoneLook.text.row; lineHeight: root.cover ? 1.05 : 1; elide: Text.ElideRight; maximumLineCount: 2 }
            Tag { id: tag; visible: root.android; text: "Android"; y: (Math.min(name.height, name.font.pixelSize * 1.2) - height) / 2 }
        }
        Cut { width: parent.width; visible: full !== ""; full: root.wide ? Words.fit("wide") : root.detail; size: PhoneLook.text.small; quiet: true }
    }
    MouseArea { id: area; x: -ground.reach; width: parent.width - 2 * x; height: parent.height; onClicked: root.tapped() }
    Row {
        id: end
        anchors { right: parent.right; rightMargin: root.cover ? 0 : ground.end; verticalCenter: parent.verticalCenter }
        Line { visible: root.now === "job" || root.now === "failed"; text: root.mark; size: PhoneLook.text.small; quiet: root.now !== "failed"; wrapMode: Text.NoWrap }
        PillButton {
            visible: root.now !== "job" && root.now !== "failed" && !root.held; small: true; enabled: !root.asking
            label: ({ update: "Update", here: "Open", own: "Open" })[root.now] || "Get"
            name: label + " " + (root.app ? root.app.name : "")
            onTapped: root.next()
        }
    }
}
