import QtQuick
import "../../"
import "../../mobile"
import "../kit"
import "photos.js" as Pics

// One picture of the page. Its round corners are in the picture, so it costs no more to draw than a square one.
Item {
    id: root
    property var one: null              // { path, changed, seconds, raw }
    property bool choosing: false
    property bool chosen: false
    property bool away: false           // it is being looked at: the large one has its place
    property alias source: pic.source
    property int corner: Phone.theme.px(PhoneLook.corner.key)
    signal tapped()
    signal held()
    Accessible.role: Accessible.Button
    Accessible.name: root.one ? Pics.name(root.one.path) : ""
    Accessible.onPressAction: root.tapped()

    Item {
        anchors.fill: parent
        opacity: root.away ? 0 : 1
        scale: root.chosen ? 0.88 : touch.pressed && !root.choosing ? 0.97 : 1
        Behavior on scale { enabled: !Motion.reduced; Soft { duration: Motion.softLift } }
        Rectangle { anchors.fill: parent; radius: root.corner; color: PhoneLook.pageRaised; visible: pic.status !== Image.Ready
                    Symbol { anchors.centerIn: parent; visible: pic.status === Image.Error; glyph: "picture"; color: PhoneLook.pageSecond } }
        Image {
            id: pic
            readonly property size px: Phone.pixels(width, height)
            anchors.fill: parent
            asynchronous: true; cache: false; retainWhileLoading: true
            source: root.one && width > 0 ? Pics.small(root.one.path, root.one.changed, px.width, px.height, root.corner * Phone.fine) : ""
        }
        Rectangle {
            visible: word.text !== ""
            anchors { right: parent.right; bottom: parent.bottom; margins: Phone.theme.px(PhoneLook.tight) }
            width: word.width + Phone.theme.px(14); height: Phone.theme.px(22); radius: height / 2; color: PhoneLook.nav
            Line { id: word; anchors.centerIn: parent; size: PhoneLook.text.caption; weight: 600; color: PhoneLook.navInk; wrapMode: Text.NoWrap
                   text: !root.one ? "" : root.one.seconds > 0 ? Pics.length(root.one.seconds) : root.one.seconds === 0 ? "Film" : root.one.raw ? "RAW" : "" }
        }
    }
    Rectangle {
        visible: root.choosing
        x: Phone.theme.px(PhoneLook.tight); y: x; width: Phone.theme.px(26); height: width; radius: width / 2
        color: root.chosen ? PhoneLook.navLit : PhoneLook.nav
        border { width: root.chosen ? 0 : Phone.theme.px(2); color: PhoneLook.navInk }
        Symbol { anchors.centerIn: parent; visible: root.chosen; size: 16; weight: 2.6; glyph: "check"; color: PhoneLook.navLitInk }
    }
    MouseArea { id: touch; anchors.fill: parent; pressAndHoldInterval: 450; onClicked: root.tapped(); onPressAndHold: { Haptics.play("tick"); root.held() } }
}
