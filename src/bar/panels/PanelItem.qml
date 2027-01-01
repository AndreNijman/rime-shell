import QtQuick
import "../"
import "../../"
import "../../components/controls"

// One thing to choose in a menu: an icon, a name and, at its end, its shortcut,
// a mark or the way on. `slot` keeps the icon's place free, so that names stand
// under each other.
BarPart {
    id: root
    property string icon: ""
    property string picture: ""          // an image in place of the icon
    property bool   slot: root.icon !== ""
    property string label: ""
    property string keys: ""             // its shortcut
    property bool   more: false          // it leads to further ones
    property bool   quiet: false
    property bool   act: true
    property bool   markable: false      // a check mark or a radio dot goes in the icon's place
    property bool   radio: false
    property bool   marked: false
    signal activated()

    readonly property alias button: main
    function focusIt() { main.forceActiveFocus(Qt.TabFocusReason) }

    implicitHeight: root.theme.px(38)
    height: implicitHeight

    RimePressable {
        id: main
        objectName: "item:" + root.label
        anchors.fill: parent
        radius: root.theme.px(10)
        interactive: root.act
        pressedScale: Motion.reduced ? 1 : 0.985
        Accessible.role: root.markable ? (root.radio ? Accessible.RadioButton : Accessible.CheckBox) : Accessible.MenuItem
        Accessible.name: root.label
        Accessible.description: root.keys
        Accessible.checkable: root.markable
        Accessible.checked: root.marked
        onActivated: root.activated()

        Rectangle {
            anchors.fill: parent; radius: main.radius
            color: Theme.surfaceOverlay
            opacity: main.hovered || main.pressed ? 1 : 0
            Behavior on opacity { MotionFade { role: "hover" } }
        }
        Item {
            id: face
            visible: root.slot
            x: root.theme.px(10); width: root.theme.px(17); height: parent.height
            BarIcon {
                anchors.centerIn: parent
                visible: !root.markable && root.icon !== "" && !image.visible
                name: root.icon === "" ? "check" : root.icon
                size: root.theme.px(17); color: Theme.textSecondary
            }
            Image {
                id: image
                anchors.centerIn: parent
                width: root.theme.px(16); height: width
                visible: !root.markable && status === Image.Ready
                source: root.picture
                sourceSize: Qt.size(Math.ceil(width * Screen.devicePixelRatio), Math.ceil(width * Screen.devicePixelRatio))
                fillMode: Image.PreserveAspectFit
            }
            BarIcon {
                anchors.centerIn: parent
                visible: root.markable && !root.radio && root.marked
                name: "check"; size: root.theme.px(17); color: Theme.accentText
            }
            Rectangle {
                anchors.centerIn: parent
                visible: root.markable && root.radio && root.marked
                width: root.theme.px(8); height: width; radius: width / 2
                color: Theme.accentText
            }
        }
        BarText {
            x: root.slot ? root.theme.px(39) : root.theme.px(10)
            width: (tail.visible ? tail.x - root.theme.px(8) : more.visible ? more.x - root.theme.px(6) : parent.width - root.theme.px(10)) - x
            height: parent.height
            k: root.k; text: root.label; textFormat: Text.PlainText; elide: Text.ElideRight
            color: root.quiet ? Theme.textSecondary : Theme.textPrimary
        }
        BarText {
            id: tail
            visible: root.keys !== ""
            anchors { right: parent.right; rightMargin: root.theme.px(10); verticalCenter: parent.verticalCenter }
            k: root.k; text: root.keys
            font.family: Theme.fontMono; font.pixelSize: root.theme.fs(11)
            color: Theme.textTertiary
        }
        BarIcon {
            id: more
            visible: root.more
            anchors { right: parent.right; rightMargin: root.theme.px(9); verticalCenter: parent.verticalCenter }
            name: "forward"; size: root.theme.px(15); color: Theme.textSecondary
        }
        RimeFocusRing { target: main }
    }
}
